--!strict
-- Client-side pile visualizer: syncs Grid via snapshot/delta, renders only exposed cells
-- within viewChunks using pooled Ball Parts, rebuilds within REBUILD_BUDGET_MS, and animates moves.
-- Owner: agy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Grid = require(Shared:WaitForChild("Grid"))
local PongalLook = require(script.Parent:WaitForChild("PongalLook")) -- shape, colour, garnish (Claude)
local PileTerrain = require(script.Parent:WaitForChild("PileTerrain")) -- the pile as one soft mass (Claude)
local Net = require(Shared:WaitForChild("Net"))

local PileRenderer = {}

type Chunk = {
	key: number,
	cx: number,
	cy: number,
	cz: number,
	minX: number,
	minY: number,
	minZ: number,
	maxX: number,
	maxY: number,
	maxZ: number,
	partsByIdx: { [number]: BasePart },
	typeByIdx: { [number]: number },
	dirty: boolean,
	visible: boolean,
	rebuildPhase: number,
	rebuildCursor: number,
}

type MoveAnim = {
	sx: number,
	sy: number,
	sz: number,
	ex: number,
	ey: number,
	ez: number,
	elapsed: number,
	duration: number,
}

local OFFSCREEN_CF = CFrame.new(0, -5000, 0)
local PART_SIZE = Vector3.new(Config.CELL * 1.2, Config.CELL * 1.2, Config.CELL * 1.2)
local MOVE_DURATION = 0.095
local MAX_ACTIVE_MOVES = 1200
local MAX_PENDING_DELTAS = 500
local INITIAL_RETRY_DELAY = 1.25
local MAX_RETRY_DELAY = 8.0
local MAX_PARTS_PER_FRAME = 300
local MAX_CELLS_PER_FRAME = 8192
local CHAR_COLLISION_RADIUS_CELLS = 6

local VIEW_RADIUS_CELLS: { [string]: number } = {
	Low = 20,
	Medium = 28,
	High = 40,
	Ultra = 64,
}

local localPlayer = Players.LocalPlayer

local pileFolder: Folder = (function()
	local existing = workspace:FindFirstChild("PileParts")
	if existing and existing:IsA("Folder") then
		existing:ClearAllChildren()
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "PileParts"
	f.Parent = workspace
	return f
end)()

local grid: any = nil
local currentVersion = -1
local recovering = true
local pendingDeltas: { [number]: { setsBuf: buffer, movesBuf: buffer } } = {}
local pendingDeltaCount = 0
local lastSnapshotRequestClock = -10
local retryDelay = INITIAL_RETRY_DELAY
local behindSinceClock: number? = nil

local chunkCountX, chunkCountY, chunkCountZ = 0, 0, 0
local chunks: { Chunk } = {}
local chunkByKey: { [number]: Chunk } = {}
local dirtyQueue: { Chunk } = {}
local dirtySet: { [Chunk]: boolean } = {}

local partPool: { BasePart } = {}
local activeMoves: { [number]: MoveAnim } = {}
local activeMoveCount = 0

local currentTier = "Medium"
local viewRadiusCells = VIEW_RADIUS_CELLS.Medium
local shadowsEnabled = Config.GRAPHICS.Medium.shadows
local effectsLevel = Config.GRAPHICS.Medium.effects
local visibilityDirty = true
local lastCamCellKeyX, lastCamCellKeyY, lastCamCellKeyZ = -9999, -9999, -9999
local lastCharCellKeyX, lastCharCellKeyY, lastCharCellKeyZ = -9999, -9999, -9999
local lastHasChar = false
local lastBulkMoveCost = 0.0005

-- Reusable scratch buffers for BulkMoveTo (one transform per part per frame)
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}
local pendingPartSlot: { [BasePart]: number } = {}
local removeIdxScratch: { number } = {}
local finishedMovesScratch: { number } = {}
local connections: { RBXScriptConnection } = {}

local COLOR_MAP: { [number]: { number } } = {
	[Config.CellType.VEN] = Config.COLORS.VEN,
	[Config.CellType.SAKKARAI] = Config.COLORS.SAKKARAI,
	[Config.CellType.PAANAI] = Config.COLORS.PAANAI,
	[Config.CellType.NEI] = Config.COLORS.NEI,
}

local function clampByte(v: number): number
	if v < 0 then
		return 0
	elseif v > 255 then
		return 255
	end
	return math.floor(v + 0.5)
end

-- Deterministic per-cell jitter so the pile looks like a heap of pongal, not an egg tray.
local function hash01(idx: number, salt: number): number
	return ((idx * 2654435761 + salt * 40503) % 1000003) / 1000003
end

-- The pongal look (lump shape, placement, colour, material, garnish) lives in PongalLook.
local function cellSize(idx: number): Vector3
	return PongalLook.size(idx)
end

local function cellCFrame(idx: number, px: number, py: number, pz: number): CFrame
	return PongalLook.cframe(idx, px, py, pz)
end

local function cellColor(idx: number, t: number): Color3
	return PongalLook.color(idx, t)
end

local function createPooledPart(): BasePart
	-- A rice-clump mesh when PongalLook could build them, otherwise a ball.
	local p = PongalLook.newLumpPart()
	if not p then
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		p = ball
	end
	assert(p)
	p.Name = "PongalCell"
	p.Size = PART_SIZE
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = shadowsEnabled
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = OFFSCREEN_CF
	p.Parent = pileFolder
	return p
end

local function prewarmPool(count: number)
	for _ = 1, count do
		table.insert(partPool, createPooledPart())
	end
end

local function acquirePart(idx: number, t: number): BasePart
	local p: BasePart
	local poolLen = #partPool
	if poolLen > 0 then
		p = partPool[poolLen]
		partPool[poolLen] = nil
	else
		p = createPooledPart()
	end
	p.CanCollide = true
	p.CastShadow = shadowsEnabled
	p.Size = cellSize(idx)
	p.Color = cellColor(idx, t)
	PongalLook.style(p, t)
	return p
end

local queuePartTransform
function queuePartTransform(part: BasePart, cf: CFrame)
	local slot = pendingPartSlot[part]
	if slot then
		bulkCFrames[slot] = cf
	else
		local idx = #bulkParts + 1
		bulkParts[idx] = part
		bulkCFrames[idx] = cf
		pendingPartSlot[part] = idx
	end
	if cf ~= OFFSCREEN_CF then
		local g, gcf = PongalLook.garnishTransform(part, cf)
		if g and gcf then
			queuePartTransform(g, gcf)
		end
	end
end

local function releasePart(p: BasePart)
	p.CanCollide = false
	queuePartTransform(p, OFFSCREEN_CF)
	local g = PongalLook.detachGarnish(p)
	if g then
		queuePartTransform(g, PongalLook.OFFSCREEN_CF)
	end
	table.insert(partPool, p)
end

local function chunkKey(cx: number, cy: number, cz: number): number
	return cx + chunkCountX * (cy + chunkCountY * cz)
end

local function queueDirtyChunk(chunk: Chunk)
	chunk.dirty = true
	chunk.rebuildPhase = 0
	chunk.rebuildCursor = 0
	if not dirtySet[chunk] then
		dirtySet[chunk] = true
		table.insert(dirtyQueue, chunk)
	end
end

local useTerrain = Config.PILE_STYLE == "terrain"

local function markCellAndBoundaryDirty(x: number, y: number, z: number)
	if not grid then
		return
	end
	if useTerrain then
		PileTerrain.markCell(x, y, z)
		return
	end
	local cSize = Config.CHUNK
	local cx = math.floor(x / cSize)
	local cy = math.floor(y / cSize)
	local cz = math.floor(z / cSize)

	local center = chunkByKey[chunkKey(cx, cy, cz)]
	if center then
		queueDirtyChunk(center)
	end

	local lx = x % cSize
	local ly = y % cSize
	local lz = z % cSize

	if lx == 0 and cx > 0 then
		local n = chunkByKey[chunkKey(cx - 1, cy, cz)]
		if n then queueDirtyChunk(n) end
	elseif lx == cSize - 1 and cx + 1 < chunkCountX then
		local n = chunkByKey[chunkKey(cx + 1, cy, cz)]
		if n then queueDirtyChunk(n) end
	end

	if ly == 0 and cy > 0 then
		local n = chunkByKey[chunkKey(cx, cy - 1, cz)]
		if n then queueDirtyChunk(n) end
	elseif ly == cSize - 1 and cy + 1 < chunkCountY then
		local n = chunkByKey[chunkKey(cx, cy + 1, cz)]
		if n then queueDirtyChunk(n) end
	end

	if lz == 0 and cz > 0 then
		local n = chunkByKey[chunkKey(cx, cy, cz - 1)]
		if n then queueDirtyChunk(n) end
	elseif lz == cSize - 1 and cz + 1 < chunkCountZ then
		local n = chunkByKey[chunkKey(cx, cy, cz + 1)]
		if n then queueDirtyChunk(n) end
	end
end

local function releaseChunkParts(chunk: Chunk)
	for idx, part in chunk.partsByIdx do
		releasePart(part)
		chunk.partsByIdx[idx] = nil
		chunk.typeByIdx[idx] = nil
	end
	chunk.dirty = true
end

local function initChunks(sx: number, sy: number, sz: number)
	for _, chunk in chunks do
		releaseChunkParts(chunk)
	end
	table.clear(chunks)
	table.clear(chunkByKey)
	table.clear(dirtyQueue)
	table.clear(dirtySet)
	table.clear(activeMoves)
	activeMoveCount = 0

	local cSize = Config.CHUNK
	chunkCountX = math.ceil(sx / cSize)
	chunkCountY = math.ceil(sy / cSize)
	chunkCountZ = math.ceil(sz / cSize)

	for cz = 0, chunkCountZ - 1 do
		for cy = 0, chunkCountY - 1 do
			for cx = 0, chunkCountX - 1 do
				local k = chunkKey(cx, cy, cz)
				local minX = cx * cSize
				local minY = cy * cSize
				local minZ = cz * cSize
				local chunk: Chunk = {
					key = k,
					cx = cx,
					cy = cy,
					cz = cz,
					minX = minX,
					minY = minY,
					minZ = minZ,
					maxX = math.min(sx - 1, minX + cSize - 1),
					maxY = math.min(sy - 1, minY + cSize - 1),
					maxZ = math.min(sz - 1, minZ + cSize - 1),
					partsByIdx = {},
					typeByIdx = {},
					dirty = true,
					visible = false,
					rebuildPhase = 0,
					rebuildCursor = 0,
				}
				table.insert(chunks, chunk)
				chunkByKey[k] = chunk
			end
		end
	end
	visibilityDirty = true
end

local function rebuildChunkBudgeted(
	chunk: Chunk,
	frameStart: number,
	rebuildCutoff: number,
	workState: { partsTouched: number, cellsScanned: number }
): boolean
	if not grid or not chunk.visible then
		chunk.dirty = false
		chunk.rebuildPhase = 0
		chunk.rebuildCursor = 0
		return true
	end

	local partsByIdx = chunk.partsByIdx
	local typeByIdx = chunk.typeByIdx

	if chunk.rebuildPhase == 0 then
		-- Track which existing parts are no longer exposed/eatable
		for idx in partsByIdx do
			local x, y, z = grid:coords(idx)
			local t = grid:getIdx(idx)
			if not (Grid.isEatable(t) and grid:isExposed(x, y, z)) then
				table.insert(removeIdxScratch, idx)
			end
		end
		for _, idx in removeIdxScratch do
			local p = partsByIdx[idx]
			if p then
				releasePart(p)
				workState.partsTouched += 1
			end
			partsByIdx[idx] = nil
			typeByIdx[idx] = nil
		end
		table.clear(removeIdxScratch)
		chunk.rebuildPhase = 1
		chunk.rebuildCursor = 0

		if workState.partsTouched >= MAX_PARTS_PER_FRAME or (os.clock() - frameStart) >= rebuildCutoff then
			return false
		end
	end

	local sizeX = chunk.maxX - chunk.minX + 1
	local sizeY = chunk.maxY - chunk.minY + 1
	local sizeZ = chunk.maxZ - chunk.minZ + 1
	local totalCells = sizeX * sizeY * sizeZ
	local xyStride = sizeX * sizeY
	local cursor = chunk.rebuildCursor

	while cursor < totalCells do
		local rx = cursor % sizeX
		local ry = math.floor(cursor / sizeX) % sizeY
		local rz = math.floor(cursor / xyStride)
		local x = chunk.minX + rx
		local y = chunk.minY + ry
		local z = chunk.minZ + rz

		local idx = grid:index(x, y, z)
		local t = grid:getIdx(idx)
		if Grid.isEatable(t) and grid:isExposed(x, y, z) then
			local existing = partsByIdx[idx]
			if existing then
				if typeByIdx[idx] ~= t then
					existing.Color = cellColor(idx, t)
					PongalLook.style(existing, t)
					typeByIdx[idx] = t
				end
			else
				local p = acquirePart(idx, t)
				PongalLook.attachGarnish(p, idx, t, grid, x, y, z)
				partsByIdx[idx] = p
				typeByIdx[idx] = t
				workState.partsTouched += 1

				local anim = activeMoves[idx]
				if anim then
					local u = math.min(1, anim.elapsed / anim.duration)
					local ease = 1 - (1 - u) * (1 - u)
					local px = anim.sx + (anim.ex - anim.sx) * ease
					local py = anim.sy + (anim.ey - anim.sy) * ease
					local pz = anim.sz + (anim.ez - anim.sz) * ease
					queuePartTransform(p, cellCFrame(idx, px, py, pz))
				else
					local wx, wy, wz = Grid.cellCenter(Config, x, y, z)
					queuePartTransform(p, cellCFrame(idx, wx, wy, wz))
				end
			end
		end

		cursor += 1
		workState.cellsScanned += 1

		if (workState.cellsScanned % 64 == 0) or (workState.partsTouched >= MAX_PARTS_PER_FRAME) then
			if
				workState.partsTouched >= MAX_PARTS_PER_FRAME
				or workState.cellsScanned >= MAX_CELLS_PER_FRAME
				or (os.clock() - frameStart) >= rebuildCutoff
			then
				chunk.rebuildCursor = cursor
				return false
			end
		end
	end

	chunk.dirty = false
	chunk.rebuildPhase = 0
	chunk.rebuildCursor = 0
	return true
end

local function requestSnapshotIfDue()
	local now = os.clock()
	local waitTime = if lastSnapshotRequestClock < 0 then 0 else retryDelay
	if now - lastSnapshotRequestClock >= waitTime then
		lastSnapshotRequestClock = now
		retryDelay = math.min(MAX_RETRY_DELAY, retryDelay * 1.8)
		Net.get("RequestSnapshot"):FireServer()
	end
end

local function applyDelta(version: number, setsBuf: buffer, movesBuf: buffer)
	currentVersion = version
	local sets = Grid.unpackSets(setsBuf)
	for _, change in sets do
		local idx = change[1]
		local t = change[2]
		grid:setIdx(idx, t)
		local x, y, z = grid:coords(idx)
		markCellAndBoundaryDirty(x, y, z)
		if activeMoves[idx] then
			activeMoves[idx] = nil
			activeMoveCount = math.max(0, activeMoveCount - 1)
		end
	end

	local moves = Grid.unpackMoves(movesBuf)
	for _, move in moves do
		local fromIdx = move[1]
		local toIdx = move[2]
		local t = grid:getIdx(fromIdx)
		grid:setIdx(fromIdx, Grid.EMPTY)
		grid:setIdx(toIdx, t)

		local fx, fy, fz = grid:coords(fromIdx)
		local tx, ty, tz = grid:coords(toIdx)
		markCellAndBoundaryDirty(fx, fy, fz)
		markCellAndBoundaryDirty(tx, ty, tz)

		local sx, sy, sz = Grid.cellCenter(Config, fx, fy, fz)
		local prevAnim = activeMoves[fromIdx]
		if prevAnim then
			local u = math.min(1, prevAnim.elapsed / prevAnim.duration)
			local ease = 1 - (1 - u) * (1 - u)
			sx = prevAnim.sx + (prevAnim.ex - prevAnim.sx) * ease
			sy = prevAnim.sy + (prevAnim.ey - prevAnim.sy) * ease
			sz = prevAnim.sz + (prevAnim.ez - prevAnim.sz) * ease
			activeMoves[fromIdx] = nil
			activeMoveCount = math.max(0, activeMoveCount - 1)
		end

		if activeMoveCount < MAX_ACTIVE_MOVES and Grid.isEatable(t) then
			local ex, ey, ez = Grid.cellCenter(Config, tx, ty, tz)
			if not activeMoves[toIdx] then
				activeMoveCount += 1
			end
			activeMoves[toIdx] = {
				sx = sx,
				sy = sy,
				sz = sz,
				ex = ex,
				ey = ey,
				ez = ez,
				elapsed = 0,
				duration = MOVE_DURATION,
			}
		end
	end
end

local function pruneObsoletePendingDeltas()
	if pendingDeltaCount == 0 then
		return
	end
	local toRemove: { number }? = nil
	for ver in pendingDeltas do
		if ver <= currentVersion then
			if not toRemove then
				toRemove = {}
			end
			table.insert(toRemove :: { number }, ver)
		end
	end
	if toRemove then
		for _, ver in toRemove do
			pendingDeltas[ver] = nil
			pendingDeltaCount = math.max(0, pendingDeltaCount - 1)
		end
	end
end

local function replayContiguousDeltas()
	while grid do
		local nextVer = currentVersion + 1
		local entry = pendingDeltas[nextVer]
		if not entry then
			break
		end
		pendingDeltas[nextVer] = nil
		pendingDeltaCount = math.max(0, pendingDeltaCount - 1)
		applyDelta(nextVer, entry.setsBuf, entry.movesBuf)
	end
end

local function updateRecoveryState()
	pruneObsoletePendingDeltas()
	if not grid or pendingDeltaCount > 0 then
		recovering = true
		return
	end
	local repVer = ReplicatedStorage:GetAttribute("PileVersion")
	if type(repVer) == "number" and repVer > currentVersion then
		-- Keep recovering state if already recovering until caught up to PileVersion
		return
	end
	recovering = false
	behindSinceClock = nil
	retryDelay = INITIAL_RETRY_DELAY
	lastSnapshotRequestClock = -10
end

local function onPileSnapshot(version: number, sx: number, sy: number, sz: number, rle: buffer)
	-- Reject out-of-order snapshots older than what we have already applied
	if grid ~= nil and version < currentVersion then
		return
	end

	if grid == nil or version > currentVersion then
		local decoded = Grid.decodeRLE(sx, sy, sz, rle)
		decoded.openNegX = Config.OPEN_NEG_X
		grid = decoded
		currentVersion = version
		initChunks(sx, sy, sz)
		if useTerrain then
			PileTerrain.reset(decoded)
		end
	end

	pruneObsoletePendingDeltas()
	replayContiguousDeltas()
	updateRecoveryState()
	if recovering then
		requestSnapshotIfDue()
	end
end

local function onPileDelta(version: number, setsBuf: buffer, movesBuf: buffer)
	if version <= currentVersion then
		return
	end

	if grid and version == currentVersion + 1 then
		applyDelta(version, setsBuf, movesBuf)
		replayContiguousDeltas()
		updateRecoveryState()
		return
	end

	-- Buffer out-of-order / future deltas during gap or before initial snapshot
	if not pendingDeltas[version] then
		if pendingDeltaCount >= MAX_PENDING_DELTAS then
			table.clear(pendingDeltas)
			pendingDeltaCount = 0
		end
		pendingDeltas[version] = { setsBuf = setsBuf, movesBuf = movesBuf }
		pendingDeltaCount += 1
	end
	recovering = true
	requestSnapshotIfDue()
end

function PileRenderer.init(initialTier: string?)
	if useTerrain then
		PileTerrain.init()
	else
		PongalLook.init() -- builds the rice-clump meshes before the pool is filled
		prewarmPool(250)
	end
	PileRenderer.setQualityTier(initialTier or "Medium")

	table.insert(connections, Net.get("PileSnapshot").OnClientEvent:Connect(onPileSnapshot))
	table.insert(connections, Net.get("PileDelta").OnClientEvent:Connect(onPileDelta))

	if not grid then
		recovering = true
		requestSnapshotIfDue()
	end
end

function PileRenderer.setQualityTier(tierName: string)
	local cfg = (Config.GRAPHICS :: any)[tierName] or Config.GRAPHICS.Medium
	currentTier = tierName
	local oldShadows = shadowsEnabled
	local oldEffects = effectsLevel
	viewRadiusCells = VIEW_RADIUS_CELLS[tierName] or VIEW_RADIUS_CELLS.Medium
	shadowsEnabled = cfg.shadows
	effectsLevel = cfg.effects
	PongalLook.setEffectsLevel(effectsLevel)
	PileTerrain.setEffectsLevel(effectsLevel)
	visibilityDirty = true

	if oldShadows ~= shadowsEnabled or oldEffects ~= effectsLevel then
		for _, chunk in chunks do
			for idx, part in chunk.partsByIdx do
				part.CastShadow = shadowsEnabled
				local t = chunk.typeByIdx[idx]
				if t then
					PongalLook.style(part, t)
				end
			end
		end
		for _, part in partPool do
			part.CastShadow = shadowsEnabled
		end
	end
end

function PileRenderer.getGrid(): any
	return grid
end

function PileRenderer.getVersion(): number
	return currentVersion
end

function PileRenderer.isReady(): boolean
	return grid ~= nil and not recovering
end

function PileRenderer.getQualityTier(): string
	return currentTier
end

local function chunkDistSqToCellPoint(chunk: Chunk, px: number, py: number, pz: number): number
	local nx = math.clamp(px, chunk.minX, chunk.maxX + 1)
	local ny = math.clamp(py, chunk.minY, chunk.maxY + 1)
	local nz = math.clamp(pz, chunk.minZ, chunk.maxZ + 1)
	local dx = nx - px
	local dy = ny - py
	local dz = nz - pz
	return dx * dx + dy * dy + dz * dz
end

local function updateVisibility(
	camCellX: number,
	camCellY: number,
	camCellZ: number,
	hasChar: boolean,
	charCellX: number,
	charCellY: number,
	charCellZ: number
)
	local camR2 = viewRadiusCells * viewRadiusCells
	local charR2 = CHAR_COLLISION_RADIUS_CELLS * CHAR_COLLISION_RADIUS_CELLS
	for _, chunk in chunks do
		local nearCamera = chunkDistSqToCellPoint(chunk, camCellX, camCellY, camCellZ) <= camR2
		local nearChar = hasChar and (chunkDistSqToCellPoint(chunk, charCellX, charCellY, charCellZ) <= charR2)
		local shouldBeVisible = nearCamera or nearChar
		if shouldBeVisible ~= chunk.visible then
			chunk.visible = shouldBeVisible
			if shouldBeVisible then
				queueDirtyChunk(chunk)
			else
				releaseChunkParts(chunk)
			end
		end
	end
end

function PileRenderer.step(dt: number, cameraPos: Vector3)
	-- Monitor PileVersion replication and drive snapshot recovery with backoff
	local repVer = ReplicatedStorage:GetAttribute("PileVersion")
	if not grid or recovering then
		updateRecoveryState()
		if not grid or recovering then
			requestSnapshotIfDue()
		end
	elseif type(repVer) == "number" and repVer > currentVersion then
		local now = os.clock()
		if not behindSinceClock then
			behindSinceClock = now
		elseif now - behindSinceClock >= 0.6 then
			recovering = true
			requestSnapshotIfDue()
		end
	else
		behindSinceClock = nil
	end

	if not grid then
		return
	end
	if useTerrain then
		table.clear(activeMoves) -- settling moves need no animation: the terrain just reshapes
		activeMoveCount = 0
		PileTerrain.step()
		return
	end

	local frameStart = os.clock()
	local totalBudgetSec = Config.REBUILD_BUDGET_MS / 1000
	local rebuildCutoff = math.max(totalBudgetSec * 0.25, totalBudgetSec - lastBulkMoveCost)

	local camCellX, camCellY, camCellZ = Grid.worldToCell(Config, cameraPos.X, cameraPos.Y, cameraPos.Z)
	local camKeyX, camKeyY, camKeyZ = math.floor(camCellX), math.floor(camCellY), math.floor(camCellZ)

	local hasChar = false
	local charCellX, charCellY, charCellZ = 0, 0, 0
	local charKeyX, charKeyY, charKeyZ = 0, 0, 0
	local char = localPlayer.Character
	if char then
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local pos = root.Position
			charCellX, charCellY, charCellZ = Grid.worldToCell(Config, pos.X, pos.Y, pos.Z)
			charKeyX, charKeyY, charKeyZ = math.floor(charCellX), math.floor(charCellY), math.floor(charCellZ)
			hasChar = true
		end
	end

	if
		visibilityDirty
		or camKeyX ~= lastCamCellKeyX
		or camKeyY ~= lastCamCellKeyY
		or camKeyZ ~= lastCamCellKeyZ
		or hasChar ~= lastHasChar
		or (hasChar and (charKeyX ~= lastCharCellKeyX or charKeyY ~= lastCharCellKeyY or charKeyZ ~= lastCharCellKeyZ))
	then
		lastCamCellKeyX, lastCamCellKeyY, lastCamCellKeyZ = camKeyX, camKeyY, camKeyZ
		lastHasChar = hasChar
		lastCharCellKeyX, lastCharCellKeyY, lastCharCellKeyZ = charKeyX, charKeyY, charKeyZ
		visibilityDirty = false
		updateVisibility(camCellX, camCellY, camCellZ, hasChar, charCellX, charCellY, charCellZ)
	end

	-- Advance smooth move animations first so newly built or existing parts get one final transform
	if activeMoveCount > 0 then
		local cSize = Config.CHUNK
		for idx, anim in activeMoves do
			anim.elapsed += dt
			local u = math.min(1, anim.elapsed / anim.duration)
			local ease = 1 - (1 - u) * (1 - u)

			local x, y, z = grid:coords(idx)
			local chunk = chunkByKey[chunkKey(math.floor(x / cSize), math.floor(y / cSize), math.floor(z / cSize))]
			if chunk and chunk.visible then
				local p = chunk.partsByIdx[idx]
				if p then
					local px = anim.sx + (anim.ex - anim.sx) * ease
					local py = anim.sy + (anim.ey - anim.sy) * ease
					local pz = anim.sz + (anim.ez - anim.sz) * ease
					queuePartTransform(p, cellCFrame(idx, px, py, pz))
				end
			end

			if u >= 1 then
				table.insert(finishedMovesScratch, idx)
			end
		end

		for _, idx in finishedMovesScratch do
			activeMoves[idx] = nil
			activeMoveCount = math.max(0, activeMoveCount - 1)
		end
		table.clear(finishedMovesScratch)
	end

	-- Prioritize character-collision chunks first, then nearest visible dirty chunks, within the frame budget
	if #dirtyQueue > 0 and (os.clock() - frameStart) < rebuildCutoff then
		if #dirtyQueue > 1 then
			local charR2 = CHAR_COLLISION_RADIUS_CELLS * CHAR_COLLISION_RADIUS_CELLS
			table.sort(dirtyQueue, function(a: Chunk, b: Chunk): boolean
				local aChar = hasChar and (chunkDistSqToCellPoint(a, charCellX, charCellY, charCellZ) <= charR2)
				local bChar = hasChar and (chunkDistSqToCellPoint(b, charCellX, charCellY, charCellZ) <= charR2)
				if aChar ~= bChar then
					return not aChar -- pop from tail so character collision chunks come first
				end
				local da = chunkDistSqToCellPoint(a, camCellX, camCellY, camCellZ)
				local db = chunkDistSqToCellPoint(b, camCellX, camCellY, camCellZ)
				return da > db -- pop from tail so closest is at the end
			end)
		end

		local workState = { partsTouched = 0, cellsScanned = 0 }
		while #dirtyQueue > 0 do
			local chunk = dirtyQueue[#dirtyQueue]
			if chunk.visible and chunk.dirty then
				local finished = rebuildChunkBudgeted(chunk, frameStart, rebuildCutoff, workState)
				if finished then
					dirtyQueue[#dirtyQueue] = nil
					dirtySet[chunk] = nil
				else
					break
				end
				if workState.partsTouched >= MAX_PARTS_PER_FRAME
					or workState.cellsScanned >= MAX_CELLS_PER_FRAME
					or (os.clock() - frameStart) >= rebuildCutoff
				then
					break
				end
			else
				chunk.dirty = false
				chunk.rebuildPhase = 0
				chunk.rebuildCursor = 0
				dirtyQueue[#dirtyQueue] = nil
				dirtySet[chunk] = nil
			end
		end
	end

	if #bulkParts > 0 then
		local bulkStart = os.clock()
		workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		local bulkCost = os.clock() - bulkStart
		lastBulkMoveCost = lastBulkMoveCost * 0.5 + math.min(bulkCost, totalBudgetSec * 0.6) * 0.5
		table.clear(bulkParts)
		table.clear(bulkCFrames)
		table.clear(pendingPartSlot)
	else
		lastBulkMoveCost = lastBulkMoveCost * 0.7
	end
end

function PileRenderer.destroy()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for _, chunk in chunks do
		releaseChunkParts(chunk)
	end
	if #bulkParts > 0 then
		workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(bulkParts)
		table.clear(bulkCFrames)
		table.clear(pendingPartSlot)
	end
	pileFolder:Destroy()
	PongalLook.destroy()
	PileTerrain.destroy()
end

return PileRenderer
