--!strict
-- Room dressing for each storey's walkway (Claude, Dec 8 room pass). MapBuilder builds the
-- structure (walls, slabs, walkway, clinic, lift); this module makes it look like a Tamil house
-- during Pongal, and gives each floor its own festival day:
--   storey 2 (Floor 1) Bhogi Courtyard: open sky, a Bhogi bonfire and parai drums.
--   storey 1 (Floor 2) Thai Pongal Street: a row of pongal pots boiling over on wood fires,
--                      string lights.
--   storey 0 (Floor 3) Maattu Pongal Shed: hay bales, cattle bells, a water trough.
-- Shared: red-oxide dado and teak beam on the walls, teak pillars with brass rings and lamps,
-- big coloured flower kolams, banana plants and a mango-leaf thoranam at the lift. The lower
-- storeys are roofed, so they also get ceiling beams, hanging lanterns and lattice windows
-- that let "daylight" in; without them the pile there looked almost black.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local RoomDecor = {}

export type Kit = {
	part: (Instance, { [string]: any }) -> BasePart,
	box: (Instance, string, number, number, number, number, number, number, Color3, Enum.Material?) -> BasePart,
	vertCyl: (Instance, string, number, number, number, number, number, Color3, Enum.Material?, { [string]: any }?) -> BasePart,
	lamp: (Instance, number, number, number) -> (),
	kolam: (Instance, number, number, number, number) -> (),
	sugarcane: (Instance, number, number, number, number) -> (),
	paanai: (Instance, number, number, number, number) -> Model,
	garland: (Instance, number, number, number, number) -> (),
	palette: { [string]: Color3 },
	walkTop: number,
	ceiling: number?, -- underside of the storey above; on the top storey, the roof's tie-beam level
	roofed: boolean?, -- the top storey: the roof trusses (HouseExterior) are its ceiling beams
	x0: number, -- back wall (inner face)
	x1: number, -- pile face
	z0: number, -- -Z end wall (lift)
	z1: number, -- +Z end wall
	pileX1: number,
	clinicX: number,
}

local TEAK = Color3.fromRGB(92, 52, 26)
local RED_OXIDE = Color3.fromRGB(140, 52, 36)
local BRASS = Color3.fromRGB(201, 150, 58)
local LEAF = Color3.fromRGB(70, 140, 48)
local WARM_LIGHT = Color3.fromRGB(255, 214, 164)

local NO_COLLIDE = { CanCollide = false, CanQuery = false, CanTouch = false }

local function with(base: { [string]: any }, extra: { [string]: any }?): { [string]: any }
	local t = table.clone(base)
	if extra then
		for k, v in extra do
			t[k] = v
		end
	end
	return t
end

-- A flat ellipse lying on the floor (petals, discs): a block with a sphere mesh.
local function flatOval(kit: Kit, m: Instance, cf: CFrame, length: number, width: number, color: Color3, lift: number)
	local p = kit.part(m, with(NO_COLLIDE, { Name = "Petal", Size = Vector3.new(length, 0.06, width),
		CFrame = cf * CFrame.new(0, lift, 0), Color = color, Material = Enum.Material.SmoothPlastic, CastShadow = false }))
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

local function disc(kit: Kit, m: Instance, x: number, y: number, z: number, d: number, color: Color3)
	kit.part(m, with(NO_COLLIDE, { Name = "Disc", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, d, d),
		CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(90)), Color = color,
		Material = Enum.Material.SmoothPlastic, CastShadow = false }))
end

-- A big coloured flower kolam (rangoli): white rim, green ring, pink and yellow petals, a
-- marigold centre, and a ring of white dots.
function RoomDecor.flowerKolam(kit: Kit, parent: Instance, cx: number, y: number, cz: number, r: number)
	local m = Instance.new("Model")
	m.Name = "FlowerKolam"
	disc(kit, m, cx, y + 0.02, cz, r * 2, Color3.fromRGB(250, 246, 236))
	disc(kit, m, cx, y + 0.03, cz, r * 2 - 0.5, Color3.fromRGB(46, 132, 72))
	disc(kit, m, cx, y + 0.04, cz, r * 1.35, Color3.fromRGB(250, 246, 236))
	disc(kit, m, cx, y + 0.05, cz, r * 1.3, Color3.fromRGB(120, 40, 120))
	local base = CFrame.new(cx, y, cz)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		local cf = base * CFrame.Angles(0, -a, 0) * CFrame.new(r * 0.7, 0, 0)
		flatOval(kit, m, cf, r * 0.5, r * 0.26, Color3.fromRGB(236, 64, 122), 0.06)
		flatOval(kit, m, cf * CFrame.new(0.05, 0, 0), r * 0.3, r * 0.1, Color3.fromRGB(250, 246, 236), 0.07)
	end
	for i = 0, 7 do
		local a = (i + 0.5) / 8 * math.pi * 2
		flatOval(kit, m, base * CFrame.Angles(0, -a, 0) * CFrame.new(r * 0.36, 0, 0), r * 0.32, r * 0.17, Color3.fromRGB(250, 196, 36), 0.08)
	end
	disc(kit, m, cx, y + 0.09, cz, r * 0.38, Color3.fromRGB(255, 128, 20))
	disc(kit, m, cx, y + 0.1, cz, r * 0.14, Color3.fromRGB(250, 246, 236))
	for i = 0, 17 do
		local a = i / 18 * math.pi * 2
		disc(kit, m, cx + math.cos(a) * (r + 0.7), y + 0.03, cz + math.sin(a) * (r + 0.7), 0.4, Color3.fromRGB(250, 246, 236))
	end
	m.Parent = parent
end

local function pillar(kit: Kit, parent: Instance, x: number, y: number, z: number, height: number)
	local m = Instance.new("Model")
	m.Name = "Pillar"
	kit.box(m, "Plinth", x - 1.3, y, z - 1.3, x + 1.3, y + 1, z + 1.3, Color3.fromRGB(70, 62, 56), Enum.Material.Slate)
	kit.box(m, "Shaft", x - 0.85, y + 1, z - 0.85, x + 0.85, y + height - 1.6, z + 0.85, TEAK, Enum.Material.Wood)
	for _, h in { 2.2, 3.0, height - 3.2 } do
		kit.box(m, "BrassRing", x - 0.95, y + h, z - 0.95, x + 0.95, y + h + 0.35, z + 0.95, BRASS, Enum.Material.Metal)
	end
	kit.box(m, "Capital", x - 1.5, y + height - 1.6, z - 1.5, x + 1.5, y + height, z + 1.5, TEAK, Enum.Material.Wood)
	m.Parent = parent
end

-- turn rotates the fan of leaves (0 = into the room, +Z).
function RoomDecor.bananaPlant(kit: Kit, parent: Instance, x: number, y: number, z: number, turn: number?)
	local m = Instance.new("Model")
	m.Name = "BananaPlant"
	kit.vertCyl(m, "Trunk", x, y, z, 9, 1.1, Color3.fromRGB(110, 132, 62), Enum.Material.Wood)
	local rng = Random.new(math.floor(x * 7 + z * 13))
	-- Leaves fan out into the room only (+Z): a full circle poked through the end wall.
	for i = 0, 5 do
		local yaw = -(0.25 + i / 5 * (math.pi - 0.5)) + (rng:NextNumber() - 0.5) * 0.2 + (turn or 0)
		local tilt = math.rad(40 + rng:NextNumber() * 25)
		local cf = CFrame.new(x, y + 8.6, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, -tilt) * CFrame.new(3.4, 0, 0)
		local leaf = kit.part(m, with(NO_COLLIDE, { Name = "Leaf", Size = Vector3.new(7, 0.08, 1.9), CFrame = cf,
			Color = LEAF:Lerp(Color3.fromRGB(110, 170, 60), rng:NextNumber()), Material = Enum.Material.SmoothPlastic }))
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = leaf
	end
	m.Parent = parent
end

-- Mango leaves and marigolds hanging from a string (thoranam) from a0 to a1 at height y, along X
-- at depth b (or along Z at x = b when alongZ).
function RoomDecor.thoranam(kit: Kit, parent: Instance, a0: number, a1: number, y: number, b: number, alongZ: boolean?)
	local function at(a: number, dy: number): CFrame
		return if alongZ then CFrame.new(b, y + dy, a) * CFrame.Angles(0, math.rad(90), 0) else CFrame.new(a, y + dy, b)
	end
	local m = Instance.new("Model")
	m.Name = "Thoranam"
	kit.part(m, with(NO_COLLIDE, { Name = "String", Size = Vector3.new(a1 - a0, 0.1, 0.1), CFrame = at((a0 + a1) / 2, 0),
		Color = Color3.fromRGB(200, 170, 120), Material = Enum.Material.SmoothPlastic }))
	local n = math.floor((a1 - a0) / 0.9)
	for i = 0, n do
		local a = a0 + (a1 - a0) * i / n
		if i % 3 == 2 then
			kit.part(m, with(NO_COLLIDE, { Name = "Marigold", Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.7, 0.7),
				CFrame = at(a, -0.4), Color = Color3.fromRGB(255, 140, 20), Material = Enum.Material.SmoothPlastic }))
		else
			local leaf = kit.part(m, with(NO_COLLIDE, { Name = "MangoLeaf", Size = Vector3.new(0.55, 1.7, 0.06),
				CFrame = at(a, -0.9) * CFrame.Angles(0, 0, math.rad((i % 2) * 14 - 7)),
				Color = Color3.fromRGB(44, 110, 40), Material = Enum.Material.SmoothPlastic }))
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = leaf
		end
	end
	m.Parent = parent
end

-- A marigold festoon from a to b, tied up at both ends and at (scallops - 1) points between,
-- sagging by sag in each loop. Every tie point must sit on something (a pillar, a beam).
local function festoon(kit: Kit, parent: Instance, a: Vector3, b: Vector3, scallops: number, sag: number)
	local m = Instance.new("Model")
	m.Name = "Garland"
	local n = math.max(2, math.floor((b - a).Magnitude / 0.9))
	for i = 0, n do
		local t = i / n
		local loop = (t * scallops) % 1
		local dip = math.sin(loop * math.pi) * sag
		kit.part(m, with(NO_COLLIDE, { Name = "Flower", Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8),
			CFrame = CFrame.new(a:Lerp(b, t) - Vector3.new(0, dip, 0)),
			Color = if i % 4 == 0 then Color3.fromRGB(250, 246, 236) else Color3.fromRGB(255, 140, 20),
			Material = Enum.Material.SmoothPlastic, CastShadow = false }))
	end
	for k = 0, scallops do
		-- A small tassel of white jasmine at each tie point.
		kit.part(m, with(NO_COLLIDE, { Name = "Tie", Shape = Enum.PartType.Ball, Size = Vector3.new(1.1, 1.1, 1.1),
			CFrame = CFrame.new(a:Lerp(b, k / scallops)), Color = Color3.fromRGB(250, 246, 236), Material = Enum.Material.SmoothPlastic, CastShadow = false }))
	end
	m.Parent = parent
end

local function hangingLantern(kit: Kit, parent: Instance, x: number, ceiling: number, z: number, drop: number, range: number)
	local m = Instance.new("Model")
	m.Name = "Lantern"
	local chain = kit.box(m, "Chain", x - 0.08, ceiling - drop, z - 0.08, x + 0.08, ceiling, z + 0.08, BRASS, Enum.Material.Metal)
	chain.CanCollide = false
	-- No lantern part casts a shadow: its own light (shadowed, so it stays inside the walls)
	-- would otherwise throw a big dark disc of the cap and base onto the pile.
	chain.CastShadow = false
	local NO_SHADOW = with(NO_COLLIDE, { CastShadow = false })
	local y = ceiling - drop
	kit.vertCyl(m, "Cap", x, y - 0.4, z, 0.4, 1.6, BRASS, Enum.Material.Metal, NO_SHADOW)
	local glow = kit.vertCyl(m, "Glow", x, y - 2.0, z, 1.6, 1.2, Color3.fromRGB(255, 206, 130), Enum.Material.Neon,
		with(NO_COLLIDE, { CastShadow = false }))
	kit.vertCyl(m, "Base", x, y - 2.4, z, 0.4, 1.6, BRASS, Enum.Material.Metal, NO_SHADOW)
	local light = Instance.new("PointLight")
	light.Color = WARM_LIGHT
	light.Range = range
	light.Brightness = 0.85
	light.Shadows = true -- without shadows the light leaks through the walls onto the outside
	light.Parent = glow
	m.Parent = parent
end

-- A lattice (jali) window glowing with daylight, with a surface light into the room.
local function jaliWindow(kit: Kit, parent: Instance, x: number, y: number, zc: number, w: number, h: number)
	local m = Instance.new("Model")
	m.Name = "JaliWindow"
	local glow = kit.box(m, "Daylight", x, y, zc - w / 2, x + 0.1, y + h, zc + w / 2, Color3.fromRGB(255, 240, 210), Enum.Material.Neon)
	glow.CastShadow = false
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Right -- +X, into the room
	light.Color = Color3.fromRGB(255, 236, 205)
	light.Range = 40
	light.Angle = 75
	light.Brightness = 1.25
	light.Shadows = false
	light.Parent = glow
	for i = 0, 4 do
		local zz = zc - w / 2 + w * i / 4
		kit.box(m, "BarV", x + 0.1, y, zz - 0.15, x + 0.4, y + h, zz + 0.15, TEAK, Enum.Material.Wood)
	end
	for j = 0, 5 do
		local yy = y + h * j / 5
		kit.box(m, "BarH", x + 0.1, yy - 0.15, zc - w / 2, x + 0.4, yy + 0.15, zc + w / 2, TEAK, Enum.Material.Wood)
	end
	kit.box(m, "Sill", x, y - 0.8, zc - w / 2 - 0.8, x + 0.9, y, zc + w / 2 + 0.8, TEAK, Enum.Material.Wood)
	m.Parent = parent
end

-- Wood fire under a pot or a bonfire: logs, flames, a flickering warm light.
local function woodFire(kit: Kit, parent: Instance, x: number, y: number, z: number, size: number, lightRange: number, shadows: boolean)
	local m = Instance.new("Model")
	m.Name = "WoodFire"
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2
		kit.part(m, with(NO_COLLIDE, { Name = "Log", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size * 1.6, size * 0.32, size * 0.32),
			CFrame = CFrame.new(x, y + size * 0.35, z) * CFrame.Angles(0, a, math.rad(28)), Color = Color3.fromRGB(78, 50, 30), Material = Enum.Material.Wood }))
	end
	local core = kit.part(m, with(NO_COLLIDE, { Name = "Embers", Shape = Enum.PartType.Ball, Size = Vector3.new(size * 0.9, size * 0.5, size * 0.9),
		CFrame = CFrame.new(x, y + size * 0.25, z), Color = Color3.fromRGB(255, 110, 30), Material = Enum.Material.Neon, CastShadow = false }))
	local fire = Instance.new("Fire")
	fire.Size = size * 2.2
	fire.Heat = size * 3
	fire.Color = Color3.fromRGB(255, 150, 50)
	fire.SecondaryColor = Color3.fromRGB(255, 70, 20)
	fire.Parent = core
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 60)
	light.Range = lightRange
	light.Brightness = 1.25
	light.Shadows = shadows
	light.Parent = core
	m.Parent = parent
	return core
end

local function bhogiCourtyard(kit: Kit, parent: Instance)
	local y = kit.walkTop
	-- Bhogi bonfire in the +Z corner, ringed with stones, with old things waiting to be burned.
	local bx, bz = kit.x0 + 16, kit.z1 - 10
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		kit.part(parent, { Name = "FireStone", Size = Vector3.new(1.4, 0.9, 1.2), CFrame = CFrame.new(bx + math.cos(a) * 3.2, y + 0.45, bz + math.sin(a) * 3.2) * CFrame.Angles(0, a, 0),
			Color = Color3.fromRGB(96, 88, 82), Material = Enum.Material.Slate })
	end
	-- A teepee of logs, glowing embers, tall flames and smoke. The flame shapes are Neon parts as
	-- well as Fire effects: in daylight a Fire alone barely shows.
	local fireModel = Instance.new("Model")
	fireModel.Name = "BhogiBonfire"
	local rng = Random.new(5)
	for i = 0, 8 do
		local a = i / 9 * math.pi * 2 + rng:NextNumber() * 0.3
		local foot = Vector3.new(bx + math.cos(a) * 2.6, y + 0.3, bz + math.sin(a) * 2.6)
		local top = Vector3.new(bx + math.cos(a + 2) * 0.4, y + 5.2 + rng:NextNumber(), bz + math.sin(a + 2) * 0.4)
		local mid = (foot + top) / 2
		kit.part(fireModel, with(NO_COLLIDE, { Name = "Log", Shape = Enum.PartType.Cylinder, Size = Vector3.new((top - foot).Magnitude + 0.6, 0.55, 0.55),
			CFrame = CFrame.lookAt(mid, top) * CFrame.Angles(0, math.rad(90), 0),
			Color = Color3.fromRGB(70, 46, 30):Lerp(Color3.fromRGB(40, 30, 26), rng:NextNumber()), Material = Enum.Material.Wood }))
	end
	local core = kit.part(fireModel, with(NO_COLLIDE, { Name = "Embers", Shape = Enum.PartType.Ball, Size = Vector3.new(4, 1.6, 4),
		CFrame = CFrame.new(bx, y + 0.6, bz), Color = Color3.fromRGB(255, 96, 24), Material = Enum.Material.Neon, CastShadow = false }))
	for i, f in { { 0, 0, 3.2, 6.5 }, { 0.8, 0.5, 2.2, 4.6 }, { -0.9, -0.4, 2.0, 4.0 }, { 0.2, -1.0, 1.6, 3.4 } } do
		local tongue = kit.part(fireModel, with(NO_COLLIDE, { Name = "Flame", Shape = Enum.PartType.Ball, Size = Vector3.new(f[3], f[4], f[3]),
			CFrame = CFrame.new(bx + f[1], y + 1 + f[4] / 2, bz + f[2]), Color = if i == 1 then Color3.fromRGB(255, 150, 40) else Color3.fromRGB(255, 200, 80),
			Material = Enum.Material.Neon, Transparency = 0.6, CastShadow = false }))
		local fire = Instance.new("Fire")
		fire.Size = f[3] * 2.4
		fire.Heat = 14
		fire.Color = Color3.fromRGB(255, 150, 50)
		fire.SecondaryColor = Color3.fromRGB(255, 60, 20)
		fire.Parent = tongue
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 60)
	light.Range = 40
	light.Brightness = 0.7
	light.Shadows = true
	light.Parent = core
	fireModel.Parent = parent
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(120, 110, 100)
	smoke.Opacity = 0.04
	smoke.RiseVelocity = 4
	smoke.Size = 4
	smoke.Parent = core
	-- A woven basket and a broom (old things for the fire).
	kit.vertCyl(parent, "OldBasket", bx + 6, y, bz + 2, 1.4, 2.6, Color3.fromRGB(160, 120, 70), Enum.Material.Fabric)
	kit.part(parent, { Name = "OldBroom", Size = Vector3.new(0.3, 6, 0.3), CFrame = CFrame.new(bx + 7.5, y + 2.6, bz - 1.5) * CFrame.Angles(0, 0, math.rad(18)),
		Color = Color3.fromRGB(190, 160, 100), Material = Enum.Material.Wood })
	-- Parai drums against the back wall.
	for i = 0, 1 do
		local dz = kit.z1 - 20.5 + i * 4
		local drum = kit.part(parent, { Name = "ParaiDrum", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.9, 3.4, 3.4),
			CFrame = CFrame.new(kit.x0 + 0.9, y + 1.8, dz) * CFrame.Angles(0, 0, math.rad(-12)), Color = Color3.fromRGB(226, 196, 140), Material = Enum.Material.Fabric })
		kit.part(parent, { Name = "DrumRim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 3.5, 3.5),
			CFrame = drum.CFrame * CFrame.new(-0.05, 0, 0), Color = Color3.fromRGB(150, 40, 40), Material = Enum.Material.Wood, CanCollide = false })
	end
end

local function pongalStreet(kit: Kit, parent: Instance)
	local y = kit.walkTop
	-- A row of pongal pots boiling over on wood fires, in the middle of the +Z half.
	for i = 0, 3 do
		local px, pz = kit.x0 + 18, kit.z1 - 34 + i * 8
		woodFire(kit, parent, px, y, pz, 0.9, 14, false)
		local pot = kit.paanai(parent, px, y, pz, 1.1)
		pot.Name = "BoilingPaanai"
		local top = pot:FindFirstChild("Pongal") :: BasePart?
		if top then
			-- Foam spilling over the rim.
			local foam = Instance.new("ParticleEmitter")
			foam.Name = "BoilOver"
			foam.Texture = "rbxasset://textures/particles/smoke_main.dds"
			foam.Color = ColorSequence.new(Color3.fromRGB(255, 246, 222))
			foam.LightInfluence = 1
			foam.Rate = 5
			foam.Lifetime = NumberRange.new(0.8, 1.4)
			foam.Speed = NumberRange.new(1, 2)
			foam.SpreadAngle = Vector2.new(70, 70)
			foam.Acceleration = Vector3.new(0, -4, 0)
			foam.Size = NumberSequence.new(0.5, 0.9)
			foam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
			foam.Parent = top
			for d = 0, 2 do
				local a = d / 3 * math.pi * 2 + i
				kit.part(parent, with(NO_COLLIDE, { Name = "FoamDrip", Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.7, 0.7),
					CFrame = CFrame.new(px + math.cos(a) * 1.2, y + 4.4, pz + math.sin(a) * 1.2), Color = Color3.fromRGB(252, 244, 220), Material = Enum.Material.SmoothPlastic }))
			end
		end
		-- Turmeric plant tied to the pot's neck.
		for l = 0, 2 do
			local leaf = kit.part(parent, with(NO_COLLIDE, { Name = "TurmericLeaf", Size = Vector3.new(0.6, 3.2, 0.06),
				CFrame = CFrame.new(px + 1.1, y + 5.6, pz) * CFrame.Angles(0, l * 2.1, math.rad(20)), Color = Color3.fromRGB(80, 150, 56), Material = Enum.Material.SmoothPlastic }))
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = leaf
		end
	end
	-- String lights along the back wall, sagging between the pillars.
	local m = Instance.new("Model")
	m.Name = "StringLights"
	local zA, zB = kit.z0 + 4, kit.z1 - 4
	local n = math.floor((zB - zA) / 1.8)
	for i = 0, n do
		local t = i / n
		local sag = math.abs(math.sin(t * math.pi * 5)) * 1.6
		kit.part(m, with(NO_COLLIDE, { Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.new(0.4, 0.4, 0.4),
			CFrame = CFrame.new(kit.x0 + 2.3, y + 19 - sag, zA + (zB - zA) * t),
			Color = if i % 3 == 0 then Color3.fromRGB(255, 120, 60) else Color3.fromRGB(255, 220, 150), Material = Enum.Material.Neon, CastShadow = false }))
	end
	m.Parent = parent
end

local function cattleShed(kit: Kit, parent: Instance)
	local y = kit.walkTop
	local hay = Color3.fromRGB(214, 184, 98)
	-- Hay bales stacked in the +Z corner and by the lift.
	local stacks = {
		{ kit.x0 + 8, kit.z1 - 5, 3 }, { kit.x0 + 8, kit.z1 - 11, 2 }, { kit.x0 + 14, kit.z1 - 5, 1 },
		{ kit.x0 + 8, kit.z0 + 36, 2 },
	}
	for _, s in stacks do
		for h = 0, s[3] - 1 do
			kit.box(parent, "HayBale", s[1] - 2.6, y + h * 2.6, s[2] - 1.6, s[1] + 2.6, y + h * 2.6 + 2.5, s[2] + 1.6, hay, Enum.Material.Grass)
		end
	end
	-- Water trough along the back wall.
	kit.box(parent, "Trough", kit.x0 + 1, y, kit.z1 - 26, kit.x0 + 4.4, y + 2.2, kit.z1 - 16, TEAK, Enum.Material.Wood)
	kit.box(parent, "TroughWater", kit.x0 + 1.4, y + 1.6, kit.z1 - 25.6, kit.x0 + 4, y + 2.26, kit.z1 - 16.4, Color3.fromRGB(80, 130, 150), Enum.Material.Glass).Transparency = 0.3
	-- Cattle bells hanging from the beams.
	if kit.ceiling then
		for i = 0, 5 do
			local bz = kit.z0 + 24 + i * 10
			local bx = kit.x0 + 14 + (i % 2) * 8
			kit.box(parent, "BellRope", bx - 0.06, kit.ceiling - 6, bz - 0.06, bx + 0.06, kit.ceiling - 1.6, bz + 0.06, Color3.fromRGB(150, 40, 40))
			kit.vertCyl(parent, "CattleBell", bx, kit.ceiling - 7.4, bz, 1.4, 1.1, BRASS, Enum.Material.Metal, NO_COLLIDE)
		end
	end
end

function RoomDecor.build(storey: Model, k: number, kit: Kit)
	local m = Instance.new("Model")
	m.Name = "Decor"
	local y = kit.walkTop
	local L = Config.LIFT
	local beamY = y + 26

	-- Walls: red-oxide dado with a brass line, and a teak beam near the top.
	kit.box(m, "DadoBack", kit.x0, y, kit.z0, kit.x0 + 0.15, y + 5, kit.z1, RED_OXIDE, Enum.Material.Plaster)
	kit.box(m, "DadoTrimBack", kit.x0, y + 5, kit.z0, kit.x0 + 0.25, y + 5.35, kit.z1, BRASS, Enum.Material.Metal)
	kit.box(m, "DadoEndA1", kit.x0, y, kit.z0, L.x0 - 1.4, y + 5, kit.z0 + 0.15, RED_OXIDE, Enum.Material.Plaster)
	kit.box(m, "DadoEndA2", L.x1 + 1.4, y, kit.z0, kit.x1, y + 5, kit.z0 + 0.15, RED_OXIDE, Enum.Material.Plaster)
	kit.box(m, "DadoEndB", kit.x0, y, kit.z1 - 0.15, kit.x1, y + 5, kit.z1, RED_OXIDE, Enum.Material.Plaster)
	kit.box(m, "BeamBack", kit.x0, beamY, kit.z0, kit.x0 + 1.2, beamY + 1.6, kit.z1, TEAK, Enum.Material.Wood)
	kit.box(m, "BeamEndA", kit.x0, beamY, kit.z0, kit.x1, beamY + 1.6, kit.z0 + 1.2, TEAK, Enum.Material.Wood)
	kit.box(m, "BeamEndB", kit.x0, beamY, kit.z1 - 1.2, kit.x1, beamY + 1.6, kit.z1, TEAK, Enum.Material.Wood)

	-- Teak pillars along the back wall with a brass lamp at each foot (clear of the clinic).
	for _, pz in { 12, 30, 66, 84 } do
		pillar(kit, m, kit.x0 + 1, y, kit.z0 + pz, 26)
		kit.lamp(m, kit.x0 + 3.4, y, kit.z0 + pz + 2.6)
	end

	-- Kolams in the open middle of the walkway and before the clinic.
	RoomDecor.flowerKolam(kit, m, kit.x0 + 26, y, kit.z0 + 26, 5)
	if k ~= 1 then
		RoomDecor.flowerKolam(kit, m, kit.x0 + 24, y, kit.z0 + 70, 4.5)
	end
	RoomDecor.flowerKolam(kit, m, kit.clinicX + 13, y, kit.z0 + 48, 3)

	-- The lift entrance: banana plants on both sides and a mango-leaf thoranam over the door.
	RoomDecor.bananaPlant(kit, m, L.x0 - 4.5, y, kit.z0 + 2)
	RoomDecor.bananaPlant(kit, m, L.x1 + 4.5, y, kit.z0 + 2)
	RoomDecor.thoranam(kit, m, L.x0 - 1.6, L.x1 + 1.6, y + L.height, kit.z0 + 1.4)

	-- Sugarcane bundles in the back corners; marigold festoons swagged from pillar to pillar
	-- along the back wall (tied to the pillar capitals, not floating).
	for i = 0, 3 do
		kit.sugarcane(m, kit.x0 + 1.2, y, kit.z1 - 4 - i * 1.4, -6)
	end
	for _, span in { { 0.6, 10.5 }, { 13.5, 28.5 }, { 67.5, 82.5 }, { 85.5, 95.4 } } do
		festoon(kit, m, Vector3.new(kit.x0 + 2.2, y + 24.6, kit.z0 + span[1]), Vector3.new(kit.x0 + 2.2, y + 24.6, kit.z0 + span[2]), 1, 2.2)
	end

	-- Roofed storeys: ceiling beams, hanging lanterns over the walkway and the pile, and
	-- lattice windows letting daylight in.
	local ceiling = kit.ceiling
	if ceiling then
		if not kit.roofed then
			-- Flat ceilings: teak beams running wall to wall (back wall to the far wall over the
			-- pile), with marigold festoons tied along them over the walkway.
			for z = kit.z0 + 6, kit.z1 - 6, 12 do
				kit.box(m, "CeilingBeam", kit.x0, ceiling - 1.6, z - 0.8, kit.pileX1, ceiling, z + 0.8, TEAK, Enum.Material.Wood).CastShadow = false
			end
			for _, z in { kit.z0 + 30, kit.z0 + 66 } do
				festoon(kit, m, Vector3.new(kit.x0 + 1, ceiling - 1.9, z), Vector3.new(kit.x1 - 2, ceiling - 1.9, z), 5, 1.6)
			end
		end
		-- (Under the roof the lanterns hang from the roof trusses, which HouseExterior places at
		-- these same x positions.)
		-- Under a tall roof the lanterns hang on long chains, so they still light the floor.
		local height = ceiling - y
		local walkDrop = math.max(4, height - 26)
		local pileDrop = math.max(2, height - 32)
		for _, lz in { 16, 48, 80 } do
			hangingLantern(kit, m, kit.x0 + 24, ceiling, kit.z0 + lz, walkDrop, 34)
			hangingLantern(kit, m, kit.x1 + 20, ceiling, kit.z0 + lz, pileDrop, 40)
			hangingLantern(kit, m, kit.x1 + 58, ceiling, kit.z0 + lz, pileDrop, 40)
		end
		jaliWindow(kit, m, kit.x0, y + 9, kit.z0 + 21, 8, 11)
		jaliWindow(kit, m, kit.x0, y + 9, kit.z0 + 75, 8, 11)
	end

	if k == Config.STOREYS - 1 then
		bhogiCourtyard(kit, m)
	elseif k == 1 then
		pongalStreet(kit, m)
	else
		cattleShed(kit, m)
	end
	m.Parent = storey
end

return RoomDecor
