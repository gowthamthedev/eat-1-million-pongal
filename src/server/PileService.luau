local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Net = require(Shared.Net)

local PileService = {version = 0}
local SETTLE_INTERVAL = 0.1
local SETTLE_MOVE_BUDGET = 600
local EMPTY_BUFFER = buffer.create(0)

local grid
local dirty = {}
local deferred = {}
local snapshot
local size = Config.GRID
local snapshotScratch = buffer.create(size.X * size.Y * size.Z * 3)
local deltaEvent
local snapshotEvent
-- Floors (Dec 8): pongal cells left and at the start, per storey, and which storeys are finished.
local storeyTotal = {}
local storeyLeft = {}
local storeyCleared = {}

local function insideXZ(box, x, z)
	return x >= box.x0 and x <= box.x1 and z >= box.z0 and z <= box.z1
end

local function storeyOf(idx)
	local _, y = grid:coords(idx)
	return y // Config.STOREY_HEIGHT
end

-- Share of a storey's pongal that has been eaten (0-1).
function PileService.storeyEatenFraction(storey)
	local total = storeyTotal[storey] or 0
	if total <= 0 then
		return 1
	end
	return 1 - (storeyLeft[storey] or 0) / total
end

-- Remove every pongal cell still left on a storey (its last crumbs once it counts as finished).
-- Returns how many cells went, so the run total still reaches the goal.
local function sweepStorey(storey)
	local y0 = storey * Config.STOREY_HEIGHT + 1
	local y1 = math.min(grid.sy - 1, (storey + 1) * Config.STOREY_HEIGHT - 1)
	local sets = {}
	for z = 0, grid.sz - 1 do
		for y = y0, y1 do
			for x = 0, grid.sx - 1 do
				local idx = grid:index(x, y, z)
				if Grid.isEatable(grid:getIdx(idx)) then
					grid:setIdx(idx, Grid.EMPTY)
					dirty[idx] = nil
					table.insert(sets, {idx, Grid.EMPTY})
				end
			end
		end
	end
	storeyLeft[storey] = 0
	if #sets > 0 then
		PileService.publishRemovals(sets)
	end
	return #sets
end

-- How many floors are open, counting from the top (1 = only the top storey). A storey that has
-- just been finished gets its leftovers swept; the second result is how many cells that removed.
function PileService.getFloorsUncovered()
	local swept = 0
	local floors = 1
	for storey = Config.STOREYS - 1, 1, -1 do
		if not storeyCleared[storey] and PileService.storeyEatenFraction(storey) >= Config.FLOOR_CLEAR_FRACTION then
			storeyCleared[storey] = true
			swept += sweepStorey(storey)
		end
		if not storeyCleared[storey] then
			break
		end
		floors += 1
	end
	return floors, swept
end

function PileService.generate()
	local nextGrid = Grid.new(size.X, size.Y, size.Z)
	nextGrid.openNegX = Config.OPEN_NEG_X
	local types, chance = Config.CellType, Config.SPAWN_CHANCE
	local vault = Config.VAULT
	local rng = Random.new()
	local seed = rng:NextNumber() * 1000
	local count = 0
	table.clear(storeyTotal)
	table.clear(storeyCleared)
	-- Heap profile (Claude): column height above the slab, sloping down toward the walkway.
	local function heapHeight(x: number, z: number): number
		-- Each column's slope starts a little earlier or later so the steps do not form straight rows.
		local shift = math.noise(z / 4.5, seed + 3.7) * 3
		local h = math.min(Config.FILL_HEIGHT, Config.HEAP_FRONT_HEIGHT + math.floor((x + shift) / Config.HEAP_SLOPE_RUN))
		local n = math.noise(x / Config.HEAP_DIP_SCALE, z / Config.HEAP_DIP_SCALE, seed)
		if n > 0.22 then
			h -= 1
		end
		return h
	end
	for storey = 0, Config.STOREYS - 1 do
		local slabY = storey * Config.STOREY_HEIGHT
		for z = 0, size.Z - 1 do
			for y = slabY, slabY + Config.FILL_HEIGHT do
				for x = 0, size.X - 1 do
					local t
					if y == slabY
						or (y >= vault.y0 and y <= vault.y1 and insideXZ(vault, x, z))
					then
						t = Grid.SOLID
					elseif y - slabY > heapHeight(x, z)
						or (y - slabY == heapHeight(x, z) and rng:NextNumber() < Config.HEAP_SURFACE_PITS)
					then
						t = Grid.EMPTY
					else
						local roll = rng:NextNumber()
						if roll < chance.NEI then
							t = types.NEI
						elseif roll < chance.NEI + chance.PAANAI then
							t = types.PAANAI
						else
							t = types.SAKKARAI
						end
						count += 1
						storeyTotal[storey] = (storeyTotal[storey] or 0) + 1
					end
					if t ~= Grid.EMPTY then
						nextGrid:setIdx(nextGrid:index(x, y, z), t)
					end
				end
			end
		end
		if storey < Config.STOREYS - 1 then
			task.wait()
		end
	end
	assert(count > 0, "Pile must contain eatable cells")
	if grid then
		-- Give the regenerated pile a new baseline so old clients detect a missed reset.
		PileService.version += 1
	end
	grid = nextGrid
	PileService.grid = nextGrid
	PileService.perCell = math.ceil(Config.GOAL / count)
	dirty = {}
	table.clear(deferred)
	for storey, total in storeyTotal do
		storeyLeft[storey] = total
	end
	snapshot = grid:encodeRLE(snapshotScratch)
	ReplicatedStorage:SetAttribute("PerCell", PileService.perCell)
	ReplicatedStorage:SetAttribute("PileVersion", PileService.version)
end

function PileService.sendSnapshot(player)
	if not grid then
		return
	end
	snapshot = snapshot or grid:encodeRLE(snapshotScratch)
	if player then
		snapshotEvent:FireClient(player, PileService.version, grid.sx, grid.sy, grid.sz, snapshot)
	else
		snapshotEvent:FireAllClients(PileService.version, grid.sx, grid.sy, grid.sz, snapshot)
	end
end

local function publish(sets, moves)
	snapshot = nil
	PileService.version += 1
	ReplicatedStorage:SetAttribute("PileVersion", PileService.version)
	deltaEvent:FireAllClients(PileService.version, sets, moves)
end

function PileService.remove(indices, maxCells, canRemove)
	local sets = {}
	local karumbu = 0
	local nei = false
	for _, idx in indices do
		if #sets >= maxCells then
			break
		end
		local t = grid:getIdx(idx)
		if Grid.isEatable(t) and canRemove(idx) then
			grid:setIdx(idx, Grid.EMPTY)
			dirty[idx] = true
			local storey = storeyOf(idx)
			storeyLeft[storey] = (storeyLeft[storey] or 1) - 1
			table.insert(sets, {idx, Grid.EMPTY})
			karumbu += Config.KARUMBU_REWARD[t] or 0
			nei = nei or t == Config.CellType.NEI
		end
	end
	return sets, karumbu, nei
end

-- Studio test hook (DebugHooks "eatfloor"): eat a share of the given storey at once.
-- Returns how many cells went.
function PileService.debugEatStorey(storey, fraction)
	local y0 = storey * Config.STOREY_HEIGHT + 1
	local y1 = math.min(grid.sy - 1, (storey + 1) * Config.STOREY_HEIGHT - 1)
	local target = math.floor((storeyTotal[storey] or 0) * fraction) - ((storeyTotal[storey] or 0) - (storeyLeft[storey] or 0))
	local sets = {}
	for y = y1, y0, -1 do
		for z = 0, grid.sz - 1 do
			for x = 0, grid.sx - 1 do
				if #sets >= target then
					break
				end
				local idx = grid:index(x, y, z)
				if Grid.isEatable(grid:getIdx(idx)) then
					grid:setIdx(idx, Grid.EMPTY)
					table.insert(sets, {idx, Grid.EMPTY})
				end
			end
		end
	end
	storeyLeft[storey] = (storeyLeft[storey] or 0) - #sets
	if #sets > 0 then
		PileService.publishRemovals(sets)
	end
	return #sets
end

function PileService.publishRemovals(sets)
	publish(Grid.packSets(sets), EMPTY_BUFFER)
end

function PileService.start(playerState, progressCallback)
	snapshotEvent = Net.get("PileSnapshot")
	deltaEvent = Net.get("PileDelta")
	playerState.bindRemote(Net.get("RequestSnapshot"), 0, 1, 2, PileService.sendSnapshot)

	task.spawn(function()
		while true do
			task.wait(SETTLE_INTERVAL)
			if ReplicatedStorage:GetAttribute("RunState") == "Playing" and (next(dirty) or next(deferred)) then
				local moves
				moves, dirty = grid:settle(dirty, SETTLE_MOVE_BUDGET, deferred)
				if #moves > 0 then
					publish(EMPTY_BUFFER, Grid.packMoves(moves))
					progressCallback(0)
				end
			end
		end
	end)
end

return PileService
