--!strict
-- How a pongal cell looks (Claude). PileRenderer asks this module for each drawn cell's size,
-- placement, colour and material, and for "garnish": cashews, raisins and cardamom on sakkarai
-- pongal (the old ven garnish, pepper, cumin and curry leaves, is kept for VEN cells).
--
-- Lumps are soft, irregular rice clumps: a few small meshes built once at startup with
-- EditableMesh (smooth "cauliflower" lobes, a slumped base). If the device will not make them
-- (memory budget, or the API is unavailable), lumps fall back to ball parts and the game looks
-- as before.
--
-- Everything is deterministic per cell index, so a cell looks the same every time it is drawn,
-- and nothing here allocates per frame.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local PongalLook = {}

local CELL = Config.CELL
local T = Config.CellType
local OFFSCREEN_CF = CFrame.new(0, -5100, 0)
local TAU = math.pi * 2

----------------------------------------------------------------------
-- Per-cell randomness
----------------------------------------------------------------------
local function hash01(idx: number, salt: number): number
	return ((idx * 2654435761 + salt * 40503) % 1000003) / 1000003
end

----------------------------------------------------------------------
-- Shape: soft, irregular lumps that overlap into one mass
----------------------------------------------------------------------
-- A clump mesh fills its box less than a ball does (its lobes reach the box, the creases do
-- not), so clumps are drawn a little wider to keep the heap closed.
local clumpWiden = 1

-- Half-sizes are kept per call (cheap) instead of stored.
local function halfSizes(idx: number): (number, number, number)
	-- Soft, slightly slumped scoops (3.0 to 4.0 studs across, 2.3 to 3.0 tall, on a 2-stud grid)
	-- that overlap their neighbours, so the heap reads as one porridge mass. Flatter than this
	-- looks like stacked pancakes on the slopes; rounder looks like balls.
	return CELL * (0.75 + hash01(idx, 6) * 0.25) * clumpWiden,
		CELL * (0.58 + hash01(idx, 5) * 0.17),
		CELL * (0.75 + hash01(idx, 7) * 0.25) * clumpWiden
end

function PongalLook.size(idx: number): Vector3
	local a, b, c = halfSizes(idx)
	return Vector3.new(a * 2, b * 2, c * 2)
end

local function rotation(idx: number): CFrame
	-- Any yaw; tilt up to ~25 degrees so the scoops are not all level.
	return CFrame.Angles((hash01(idx, 8) - 0.5) * 0.9, hash01(idx, 9) * TAU, (hash01(idx, 10) - 0.5) * 0.9)
end

function PongalLook.cframe(idx: number, px: number, py: number, pz: number): CFrame
	local j = CELL * 0.52 -- breaks up the grid rows
	local jy = CELL * 0.2
	return CFrame.new(
		px + (hash01(idx, 1) - 0.5) * 2 * j,
		py + (hash01(idx, 2) - 0.5) * 2 * jy,
		pz + (hash01(idx, 3) - 0.5) * 2 * j
	) * rotation(idx)
end

----------------------------------------------------------------------
-- Colour and material
----------------------------------------------------------------------
-- The PongalRice material is a cleaned photo of ven pongal (rice, dal, ghee; spices removed,
-- colour toned down so it does not go orange under the warm sun). These colours tint it.
-- Ven pongal: cream rice with yellow moong dal, a few golden ghee-soaked lumps.
local RICE = Color3.fromRGB(255, 240, 192)
local RICE_LIGHT = Color3.fromRGB(255, 247, 214)
local DAL = Color3.fromRGB(255, 228, 150)
local GHEE = Color3.fromRGB(252, 212, 120)
-- Sakkarai pongal (the whole pile since Dec 8): rice and dal cooked in jaggery and ghee, a warm
-- gold-brown. About 70% plain jaggery, 20% darker jaggery-rich lumps, 10% ghee-glossed gold.
local JAGGERY = Color3.fromRGB(204, 132, 64)
local JAGGERY_SOFT = Color3.fromRGB(214, 146, 76)
local JAGGERY_DARK = Color3.fromRGB(170, 100, 46)
local JAGGERY_GHEE = Color3.fromRGB(230, 166, 84)
local PAANAI = Color3.fromRGB(196, 108, 58) -- unglazed terracotta; darker reads as raw meat on a clump
local NEI = Color3.fromRGB(255, 222, 110)

function PongalLook.color(idx: number, t: number): Color3
	local h = hash01(idx, 11)
	if t == T.SAKKARAI then
		local g = hash01(idx, 12)
		if g < 0.1 then
			return JAGGERY_GHEE:Lerp(JAGGERY_SOFT, h * 0.5)
		elseif g < 0.3 then
			return JAGGERY_DARK:Lerp(JAGGERY, h * 0.4)
		end
		return JAGGERY:Lerp(JAGGERY_SOFT, h)
	elseif t == T.PAANAI then
		return PAANAI
	elseif t == T.NEI then
		return NEI
	end
	-- About 75% cooked rice, 18% dal-rich, 7% ghee pockets.
	local g = hash01(idx, 12)
	if g < 0.07 then
		return GHEE:Lerp(DAL, h * 0.5)
	elseif g < 0.25 then
		return DAL:Lerp(RICE, h * 0.4)
	end
	return RICE:Lerp(RICE_LIGHT, h)
end

local effectsLevel = "steam"
local RICE_VARIANT = "PongalRice" -- MaterialService.PongalRice (default.project.json)

-- Sets material, variant and reflectance for a lump of type t.
function PongalLook.style(part: BasePart, t: number)
	if t == T.NEI then
		part.Material = if effectsLevel == "minimal" then Enum.Material.SmoothPlastic else Enum.Material.Neon
		part.MaterialVariant = ""
		part.Reflectance = 0
	elseif t == T.PAANAI then
		part.Material = Enum.Material.Sandstone
		part.MaterialVariant = ""
		part.Reflectance = 0
	else
		-- Ven and sakkarai share the rice-grain material; the colour makes sakkarai caramel.
		part.Material = Enum.Material.SmoothPlastic
		part.MaterialVariant = RICE_VARIANT
		part.Reflectance = 0
	end
end

----------------------------------------------------------------------
-- Clump meshes
----------------------------------------------------------------------
type LumpMesh = {
	template: MeshPart,
	editable: EditableMesh, -- must stay alive: the MeshPart draws from it
	points: { Vector3 }, -- vertices in box space (-1..1 on each axis)
	normals: { Vector3 }, -- matching normals in box space (not unit length)
}

local CLUMP_SEEDS = { 7.3, 19.1, 33.7, 51.9 }
local lumpMeshes: { LumpMesh } = {}
local meshOf: { [BasePart]: LumpMesh } = {}
local nextMesh = 0

-- Unit icosphere subdivided `levels` times (level 2: 162 vertices, 320 triangles).
local function icosphere(levels: number): ({ Vector3 }, { { number } })
	local g = (1 + math.sqrt(5)) / 2
	local verts = {
		Vector3.new(-1, g, 0), Vector3.new(1, g, 0), Vector3.new(-1, -g, 0), Vector3.new(1, -g, 0),
		Vector3.new(0, -1, g), Vector3.new(0, 1, g), Vector3.new(0, -1, -g), Vector3.new(0, 1, -g),
		Vector3.new(g, 0, -1), Vector3.new(g, 0, 1), Vector3.new(-g, 0, -1), Vector3.new(-g, 0, 1),
	}
	for i, v in verts do
		verts[i] = v.Unit
	end
	local faces = {
		{ 1, 12, 6 }, { 1, 6, 2 }, { 1, 2, 8 }, { 1, 8, 11 }, { 1, 11, 12 }, { 2, 6, 10 }, { 6, 12, 5 },
		{ 12, 11, 3 }, { 11, 8, 7 }, { 8, 2, 9 }, { 4, 10, 5 }, { 4, 5, 3 }, { 4, 3, 7 }, { 4, 7, 9 },
		{ 4, 9, 10 }, { 5, 10, 6 }, { 3, 5, 12 }, { 7, 3, 11 }, { 9, 7, 8 }, { 10, 9, 2 },
	}
	for _ = 1, levels do
		local cache: { [number]: number } = {}
		local function mid(a: number, b: number): number
			local key = if a < b then a * 4096 + b else b * 4096 + a
			local found = cache[key]
			if found then
				return found
			end
			table.insert(verts, ((verts[a] + verts[b]) / 2).Unit)
			cache[key] = #verts
			return #verts
		end
		local nextFaces = {}
		for _, f in faces do
			local a, b, c = f[1], f[2], f[3]
			local ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
			table.insert(nextFaces, { a, ab, ca })
			table.insert(nextFaces, { b, bc, ab })
			table.insert(nextFaces, { c, ca, bc })
			table.insert(nextFaces, { ab, bc, ca })
		end
		faces = nextFaces
	end
	return verts, faces
end

-- One rice clump: big soft lobes plus rounded cluster bumps with creases between them
-- (0.5 - |noise|), and a base that slumps flat like a scoop set down.
local function buildLumpMesh(seed: number): LumpMesh?
	local verts, faces = icosphere(2)
	local pos: { Vector3 } = {}
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for i, v in verts do
		local lobes = math.noise(v.X * 1.2 + seed, v.Y * 1.2, v.Z * 1.2)
		local bumps = 0.5 - math.abs(math.noise(v.X * 2.7, v.Y * 2.7 + seed, v.Z * 2.7))
		local p = v * (1 + lobes * 0.3 + bumps * 0.09)
		if p.Y < -0.3 then
			p = Vector3.new(p.X * 1.06, -0.3 + (p.Y + 0.3) * 0.3, p.Z * 1.06)
		end
		pos[i] = p
		lo = lo:Min(p)
		hi = hi:Max(p)
	end
	-- Centre the bounding box on the origin: the part sits at the mesh origin, and the garnish
	-- maths below assumes the box is centred on the part.
	local centre, half = (lo + hi) / 2, (hi - lo) / 2
	for i, p in pos do
		pos[i] = p - centre
	end
	local normals: { Vector3 } = table.create(#pos, Vector3.zero)
	for _, f in faces do
		local a, b, c = pos[f[1]], pos[f[2]], pos[f[3]]
		local n = (b - a):Cross(c - a)
		for k = 1, 3 do
			normals[f[k]] += n
		end
	end

	local em = AssetService:CreateEditableMesh()
	if not em then
		return nil
	end
	local vIds, nIds = {}, {}
	for i, p in pos do
		vIds[i] = em:AddVertex(p)
		nIds[i] = em:AddNormal(normals[i].Unit)
	end
	-- Box-projected UVs so the rice texture lies flat on each side instead of smearing.
	local UV_SCALE = 0.55
	for _, f in faces do
		local a, b, c = pos[f[1]], pos[f[2]], pos[f[3]]
		local n = (b - a):Cross(c - a)
		local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
		local uvs = {}
		for k = 1, 3 do
			local p = pos[f[k]]
			local uv = if ay >= ax and ay >= az
				then Vector2.new(p.X, p.Z)
				elseif ax >= az then Vector2.new(p.Z, p.Y)
				else Vector2.new(p.X, p.Y)
			uvs[k] = em:AddUV(uv * UV_SCALE + Vector2.new(0.5, 0.5))
		end
		local faceId = em:AddTriangle(vIds[f[1]], vIds[f[2]], vIds[f[3]])
		em:SetFaceNormals(faceId, { nIds[f[1]], nIds[f[2]], nIds[f[3]] })
		em:SetFaceUVs(faceId, uvs)
	end

	local ok, part = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromObject(em), {
			CollisionFidelity = Enum.CollisionFidelity.Hull, -- players walk on the heap
		})
	end)
	if not ok or not part then
		warn("[PongalLook] clump mesh failed, using ball lumps:", part)
		em:Destroy()
		return nil
	end
	local template = part :: MeshPart

	-- The engine scales the mesh's bounding box to Part.Size, so keep surface points in box space.
	local points, boxNormals = {}, {}
	for i, p in pos do
		points[i] = p / half
		boxNormals[i] = normals[i] * half -- normals scale inversely to positions
	end
	return { template = template, editable = em, points = points, normals = boxNormals }
end

-- Builds the clump meshes (yields briefly). Safe to call more than once.
function PongalLook.init()
	if #lumpMeshes > 0 then
		return
	end
	for _, seed in CLUMP_SEEDS do
		local ok, mesh = pcall(buildLumpMesh, seed)
		if ok and mesh then
			table.insert(lumpMeshes, mesh)
		else
			if not ok then
				warn("[PongalLook] clump mesh error, using ball lumps:", mesh)
			end
			break
		end
	end
	if #lumpMeshes < #CLUMP_SEEDS then
		-- All or nothing, so the pile never mixes clumps and balls.
		for _, m in lumpMeshes do
			m.template:Destroy()
			m.editable:Destroy()
		end
		table.clear(lumpMeshes)
	end
	clumpWiden = if #lumpMeshes > 0 then 1.05 else 1
end

function PongalLook.usingClumps(): boolean
	return #lumpMeshes > 0
end

-- A new pooled lump: a clump mesh clone, or nil if the caller should make a ball part.
function PongalLook.newLumpPart(): BasePart?
	if #lumpMeshes == 0 then
		return nil
	end
	nextMesh = nextMesh % #lumpMeshes + 1
	local mesh = lumpMeshes[nextMesh]
	local p = mesh.template:Clone()
	meshOf[p] = mesh
	return p
end

-- Where on a clump the surface lies in world direction d (from the lump centre), with the
-- surface normal there. Offsets are world-axis aligned, like the lump's own rotation.
local function clumpSurface(mesh: LumpMesh, idx: number, d: Vector3): (Vector3, Vector3)
	local rot = rotation(idx)
	local a, b, c = halfSizes(idx)
	local scale = Vector3.new(a, b, c)
	-- The direction in box space: undo the rotation, then the per-axis stretch.
	local l = (rot:VectorToObjectSpace(d) / scale).Unit
	local best, bestDot = 1, -math.huge
	for i, q in mesh.points do
		local dot = q.Unit:Dot(l)
		if dot > bestDot then
			best, bestDot = i, dot
		end
	end
	local localPos = mesh.points[best] * scale
	local localNormal = (mesh.normals[best] / scale).Unit
	return rot:VectorToWorldSpace(localPos), rot:VectorToWorldSpace(localNormal)
end

----------------------------------------------------------------------
-- Garnish
----------------------------------------------------------------------
type GarnishKind = {
	name: string,
	size: Vector3,
	color: Color3,
	shape: Enum.PartType,
	material: Enum.Material,
	sink: number, -- how far into the lump it sits (studs)
}

-- Sized to read from a third-person camera 30-60 studs away; they sit proud of the surface.
local PEPPER: GarnishKind = { name = "Pepper", size = Vector3.new(0.44, 0.44, 0.44), color = Color3.fromRGB(20, 16, 14),
	shape = Enum.PartType.Ball, material = Enum.Material.SmoothPlastic, sink = 0.02 }
local CUMIN: GarnishKind = { name = "Cumin", size = Vector3.new(0.2, 0.16, 0.56), color = Color3.fromRGB(66, 40, 20),
	shape = Enum.PartType.Block, material = Enum.Material.SmoothPlastic, sink = -0.02 }
local CASHEW: GarnishKind = { name = "Cashew", size = Vector3.new(1.35, 0.55, 0.75), color = Color3.fromRGB(240, 192, 112),
	shape = Enum.PartType.Ball, material = Enum.Material.SmoothPlastic, sink = 0.04 }
local CURRY_LEAF: GarnishKind = { name = "CurryLeaf", size = Vector3.new(1.0, 0.14, 2.1), color = Color3.fromRGB(28, 94, 24),
	shape = Enum.PartType.Block, material = Enum.Material.SmoothPlastic, sink = -0.04 }
local RAISIN: GarnishKind = { name = "Raisin", size = Vector3.new(0.6, 0.42, 0.6), color = Color3.fromRGB(70, 34, 40),
	shape = Enum.PartType.Ball, material = Enum.Material.SmoothPlastic, sink = 0.06 }
local CARDAMOM: GarnishKind = { name = "Cardamom", size = Vector3.new(0.4, 0.34, 0.72), color = Color3.fromRGB(150, 170, 96),
	shape = Enum.PartType.Ball, material = Enum.Material.SmoothPlastic, sink = 0.04 }

-- Fraction of drawn cells that carry a garnish, per graphics tier.
-- Only lumps with open air above them get garnish (that is what the camera sees).
local GARNISH_RATE: { [string]: number } = { minimal = 0, steam = 0.16, full = 0.24, ultra = 0.28 }

local function pickKind(idx: number, t: number): GarnishKind?
	local h = hash01(idx, 21)
	if t == T.SAKKARAI then
		if h < 0.45 then
			return CASHEW
		end
		return if h < 0.8 then RAISIN else CARDAMOM
	elseif t ~= T.VEN then
		return nil
	end
	if h < 0.24 then
		return PEPPER
	elseif h < 0.52 then
		return CURRY_LEAF
	elseif h < 0.8 then
		return CASHEW
	end
	return CUMIN
end

local garnishFolder: Folder = (function()
	local existing = workspace:FindFirstChild("PileGarnish")
	if existing and existing:IsA("Folder") then
		existing:ClearAllChildren()
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "PileGarnish"
	f.Parent = workspace
	return f
end)()

local garnishPool: { Part } = {}
local garnishOf: { [BasePart]: Part } = {}
local garnishOffset: { [BasePart]: CFrame } = {} -- relative to the lump's centre, world-axis aligned

local function newGarnishPart(): Part
	local p = Instance.new("Part")
	p.Name = "Garnish"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = OFFSCREEN_CF
	p.Parent = garnishFolder
	return p
end

-- Distance from an ellipsoid's centre to its surface along world direction d.
local function surfaceDistance(idx: number, d: Vector3): number
	local a, b, c = halfSizes(idx)
	local l = rotation(idx):VectorToObjectSpace(d)
	return 1 / math.sqrt((l.X / a) ^ 2 + (l.Y / b) ^ 2 + (l.Z / c) ^ 2)
end


-- Decide whether this drawn cell gets a garnish and on which exposed side. Returns the garnish
-- part (positioned on the next transform) or nil.
function PongalLook.attachGarnish(lump: BasePart, idx: number, t: number, grid: any, x: number, y: number, z: number)
	if garnishOf[lump] then
		return
	end
	local rate = GARNISH_RATE[effectsLevel] or 0
	if rate <= 0 or hash01(idx, 20) >= rate then
		return
	end
	local kind = pickKind(idx, t)
	if not kind then
		return
	end
	-- Top-exposed lumps only; side walls stay clean.
	if grid:get(x, y + 1, z) ~= 0 then
		return
	end
	local dir = Vector3.new(0, 1, 0)
	-- Sit 15 to 40 degrees off the very top, in any direction: on the peak it looks like an eye,
	-- further down the side neighbours bury it.
	local off = math.rad(15 + hash01(idx, 22) * 25)
	local tilt = CFrame.Angles(0, hash01(idx, 23) * TAU, 0) * CFrame.Angles(off, 0, 0)
	local d = (tilt:VectorToWorldSpace(dir)).Unit
	local surfacePos: Vector3
	local mesh = meshOf[lump]
	if mesh then
		local at, normal = clumpSurface(mesh, idx, d)
		d = normal
		surfacePos = at - normal * kind.sink
	else
		surfacePos = d * (surfaceDistance(idx, d) - kind.sink)
	end
	local spin = CFrame.fromAxisAngle(d, hash01(idx, 24) * TAU)
	local up = Vector3.new(0, 1, 0)
	local align = if math.abs(d:Dot(up)) > 0.999 then CFrame.identity else CFrame.fromRotationBetweenVectors(up, d)

	local g = table.remove(garnishPool) or newGarnishPart()
	g.Shape = kind.shape
	g.Size = kind.size
	g.Color = kind.color
	g.Material = kind.material
	garnishOf[lump] = g
	garnishOffset[lump] = CFrame.new(surfacePos) * spin * align
end

-- Where the lump's garnish goes when the lump moves to cf (nil if it has none).
function PongalLook.garnishTransform(lump: BasePart, cf: CFrame): (Part?, CFrame?)
	local g = garnishOf[lump]
	if not g then
		return nil, nil
	end
	return g, CFrame.new(cf.Position) * (garnishOffset[lump] :: CFrame)
end

-- The lump went back to the pool: its garnish goes back too. Returns the garnish so the caller
-- can move it offscreen in the same BulkMoveTo batch.
function PongalLook.detachGarnish(lump: BasePart): Part?
	local g = garnishOf[lump]
	if not g then
		return nil
	end
	garnishOf[lump] = nil
	garnishOffset[lump] = nil
	table.insert(garnishPool, g)
	return g
end

PongalLook.OFFSCREEN_CF = OFFSCREEN_CF

function PongalLook.setEffectsLevel(level: string)
	effectsLevel = level
end

function PongalLook.destroy()
	garnishFolder:ClearAllChildren()
	table.clear(garnishPool)
	table.clear(garnishOf)
	table.clear(garnishOffset)
	table.clear(meshOf)
	for _, m in lumpMeshes do
		m.template:Destroy()
		m.editable:Destroy()
	end
	table.clear(lumpMeshes)
	clumpWiden = 1
end

return PongalLook
