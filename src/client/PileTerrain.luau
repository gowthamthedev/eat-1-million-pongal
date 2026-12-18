--!strict
-- Draws the pongal pile as one soft, continuous mass (Claude, Dec 8). It replaces the ~8,000
-- separate lumps, which read as nuggets or rocks: pongal is one sticky heap, not pieces.
--
-- How: smooth Terrain, written on this client only (terrain edits made on a client are not
-- replicated, and each client already has the whole pile grid). Terrain voxels are 4 studs, so
-- each voxel covers 2x2x2 pile cells and its occupancy is the share of those cells still there.
-- Eating lowers the occupancy, which carves soft dents and craters. The local character walks on
-- it (its physics runs on this client). The server never sees this terrain; it only uses the grid.
--
-- Garnish (cashews, raisins, cardamom) sits on the surface of some top cells: chosen by a hash of
-- the cell index, placed by a raycast onto the terrain, and redone when its block changes.
-- The look of the surface is MaterialService.SakkaraiPongal (default.project.json), a
-- MaterialVariant on Mud that this module makes the override for terrain Mud.

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Grid = require(Shared:WaitForChild("Grid"))
local PongalGarnish = require(script.Parent:WaitForChild("PongalGarnish"))

local PileTerrain = {}

local VOXEL = 4 -- studs; Roblox terrain resolution
local CELLS_PER_VOXEL = VOXEL // Config.CELL -- 2
local BLOCK_VOXELS = 4 -- dirty tracking and writes happen in blocks of 4x4x4 voxels (16 studs)
local BLOCK_CELLS = BLOCK_VOXELS * CELLS_PER_VOXEL -- 8
local MATERIAL = Enum.Material.Mud
local VARIANT = "SakkaraiPongal"
-- Terrain tints its material; the colour map already carries the jaggery brown. Since the Dec 8
-- lighting lights the eating face directly, the tint is darker so it still matches the reference.
local TINT = Color3.fromRGB(228, 212, 198)
local MAX_BLOCKS_PER_STEP = 6
local GARNISH_RAY = 10 -- studs above a top cell the garnish raycast starts
local CLUMP_SCALE = 0.2 -- toppings gather in loose groups about 10 cells across
local MIN_GARNISH_NORMAL_Y = 0.6 -- no toppings on slopes steeper than ~53 degrees

local terrain = workspace.Terrain
local grid: any = nil
local dirtyBlocks: { [number]: boolean } = {}
local dirtyOrder: { number } = {}
local garnishDue: { [number]: number } = {} -- block key -> os.clock() when its terrain was written
local garnishByBlock: { [number]: { BasePart } } = {}
local blocksX, blocksY, blocksZ = 0, 0, 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { terrain }
local surfaceSamples: { Vector3 } = {} -- recent garnish spots, for the steam effect

local function blockKey(bx: number, by: number, bz: number): number
	return bx + blocksX * (by + blocksY * bz)
end

local function blockCoords(key: number): (number, number, number)
	local bx = key % blocksX
	local rest = key // blocksX
	return bx, rest % blocksY, rest // blocksY
end

local function markBlock(bx: number, by: number, bz: number)
	if bx < 0 or by < 0 or bz < 0 or bx >= blocksX or by >= blocksY or bz >= blocksZ then
		return
	end
	local key = blockKey(bx, by, bz)
	if not dirtyBlocks[key] then
		dirtyBlocks[key] = true
		table.insert(dirtyOrder, key)
	end
end

local function filledCells(vx: number, vy: number, vz: number): number
	if vx < 0 or vy < 0 or vz < 0 then
		return 0
	end
	local filled = 0
	local x0, y0, z0 = vx * CELLS_PER_VOXEL, vy * CELLS_PER_VOXEL, vz * CELLS_PER_VOXEL
	for dz = 0, CELLS_PER_VOXEL - 1 do
		for dy = 0, CELLS_PER_VOXEL - 1 do
			for dx = 0, CELLS_PER_VOXEL - 1 do
				local x, y, z = x0 + dx, y0 + dy, z0 + dz
				if x < grid.sx and y < grid.sy and z < grid.sz and Grid.isEatable(grid:get(x, y, z)) then
					filled += 1
				end
			end
		end
	end
	return filled
end

-- Occupancy of one voxel: the share of its eatable cells, shaped so the pile reads as a heap of
-- pongal rather than the brick the grid would give (Dec 8 polish):
-- - Spoon heaps and scooped hollows: low-frequency noise raises the top by up to ~1 voxel in
--   some places and scoops it down ~2-3 studs in others. Each storey gets its own pattern.
-- - Wavy flanks: full voxels with open air beside them shrink by up to ~1.5 studs.
-- - Rounded shoulders: full voxels open both above and beside become small, so top edges slump.
-- - Small lumps (LUMP_SCALE) break up everything at the spoon scale.
-- All of this is visual only. Eating, aiming and the server use the grid; at most the terrain
-- sits a couple of studs above or below it, so walking feels the same.
local LUMP_SCALE = 0.45 -- small lumps, noise frequency per voxel
local HEAP_SCALE = 0.11 -- spoon heaps and hollows: features ~9 voxels (~36 studs) apart
local FLANK_SCALE = 0.17 -- waviness along the sides
local VOXELS_PER_STOREY = Config.STOREY_HEIGHT // CELLS_PER_VOXEL

local function heapNoise(vx: number, vy: number, vz: number): number
	local storey = vy // VOXELS_PER_STOREY
	return math.noise(vx * HEAP_SCALE + 0.43, storey * 7.31 + 0.5, vz * HEAP_SCALE + 0.27)
end

local function openSides(vx: number, vy: number, vz: number): number
	local open = 0
	if filledCells(vx - 1, vy, vz) == 0 then
		open += 1
	end
	if filledCells(vx + 1, vy, vz) == 0 then
		open += 1
	end
	if filledCells(vx, vy, vz - 1) == 0 then
		open += 1
	end
	if filledCells(vx, vy, vz + 1) == 0 then
		open += 1
	end
	return open
end

-- How many of a voxel's upper-layer cells are filled (0-4). A voxel whose lower layer is full and
-- upper layer empty is just the flat top of the pile, not a bite.
local function upperCells(vx: number, vy: number, vz: number): number
	local filled = 0
	local x0, y, z0 = vx * CELLS_PER_VOXEL, vy * CELLS_PER_VOXEL + 1, vz * CELLS_PER_VOXEL
	if y >= grid.sy then
		return 0
	end
	for dz = 0, 1 do
		for dx = 0, 1 do
			local x, z = x0 + dx, z0 + dz
			if x < grid.sx and z < grid.sz and Grid.isEatable(grid:get(x, y, z)) then
				filled += 1
			end
		end
	end
	return filled
end

-- The shape a full voxel on the surface gets: scooped hollows on top, wavy flanks, rounded
-- shoulders. 1 = no change.
local function surfaceShape(vx: number, vy: number, vz: number, n: number, airAbove: boolean, sides: number): number
	local occ = 1
	if airAbove then
		-- Scooped hollows where the heap noise is low.
		occ = 1 + math.min(0, heapNoise(vx, vy, vz) * 1.4 + n * 0.4)
	end
	if sides > 0 then
		local wave = math.noise(vx * FLANK_SCALE + 0.71, vy * FLANK_SCALE * 1.7 + 0.13, vz * FLANK_SCALE + 0.91)
		occ = math.min(occ, 0.72 + wave * 0.5)
		if airAbove then
			occ = math.min(occ, 0.42 + n * 0.2) -- rounded shoulder
		end
	end
	return math.clamp(occ, 0.3, 1)
end

local function voxelOccupancy(vx: number, vy: number, vz: number): (number, number)
	local filled = filledCells(vx, vy, vz)
	local n = math.noise(vx * LUMP_SCALE + 0.31, vy * LUMP_SCALE + 0.17, vz * LUMP_SCALE + 0.53)
	if filled == 0 then
		-- A heap grows on top of a full surface voxel where the heap noise is high. Over an open
		-- edge it stays small so the shoulder still rounds off.
		if filledCells(vx, vy - 1, vz) >= 6 then
			local h = heapNoise(vx, vy, vz) * 1.6 + n * 0.35 - 0.05
			if h > 0 then
				local cap = if openSides(vx, vy - 1, vz) > 0 then 0.15 else 0.85
				return math.min(cap, h), filled
			end
		end
		return 0, filled
	end
	local airAbove = filledCells(vx, vy + 1, vz) == 0
	local sides = openSides(vx, vy, vz)
	if filled == 8 then
		return surfaceShape(vx, vy, vz, n, airAbove, sides), filled
	end
	local linear = math.clamp(filled / 8 * 1.15 + n * 0.3, 0.08, 1)
	if not (airAbove or sides > 0) or (filled == 4 and upperCells(vx, vy, vz) == 0) then
		return linear, filled -- buried, or just the pile's flat top
	end
	-- Bitten into: the dent shows sooner than the share of cells left (one cell gone of eight
	-- already sinks it about half a stud), and it keeps the surface shape around it.
	local share = filled / 8
	local bitten = math.clamp(share * share * 1.05 + n * 0.12, 0.06, 1)
	return math.min(linear, bitten * surfaceShape(vx, vy, vz, n, airAbove, sides)), filled
end

local function writeRegion(vx0: number, vy0: number, vz0: number, nx: number, ny: number, nz: number)
	local materials, occupancies = {}, {}
	for ix = 1, nx do
		local mx, ox = {}, {}
		for iy = 1, ny do
			local my, oy = {}, {}
			for iz = 1, nz do
				local occ = voxelOccupancy(vx0 + ix - 1, vy0 + iy - 1, vz0 + iz - 1)
				my[iz] = if occ > 0 then MATERIAL else Enum.Material.Air
				oy[iz] = occ
			end
			mx[iy], ox[iy] = my, oy
		end
		materials[ix], occupancies[ix] = mx, ox
	end
	local origin = Vector3.new(Config.ORIGIN.x, Config.ORIGIN.y, Config.ORIGIN.z)
	local min = origin + Vector3.new(vx0, vy0, vz0) * VOXEL
	local region = Region3.new(min, min + Vector3.new(nx, ny, nz) * VOXEL)
	terrain:WriteVoxels(region, VOXEL, materials, occupancies)
end

----------------------------------------------------------------------
-- Garnish
----------------------------------------------------------------------
-- Well-mixed per-cell random number (a linear hash would line toppings up in rows).
-- Only used when a block's toppings are redone, so the small allocation is fine.
local function hash01(idx: number, salt: number): number
	return Random.new(idx * 131 + salt):NextNumber()
end

local function clearGarnish(key: number)
	local list = garnishByBlock[key]
	if list then
		for _, p in list do
			PongalGarnish.release(p)
		end
		garnishByBlock[key] = nil
	end
end

local function placeGarnish(key: number)
	clearGarnish(key)
	local rate = PongalGarnish.rate()
	if rate <= 0 then
		return
	end
	local bx, by, bz = blockCoords(key)
	local list = {}
	for z = bz * BLOCK_CELLS, math.min(grid.sz, (bz + 1) * BLOCK_CELLS) - 1 do
		for x = bx * BLOCK_CELLS, math.min(grid.sx, (bx + 1) * BLOCK_CELLS) - 1 do
			for y = math.min(grid.sy, (by + 1) * BLOCK_CELLS) - 1, by * BLOCK_CELLS, -1 do
				local t = grid:get(x, y, z)
				if Grid.isEatable(t) then
					-- Only the top cell of each column in this block, and only if open air is above it.
					local idx = grid:index(x, y, z)
					-- Loose groups with bare patches between them, not an even sprinkle.
					local clump = math.clamp(1 + 2.2 * math.noise(x * CLUMP_SCALE + 0.37, y * 0.05, z * CLUMP_SCALE + 0.61), 0, 3)
					if grid:get(x, y + 1, z) == Grid.EMPTY and hash01(idx, 31) < rate * clump then
						local cx, cy, cz = Grid.cellCenter(Config, x, y, z)
						local hit = workspace:Raycast(Vector3.new(cx, cy + GARNISH_RAY, cz), Vector3.new(0, -GARNISH_RAY - 6, 0), rayParams)
						-- Skip steep spots (the rounded shoulders): a topping there would overhang.
						if hit and hit.Normal.Y >= MIN_GARNISH_NORMAL_Y then
							local p = PongalGarnish.acquire(idx, hash01(idx, 37), hit.Position, hit.Normal)
							if p then
								table.insert(list, p)
								if #surfaceSamples < 64 then
									table.insert(surfaceSamples, hit.Position)
								else
									surfaceSamples[(idx % 64) + 1] = hit.Position
								end
							end
						end
					end
					break
				elseif t ~= Grid.EMPTY then
					break -- a slab: nothing below it belongs to this surface
				end
			end
		end
	end
	if #list > 0 then
		garnishByBlock[key] = list
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function PileTerrain.init()
	local variant = MaterialService:FindFirstChild(VARIANT)
	if variant and variant:IsA("MaterialVariant") then
		MaterialService:SetBaseMaterialOverride(MATERIAL, VARIANT)
	end
	terrain:SetMaterialColor(MATERIAL, TINT)
	PongalGarnish.init()
end

-- Called with a fresh grid (first snapshot, or a resync): redraw everything.
function PileTerrain.reset(newGrid: any)
	grid = newGrid
	blocksX = math.ceil(grid.sx / BLOCK_CELLS)
	blocksY = math.ceil(grid.sy / BLOCK_CELLS)
	blocksZ = math.ceil(grid.sz / BLOCK_CELLS)
	for key in garnishByBlock do
		clearGarnish(key)
	end
	table.clear(dirtyBlocks)
	table.clear(dirtyOrder)
	table.clear(garnishDue)
	table.clear(surfaceSamples)
	terrain:Clear()
	local nv = BLOCK_VOXELS
	writeRegion(0, 0, 0, blocksX * nv, blocksY * nv, blocksZ * nv)
	local now = os.clock()
	for bz = 0, blocksZ - 1 do
		for by = 0, blocksY - 1 do
			for bx = 0, blocksX - 1 do
				garnishDue[blockKey(bx, by, bz)] = now
			end
		end
	end
end

-- A pile cell changed: its voxel's block must be rewritten. A voxel's occupancy also depends on
-- the voxels just above and below it (surface lumps), and toppings sit on top of the column, so a
-- cell in the top or bottom voxel layer of a block also dirties the block above or below.
function PileTerrain.markCell(x: number, y: number, z: number)
	if not grid then
		return
	end
	-- A voxel's shape depends on the voxels next to it (one step in any direction: open sides,
	-- air above, the voxel below), so a cell change can reshape neighbouring voxels. Mark every
	-- block that holds a voxel within one step; usually that's just this cell's own block.
	local vx, vy, vz = x // CELLS_PER_VOXEL, y // CELLS_PER_VOXEL, z // CELLS_PER_VOXEL
	local bxLo, bxHi = (vx - 1) // BLOCK_VOXELS, (vx + 1) // BLOCK_VOXELS
	local byLo, byHi = (vy - 1) // BLOCK_VOXELS, (vy + 1) // BLOCK_VOXELS
	local bzLo, bzHi = (vz - 1) // BLOCK_VOXELS, (vz + 1) // BLOCK_VOXELS
	for bz = bzLo, bzHi do
		for by = byLo, byHi do
			for bx = bxLo, bxHi do
				markBlock(bx, by, bz)
			end
		end
	end
end

function PileTerrain.step()
	if not grid then
		return
	end
	local written = 0
	while written < MAX_BLOCKS_PER_STEP and #dirtyOrder > 0 do
		local key = table.remove(dirtyOrder, 1) :: number
		dirtyBlocks[key] = nil
		local bx, by, bz = blockCoords(key)
		local nv = BLOCK_VOXELS
		writeRegion(bx * nv, by * nv, bz * nv, nv, nv, nv)
		garnishDue[key] = os.clock()
		written += 1
	end
	-- Garnish waits a moment after the write, so its raycast hits the new terrain surface.
	local now = os.clock()
	local placed = 0
	for key, at in garnishDue do
		if now - at >= 0.05 then
			garnishDue[key] = nil
			placeGarnish(key)
			placed += 1
			if placed >= 24 then
				break
			end
		end
	end
end

function PileTerrain.setEffectsLevel(level: string)
	if PongalGarnish.setEffectsLevel(level) and grid then
		local now = os.clock()
		for bz = 0, blocksZ - 1 do
			for by = 0, blocksY - 1 do
				for bx = 0, blocksX - 1 do
					garnishDue[blockKey(bx, by, bz)] = now
				end
			end
		end
	end
end

-- A point on the pile surface near `near` (for steam wisps), or nil.
function PileTerrain.surfacePointNear(near: Vector3, maxDistance: number): Vector3?
	local n = #surfaceSamples
	for _ = 1, 8 do
		local p = surfaceSamples[math.random(1, math.max(1, n))]
		if p and (p - near).Magnitude < maxDistance then
			return p
		end
	end
	return nil
end

function PileTerrain.destroy()
	for key in garnishByBlock do
		clearGarnish(key)
	end
	PongalGarnish.destroy()
	terrain:Clear()
	grid = nil
end

return PileTerrain
