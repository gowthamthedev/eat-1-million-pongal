--!strict
-- Toppings on the sakkarai pongal surface (Claude, Dec 8): ghee-roasted cashews, raisins and
-- cardamom pods. PileTerrain decides where they go; this module owns their look and a pool.
--
-- Each kind is one template part: an uploaded mesh made from a photo (see MESHES below). If the
-- mesh can't load, a simple built-in shape stands in, so the game never depends on the meshes.

local AssetService = game:GetService("AssetService")

local PongalGarnish = {}

type Kind = {
	name: string,
	weight: number, -- share of toppings of this kind
	long: number, -- studs along the long side. Giant, like the pile: a cashew is ~3 of the texture's rice grains
	thick: number, -- multiplies the mesh's own thickness (cashews a bit flatter, raisins plumper)
	size: Vector3, -- studs, before the per-topping scale jitter (set from the mesh's proportions)
	sink: number, -- share of its thickness pushed into the surface, so it looks nestled, not perched
	template: BasePart?,
}

-- Dec 8 polish: smaller than before (4.5-stud cashews read as worms), cardamom rarer.
local KINDS: { Kind } = {
	{ name = "Cashew", weight = 0.55, long = 3.3, thick = 0.85, size = Vector3.new(3.3, 0.85, 2.4), sink = 0.35 },
	{ name = "Raisin", weight = 0.35, long = 2.0, thick = 1.35, size = Vector3.new(2.0, 0.85, 1.4), sink = 0.35 },
	{ name = "Cardamom", weight = 0.1, long = 1.7, thick = 1.0, size = Vector3.new(1.7, 0.6, 0.75), sink = 0.3 },
}

-- Share of open-topped surface cells (2x2 studs) that carry a topping, per effects level.
local RATE: { [string]: number } = { minimal = 0.01, steam = 0.025, full = 0.033, ultra = 0.04 }

local effectsLevel = "steam"
local folder: Folder? = nil
local pools: { [string]: { BasePart } } = {}
local kindOf: { [BasePart]: string } = {}

local function fallbackShape(kind: Kind): BasePart
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.SmoothPlastic
	if kind.name == "Cashew" then
		p.Color = Color3.fromRGB(236, 188, 112)
	elseif kind.name == "Raisin" then
		p.Color = Color3.fromRGB(88, 38, 34)
	else
		p.Color = Color3.fromRGB(150, 168, 98)
	end
	return p
end

local function newTopping(kind: Kind): BasePart
	local p = if kind.template then kind.template:Clone() else fallbackShape(kind)
	p.Name = kind.name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = effectsLevel == "full" or effectsLevel == "ultra"
	p.Size = kind.size
	kindOf[p] = kind.name
	return p
end

-- Topping meshes: made from photos by tools/make_topping_meshes.py (outline inflated into a
-- rounded body) and exported by tools/export_topping_glb.py, then uploaded as normal mesh assets.
-- Loading an uploaded mesh needs no special permission in a live game (EditableMesh would).
-- An empty id means "not uploaded yet": that kind uses the simple fallback shape.
local MESHES: { [string]: { mesh: string, texture: string, proportions: Vector3 } } = {
	Cashew = { mesh = "rbxassetid://104931734701390", texture = "rbxassetid://83365384614232", proportions = Vector3.new(1, 0.297, 0.741) },
	Raisin = { mesh = "rbxassetid://89076214264572", texture = "rbxassetid://73143830211849", proportions = Vector3.new(1, 0.307, 0.716) },
	Cardamom = { mesh = "rbxassetid://72746810448613", texture = "rbxassetid://93260422040986", proportions = Vector3.new(1, 0.354, 0.43) },
}

-- The uploaded mesh and texture for a topping, for other effects that reuse them (eating debris).
function PongalGarnish.meshSpec(name: string): { mesh: string, texture: string, proportions: Vector3 }?
	return MESHES[name]
end

local function loadMesh(kind: Kind): BasePart?
	local spec = MESHES[kind.name]
	if not spec or spec.mesh == "" then
		return nil
	end
	local ok, part = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(spec.mesh), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
	end)
	if not ok or not part then
		warn("[PongalGarnish] topping mesh failed, using a simple shape:", kind.name, part)
		return nil
	end
	local mp = part :: MeshPart
	mp.TextureID = spec.texture
	mp.Material = Enum.Material.SmoothPlastic
	mp.Color = Color3.new(1, 1, 1)
	kind.size = spec.proportions * kind.long * Vector3.new(1, kind.thick, 1)
	return mp
end

function PongalGarnish.init()
	local existing = workspace:FindFirstChild("PileToppings")
	if existing then
		existing:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "PileToppings"
	f.Parent = workspace
	folder = f
	for _, kind in KINDS do
		pools[kind.name] = {}
		if not kind.template then
			kind.template = loadMesh(kind)
		end
	end
end

function PongalGarnish.rate(): number
	return RATE[effectsLevel] or 0
end

-- Returns true if the rate changed (the caller then redoes the toppings).
function PongalGarnish.setEffectsLevel(level: string): boolean
	local changed = (RATE[level] or 0) ~= (RATE[effectsLevel] or 0)
	effectsLevel = level
	return changed
end

-- A topping for cell idx, sitting on the surface at pos with the given normal.
-- pick (0-1) chooses the kind.
function PongalGarnish.acquire(idx: number, pick: number, pos: Vector3, normal: Vector3): BasePart?
	if not folder then
		return nil
	end
	local kind = KINDS[#KINDS]
	local acc = 0
	for _, k in KINDS do
		acc += k.weight
		if pick < acc then
			kind = k
			break
		end
	end
	local pool = pools[kind.name]
	local p = table.remove(pool) or newTopping(kind)
	-- Lie flat on the surface (local Y = normal), random spin, a little scale and tilt jitter.
	local spin = (idx * 0.618034 % 1) * math.pi * 2
	local scale = 0.85 + (idx * 0.381966 % 1) * 0.35
	local tilt = ((idx * 0.7548777 % 1) - 0.5) * 0.3
	p.Size = kind.size * scale
	local up = normal.Unit
	local right = up:Cross(Vector3.new(0, 0, 1))
	if right.Magnitude < 0.1 then
		right = up:Cross(Vector3.new(1, 0, 0))
	end
	right = right.Unit
	local back = right:Cross(up)
	local base = CFrame.fromMatrix(pos, right, up, back)
	-- Sink first, then tilt about the topping's own centre, so a tilted end never lifts it clear.
	p.CFrame = base * CFrame.Angles(0, spin, 0) * CFrame.new(0, p.Size.Y * (0.5 - kind.sink), 0) * CFrame.Angles(0, 0, tilt)
	p.Parent = folder
	return p
end

function PongalGarnish.release(p: BasePart)
	local name = kindOf[p]
	if not name then
		p:Destroy()
		return
	end
	p.Parent = nil
	table.insert(pools[name], p)
end

function PongalGarnish.destroy()
	for _, pool in pools do
		for _, p in pool do
			p:Destroy()
		end
		table.clear(pool)
	end
	table.clear(kindOf)
	for _, kind in KINDS do
		if kind.template then
			kind.template:Destroy()
			kind.template = nil
		end
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return PongalGarnish
