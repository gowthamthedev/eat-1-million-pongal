--!strict
-- The outside of the pongal house and the village around it (Claude, Dec 8 exterior pass).
-- Players live inside, but the camera can zoom out, and thumbnails see the house from outside:
-- before this pass it was a white box on a bare green plane.
--   * Roof: a gabled Mangalore-tile roof with teak boarding underneath, brass kalasam finials
--     on the ridge; inside, teak trusses that the top floor's lanterns hang from.
--   * Walls: ochre lime-wash with a red-oxide base, white cornices per storey, shuttered
--     windows; a tiled lift tower on the -Z end.
--   * Front (-X): a thinnai (raised verandah) with pillars and a tiled awning, a carved door,
--     a thoranam, banana plants, two pongal pots on a kolam.
--   * Village: a mud street with pastel houses, coconut palms, a sugarcane field behind the
--     house, paddy fields, a well, and a ring of palms that hides the edge of the ground.
-- Everything here is decoration: non-colliding where nobody can reach it anyway.

local RoomDecor = require(script.Parent:WaitForChild("RoomDecor"))

local HouseExterior = {}

export type Ctx = {
	kit: RoomDecor.Kit,
	bx0: number, -- outer faces of the house walls
	bx1: number,
	bz0: number,
	bz1: number,
	gy: number, -- ground level
	wallTop: number,
	storeyTops: { number }, -- walkway top per storey, bottom first
	liftX0: number,
	liftX1: number,
	liftDepth: number,
	trussX: { number }, -- x of each roof truss
	groundCenter: Vector3,
	groundRadius: number, -- how far out the village reaches (the treeline ring sits just inside it)
}

local TILE = Color3.fromRGB(184, 78, 44)
local TILE_DARK = Color3.fromRGB(150, 60, 36)
local TEAK = Color3.fromRGB(96, 54, 28)
local BRASS = Color3.fromRGB(214, 162, 60)
local OCHRE = Color3.fromRGB(242, 200, 112)
local RED_OXIDE = Color3.fromRGB(150, 56, 40)
local LIME = Color3.fromRGB(250, 246, 236)
local SHUTTER = Color3.fromRGB(40, 128, 104)

local DECOR = { CanCollide = false, CanQuery = false, CanTouch = false }

local function with(base: { [string]: any }, extra: { [string]: any }?): { [string]: any }
	local t = table.clone(base)
	if extra then
		for k, v in extra do
			t[k] = v
		end
	end
	return t
end

-- A cylinder from point a to point b.
local function rod(kit: RoomDecor.Kit, parent: Instance, name: string, a: Vector3, b: Vector3, d: number, color: Color3, material: Enum.Material, extra: { [string]: any }?)
	local mid = (a + b) / 2
	return kit.part(parent, with(DECOR, with({ Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new((b - a).Magnitude, d, d),
		CFrame = CFrame.lookAt(mid, b) * CFrame.Angles(0, math.rad(90), 0), Color = color, Material = material }, extra)))
end

-- A sloped roof panel in frame cf: spans local x0..x1, and local z za..zb where the height is yOf(z).
local function roofPanel(kit: RoomDecor.Kit, parent: Instance, cf: CFrame, x0: number, x1: number, za: number, zb: number,
	yOf: (number) -> number, underside: boolean)
	local ya, yb = yOf(za), yOf(zb)
	local mid = Vector3.new((x0 + x1) / 2, (ya + yb) / 2, (za + zb) / 2)
	local len = math.sqrt((zb - za) ^ 2 + (yb - ya) ^ 2)
	local frame = cf * CFrame.new(mid) * CFrame.Angles(-math.atan2(yb - ya, zb - za), 0, 0)
	kit.part(parent, { Name = "RoofTiles", Size = Vector3.new(x1 - x0, 1, len), CFrame = frame, Color = TILE, Material = Enum.Material.RoofShingles })
	if underside then
		-- Teak boarding seen from inside.
		kit.part(parent, with(DECOR, { Name = "RoofBoards", Size = Vector3.new(x1 - x0, 0.3, len), CFrame = frame * CFrame.new(0, -0.66, 0),
			Color = Color3.fromRGB(122, 74, 40), Material = Enum.Material.WoodPlanks, CastShadow = false }))
	end
end

-- A triangular gable wall in frame cf, at local x (thickness t), from z0..z1, base y0, peak height h.
local function gable(kit: RoomDecor.Kit, parent: Instance, cf: CFrame, x: number, t: number, z0: number, z1: number, y0: number, h: number, color: Color3)
	local half = (z1 - z0) / 2
	-- A WedgePart's high edge is at its +Z (back) side, so the first half is unrotated and the
	-- second is turned around.
	kit.part(parent, { ClassName = "WedgePart", Name = "Gable", Size = Vector3.new(t, h, half),
		CFrame = cf * CFrame.new(x, y0 + h / 2, z0 + half / 2), Color = color, Material = Enum.Material.Plaster })
	kit.part(parent, { ClassName = "WedgePart", Name = "Gable", Size = Vector3.new(t, h, half),
		CFrame = cf * CFrame.new(x, y0 + h / 2, z1 - half / 2) * CFrame.Angles(0, math.pi, 0), Color = color, Material = Enum.Material.Plaster })
end

local function kalasam(kit: RoomDecor.Kit, parent: Instance, x: number, y: number, z: number)
	local m = Instance.new("Model")
	m.Name = "Kalasam"
	kit.vertCyl(m, "Base", x, y, z, 0.8, 2.2, BRASS, Enum.Material.Metal, DECOR)
	kit.part(m, with(DECOR, { Name = "Pot", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 1.8, 2), CFrame = CFrame.new(x, y + 1.6, z), Color = BRASS, Material = Enum.Material.Metal }))
	kit.part(m, with(DECOR, { Name = "Bud", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2), CFrame = CFrame.new(x, y + 2.8, z), Color = BRASS, Material = Enum.Material.Metal }))
	kit.vertCyl(m, "Tip", x, y + 3.2, z, 1.4, 0.35, BRASS, Enum.Material.Metal, DECOR)
	m.Parent = parent
end

-- A shuttered window on a wall face. n is the outward normal (unit X or Z); (x, y, z) the
-- centre of its bottom edge on the wall face.
local function window(kit: RoomDecor.Kit, parent: Instance, x: number, y: number, z: number, n: Vector3, w: number, h: number)
	local m = Instance.new("Model")
	m.Name = "Window"
	local right = Vector3.new(0, 1, 0):Cross(n)
	local base = CFrame.fromMatrix(Vector3.new(x, y, z), right, Vector3.new(0, 1, 0), -n)
	-- (local -Z points out of the wall)
	kit.part(m, with(DECOR, { Name = "Frame", Size = Vector3.new(w + 1.2, h + 1.2, 0.4), CFrame = base * CFrame.new(0, h / 2, -0.2), Color = LIME, Material = Enum.Material.Plaster }))
	kit.part(m, with(DECOR, { Name = "Opening", Size = Vector3.new(w, h, 0.1), CFrame = base * CFrame.new(0, h / 2, -0.42), Color = Color3.fromRGB(70, 44, 30), Material = Enum.Material.Wood }))
	for i = 1, 3 do
		kit.part(m, with(DECOR, { Name = "Bar", Size = Vector3.new(0.25, h, 0.25), CFrame = base * CFrame.new(-w / 2 + w * i / 4, h / 2, -0.5), Color = TEAK, Material = Enum.Material.Wood }))
	end
	for side = -1, 1, 2 do
		-- Open shutters folded back against the wall.
		kit.part(m, with(DECOR, { Name = "Shutter", Size = Vector3.new(w / 2, h, 0.3), CFrame = base * CFrame.new(side * (w * 0.75 + 0.6), h / 2, -0.55), Color = SHUTTER, Material = Enum.Material.Wood }))
	end
	kit.part(m, with(DECOR, { Name = "Sill", Size = Vector3.new(w + 2, 0.5, 1.2), CFrame = base * CFrame.new(0, -0.6, -0.6), Color = LIME, Material = Enum.Material.Plaster }))
	m.Parent = parent
end

local function coconutPalm(kit: RoomDecor.Kit, parent: Instance, x: number, y: number, z: number, h: number, lean: number, yaw: number, simple: boolean)
	local m = Instance.new("Model")
	m.Name = "CoconutPalm"
	local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
	local segs = if simple then 3 else 6
	local function at(t: number): Vector3
		return Vector3.new(x, y + h * t, z) + dir * lean * t * t
	end
	for i = 0, segs - 1 do
		rod(kit, m, "Trunk", at(i / segs), at((i + 1) / segs) + Vector3.new(0, 0.3, 0), 1.5 - i / segs * 0.5,
			if i % 2 == 0 then Color3.fromRGB(128, 104, 78) else Color3.fromRGB(112, 90, 68), Enum.Material.Wood, { CastShadow = not simple })
	end
	local top = at(1)
	local rng = Random.new(math.floor(x * 31 + z * 17))
	local fronds = if simple then 6 else 9
	for i = 0, fronds - 1 do
		local a = i / fronds * math.pi * 2 + rng:NextNumber() * 0.3
		local droop = math.rad(18 + rng:NextNumber() * 22)
		local cf = CFrame.new(top) * CFrame.Angles(0, a, 0) * CFrame.Angles(0, 0, -droop) * CFrame.new(5, 0, 0)
		local frond = kit.part(m, with(DECOR, { Name = "Frond", Size = Vector3.new(11, 0.2, 2.4), CFrame = cf,
			Color = Color3.fromRGB(64, 142, 48):Lerp(Color3.fromRGB(120, 176, 62), rng:NextNumber()), Material = Enum.Material.SmoothPlastic, CastShadow = not simple }))
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = frond
	end
	if not simple then
		for i = 0, 2 do
			local a = i / 3 * math.pi * 2
			kit.part(m, with(DECOR, { Name = "Coconut", Shape = Enum.PartType.Ball, Size = Vector3.new(1.3, 1.3, 1.3),
				CFrame = CFrame.new(top + Vector3.new(math.cos(a) * 0.9, -0.9, math.sin(a) * 0.9)), Color = Color3.fromRGB(96, 120, 40), Material = Enum.Material.SmoothPlastic }))
		end
	end
	m.Parent = parent
end

-- A small village house in pastel lime-wash with a tiled gable roof; its door faces local -Z.
local function villageHouse(kit: RoomDecor.Kit, parent: Instance, cf: CFrame, w: number, d: number, h: number, color: Color3)
	local m = Instance.new("Model")
	m.Name = "VillageHouse"
	kit.part(m, with(DECOR, { Name = "Walls", Size = Vector3.new(w, h, d), CFrame = cf * CFrame.new(0, h / 2, 0), Color = color, Material = Enum.Material.Plaster }))
	kit.part(m, with(DECOR, { Name = "Base", Size = Vector3.new(w + 0.6, 1.6, d + 0.6), CFrame = cf * CFrame.new(0, 0.8, 0), Color = RED_OXIDE, Material = Enum.Material.Plaster }))
	kit.part(m, with(DECOR, { Name = "Door", Size = Vector3.new(3.2, 6.5, 0.3), CFrame = cf * CFrame.new(0, 3.25, -d / 2 - 0.1), Color = TEAK, Material = Enum.Material.Wood }))
	for side = -1, 1, 2 do
		kit.part(m, with(DECOR, { Name = "Window", Size = Vector3.new(2.4, 2.4, 0.3), CFrame = cf * CFrame.new(side * w * 0.3, h * 0.55, -d / 2 - 0.1), Color = SHUTTER, Material = Enum.Material.Wood }))
	end
	local rise = d * 0.32
	local over = 1.5
	local function yOf(z: number): number
		return h + rise - math.abs(z) * rise / (d / 2)
	end
	roofPanel(kit, m, cf, -w / 2 - over, w / 2 + over, -d / 2 - over, 0, yOf, false)
	roofPanel(kit, m, cf, -w / 2 - over, w / 2 + over, 0, d / 2 + over, yOf, false)
	for side = -1, 1, 2 do
		gable(kit, m, cf, side * (w / 2 - 0.3), 0.6, -d / 2, d / 2, h, rise, color)
	end
	-- A little kolam at the door.
	kit.part(m, with(DECOR, { Name = "DoorKolam", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 4, 4),
		CFrame = cf * CFrame.new(0, 0.03, -d / 2 - 3.5) * CFrame.Angles(0, 0, math.rad(90)), Color = LIME, Material = Enum.Material.SmoothPlastic, CastShadow = false }))
	for _, s in m:GetDescendants() do
		if s:IsA("BasePart") then
			s.CanCollide = false
			s.CanQuery = false
		end
	end
	m.Parent = parent
end

local function sugarcaneField(kit: RoomDecor.Kit, parent: Instance, x0: number, x1: number, z0: number, z1: number, y: number)
	local m = Instance.new("Model")
	m.Name = "SugarcaneField"
	kit.box(m, "FieldSoil", x0 - 2, y, z0 - 2, x1 + 2, y + 0.3, z1 + 2, Color3.fromRGB(122, 84, 56), Enum.Material.Ground)
	local rng = Random.new(77)
	for x = x0, x1, 4 do
		for z = z0, z1, 5 do
			local px, pz = x + rng:NextNumber(-0.8, 0.8), z + rng:NextNumber(-1, 1)
			local h = 10 + rng:NextNumber() * 4
			kit.vertCyl(m, "Cane", px, y, pz, h, 0.6, Color3.fromRGB(112, 50, 78):Lerp(Color3.fromRGB(150, 160, 70), rng:NextNumber() * 0.3),
				Enum.Material.SmoothPlastic, with(DECOR, { CastShadow = false }))
			for l = 0, 1 do
				local leaf = kit.part(m, with(DECOR, { Name = "CaneLeaf", Size = Vector3.new(6, 0.1, 0.9), CastShadow = false,
					CFrame = CFrame.new(px, y + h, pz) * CFrame.Angles(0, l * 1.7 + rng:NextNumber(), 0) * CFrame.Angles(0, 0, math.rad(-25)),
					Color = Color3.fromRGB(86, 156, 56), Material = Enum.Material.SmoothPlastic }))
				local mesh = Instance.new("SpecialMesh")
				mesh.MeshType = Enum.MeshType.Sphere
				mesh.Parent = leaf
			end
		end
	end
	m.Parent = parent
end

local function well(kit: RoomDecor.Kit, parent: Instance, x: number, y: number, z: number)
	local m = Instance.new("Model")
	m.Name = "Well"
	kit.vertCyl(m, "Ring", x, y, z, 3, 7, Color3.fromRGB(150, 140, 130), Enum.Material.Cobblestone)
	-- Filled to the brim (Dec 29) so the water, and its caustics, show above the solid ring.
	kit.vertCyl(m, "Water", x, y, z, 3.04, 5.6, Color3.fromRGB(40, 80, 96), Enum.Material.Glass, DECOR)
	for side = -1, 1, 2 do
		kit.box(m, "Post", x + side * 3.2 - 0.3, y + 3, z - 0.3, x + side * 3.2 + 0.3, y + 9, z + 0.3, TEAK, Enum.Material.Wood)
	end
	kit.box(m, "Beam", x - 3.6, y + 8.4, z - 0.25, x + 3.6, y + 8.9, z + 0.25, TEAK, Enum.Material.Wood)
	kit.vertCyl(m, "Pulley", x, y + 7.2, z, 1.2, 0.9, BRASS, Enum.Material.Metal, DECOR)
	m.Parent = parent
end

function HouseExterior.build(map: Instance, ctx: Ctx)
	local kit = ctx.kit
	local root = Instance.new("Model")
	root.Name = "Exterior"
	local x0, x1, z0, z1 = ctx.bx0, ctx.bx1, ctx.bz0, ctx.bz1
	local gy, top = ctx.gy, ctx.wallTop

	-- Roof: ridge along X over the middle of the house, overhanging eaves all round.
	local roof = Instance.new("Model")
	roof.Name = "Roof"
	local over = 5
	local zr = (z0 + z1) / 2
	local rise = 22
	local slope = rise / (zr - z0)
	local ridgeY = top + rise
	local function yOf(z: number): number
		return ridgeY - math.abs(z - zr) * slope
	end
	local W = CFrame.new()
	local ex0, ex1 = x0 - over, x1 + over
	-- (Dec 8: no courtyard opening after all. From inside and when zoomed out it read as a hole.)
	roofPanel(kit, roof, W, ex0, ex1, z0 - over, zr, yOf, true)
	roofPanel(kit, roof, W, ex0, ex1, zr, z1 + over, yOf, true)
	-- Ridge cap and finials.
	rod(kit, roof, "RidgeCap", Vector3.new(ex0, ridgeY + 0.5, zr), Vector3.new(ex1, ridgeY + 0.5, zr), 1.8, TILE_DARK, Enum.Material.Slate, { CanCollide = true })
	for _, kx in { ex0 + 2, (ex0 + ex1) / 2, ex1 - 2 } do
		kalasam(kit, roof, kx, ridgeY + 1.2, zr)
	end
	-- Gable ends and their bargeboards.
	-- Gables in lime-white: the inside face is the top floor's end wall (ochre read as muddy
	-- in the shade under the roof), and outside they set off the tiles.
	gable(kit, roof, W, x0 + 1, 2, z0, z1, top, rise, LIME)
	gable(kit, roof, W, x1 - 1, 2, z0, z1, top, rise, LIME)
	for _, gx in { ex0 + 0.4, ex1 - 0.4 } do
		rod(kit, roof, "Bargeboard", Vector3.new(gx, yOf(z0 - over) - 0.2, z0 - over), Vector3.new(gx, ridgeY + 0.2, zr), 0.9, TEAK, Enum.Material.Wood)
		rod(kit, roof, "Bargeboard", Vector3.new(gx, ridgeY + 0.2, zr), Vector3.new(gx, yOf(z1 + over) - 0.2, z1 + over), 0.9, TEAK, Enum.Material.Wood)
		kit.part(roof, with(DECOR, { Name = "GableVent", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 6, 6),
			CFrame = CFrame.new(if gx < 0 then x0 - 0.2 else x1 + 0.2, top + rise * 0.45, zr), Color = TEAK, Material = Enum.Material.Wood }))
	end
	-- Teak eave fascia along both long sides.
	kit.box(roof, "Fascia", ex0, yOf(z0 - over) - 1.4, z0 - over - 0.4, ex1, yOf(z0 - over) - 0.2, z0 - over + 0.2, TEAK, Enum.Material.Wood)
	kit.box(roof, "Fascia", ex0, yOf(z1 + over) - 1.4, z1 + over - 0.2, ex1, yOf(z1 + over) - 0.2, z1 + over + 0.4, TEAK, Enum.Material.Wood)
	-- Trusses inside, seen from the top floor: each rests on the -Z and +Z walls, with a tie beam,
	-- a king post up to a ridge beam, and two rafters along the underside of the boards. Their x
	-- positions match the top floor's hanging lanterns (RoomDecor), which hang from the tie beams.
	local ridgeBeamY = ridgeY - 1.3
	kit.box(roof, "RidgeBeam", x0, ridgeBeamY - 0.6, zr - 0.7, x1, ridgeBeamY + 0.6, zr + 0.7, TEAK, Enum.Material.Wood).CastShadow = false
	for _, dx in ctx.trussX do
		local x = dx
		kit.box(roof, "TieBeam", x - 0.8, top - 1.6, z0, x + 0.8, top, z1, TEAK, Enum.Material.Wood).CastShadow = false
		kit.box(roof, "KingPost", x - 0.6, top, zr - 0.6, x + 0.6, ridgeBeamY, zr + 0.6, TEAK, Enum.Material.Wood).CastShadow = false
		for _, zEnd in { z0 + 1, z1 - 1 } do
			-- Rafter from the wall plate up to the ridge beam, just under the boards.
			rod(kit, roof, "Rafter", Vector3.new(x, top - 0.2, zEnd), Vector3.new(x, ridgeBeamY, zr), 1.3, TEAK, Enum.Material.Wood, { CastShadow = false })
			-- Strut from the king post's foot to the rafter's midpoint.
			local mid = Vector3.new(x, (top + ridgeBeamY) / 2 - 0.4, (zEnd + zr) / 2)
			rod(kit, roof, "Strut", Vector3.new(x, top, zr), mid, 0.9, TEAK, Enum.Material.Wood, { CastShadow = false })
		end
	end
	-- Wall plates: the timber the trusses sit on, along the top of the -Z and +Z walls.
	kit.box(roof, "WallPlate", x0, top - 1.6, z0 + 2, x1, top, z0 + 3.4, TEAK, Enum.Material.Wood).CastShadow = false
	kit.box(roof, "WallPlate", x0, top - 1.6, z1 - 3.4, x1, top, z1 - 2, TEAK, Enum.Material.Wood).CastShadow = false
	roof.Parent = root

	-- Walls: lime-wash paint layers on the four outer faces.
	local walls = Instance.new("Model")
	walls.Name = "WallPaint"
	local t = 0.25
	local faces = {
		{ n = Vector3.new(-1, 0, 0), a = z0, b = z1, fixed = x0 },
		{ n = Vector3.new(1, 0, 0), a = z0, b = z1, fixed = x1 },
		{ n = Vector3.new(0, 0, -1), a = x0, b = x1, fixed = z0 },
		{ n = Vector3.new(0, 0, 1), a = x0, b = x1, fixed = z1 },
	}
	local function faceBox(f: { n: Vector3, a: number, b: number, fixed: number }, name: string, ya: number, yb: number, depth: number, color: Color3, material: Enum.Material)
		local o = f.fixed + (if f.n.X + f.n.Z > 0 then 0 else -depth)
		if f.n.X ~= 0 then
			kit.box(walls, name, o, ya, f.a - 0.3, o + depth, yb, f.b + 0.3, color, material)
		else
			kit.box(walls, name, f.a - 0.3, ya, o, f.b + 0.3, yb, o + depth, color, material)
		end
	end
	for _, f in faces do
		faceBox(f, "Paint", gy, top, t, OCHRE, Enum.Material.Plaster)
		faceBox(f, "Base", gy, gy + 6, t + 0.4, RED_OXIDE, Enum.Material.Plaster)
		faceBox(f, "BaseLine", gy + 6, gy + 6.6, t + 0.6, LIME, Enum.Material.Plaster)
		for _, sy in ctx.storeyTops do
			if sy > gy + 6 then
				faceBox(f, "Cornice", sy - 1.6, sy - 0.4, t + 1, LIME, Enum.Material.Plaster)
				faceBox(f, "CorniceRed", sy - 0.4, sy, t + 0.7, RED_OXIDE, Enum.Material.Plaster)
			end
		end
		faceBox(f, "TopCornice", top - 2, top, t + 1.2, LIME, Enum.Material.Plaster)
	end
	-- Windows: matching the jali windows inside on the front, and rows on the other faces.
	for _, sy in ctx.storeyTops do
		for _, wz in { z0 + 23, z1 - 23 } do
			window(kit, walls, x0 - t, sy + 9, wz, Vector3.new(-1, 0, 0), 8, 11)
		end
		for wz = z0 + 14, z1 - 14, 24 do
			window(kit, walls, x1 + t, sy + 8, wz, Vector3.new(1, 0, 0), 6, 9)
		end
		for wx = x0 + 14, x1 - 10, 22 do
			window(kit, walls, wx, sy + 8, z1 + t, Vector3.new(0, 0, 1), 6, 9)
			if wx < ctx.liftX0 - 6 or wx > ctx.liftX1 + 6 then
				window(kit, walls, wx, sy + 8, z0 - t, Vector3.new(0, 0, -1), 6, 9)
			end
		end
	end
	walls.Parent = root

	-- Lift tower on the -Z end, round the lift cabins, with a lean-to tiled roof.
	do
		local tw = Instance.new("Model")
		tw.Name = "LiftTower"
		local lx0, lx1 = ctx.liftX0 - 2.5, ctx.liftX1 + 2.5
		local lz0 = z0 - ctx.liftDepth - 3
		local towerTop = top - 10
		kit.box(tw, "TowerBack", lx0, gy, lz0, lx1, towerTop, lz0 + 1.2, OCHRE, Enum.Material.Plaster)
		kit.box(tw, "TowerLeft", lx0, gy, lz0, lx0 + 1.2, towerTop, z0, OCHRE, Enum.Material.Plaster)
		kit.box(tw, "TowerRight", lx1 - 1.2, gy, lz0, lx1, towerTop, z0, OCHRE, Enum.Material.Plaster)
		kit.box(tw, "TowerBase", lx0 - 0.4, gy, lz0 - 0.4, lx1 + 0.4, gy + 6, z0, RED_OXIDE, Enum.Material.Plaster)
		for _, sy in ctx.storeyTops do
			if sy > gy + 6 then
				kit.box(tw, "TowerCornice", lx0 - 0.6, sy - 1.6, lz0 - 0.6, lx1 + 0.6, sy - 0.4, z0, LIME, Enum.Material.Plaster)
			end
		end
		local function towerY(z: number): number
			return towerTop + 1 + (z - lz0) * 0.3
		end
		roofPanel(kit, tw, W, lx0 - 2, lx1 + 2, lz0 - 3, z0, towerY, false)
		for _, gx in { lx0 + 0.6, lx1 - 0.6 } do
			kit.part(tw, { ClassName = "WedgePart", Name = "TowerGable", Size = Vector3.new(1.2, towerY(z0) - towerTop, z0 - lz0),
				CFrame = CFrame.new(gx, (towerTop + towerY(z0)) / 2, (lz0 + z0) / 2), Color = OCHRE, Material = Enum.Material.Plaster })
		end
		kalasam(kit, tw, (lx0 + lx1) / 2, towerY(lz0 + 4) + 0.4, lz0 + 4)
		tw.Parent = root
	end

	-- The front (-X): thinnai verandah, carved door, thoranam, banana plants, pots on a kolam.
	do
		local fr = Instance.new("Model")
		fr.Name = "FrontPorch"
		local zc = (z0 + z1) / 2
		local pz0, pz1 = zc - 20, zc + 20
		local px = x0 - 12
		kit.box(fr, "Thinnai", px, gy, pz0, x0, gy + 3, pz1, RED_OXIDE, Enum.Material.Plaster)
		kit.box(fr, "ThinnaiEdge", px - 0.3, gy + 2.6, pz0 - 0.3, x0, gy + 3.2, pz1 + 0.3, LIME, Enum.Material.Plaster)
		for i = 0, 2 do
			kit.box(fr, "Step", px - 1.6 * (i + 1), gy, zc - 6 + i * 0.6, px - 1.6 * i, gy + 3 - i, zc + 6 - i * 0.6, Color3.fromRGB(150, 140, 130), Enum.Material.Slate)
		end
		for z = pz0 + 2, pz1 - 2, 9 do
			kit.vertCyl(fr, "PorchPillar", px + 1.5, gy + 3, z, 13, 1.5, TEAK, Enum.Material.Wood)
			kit.vertCyl(fr, "PillarBrass", px + 1.5, gy + 4, z, 0.5, 1.8, BRASS, Enum.Material.Metal, DECOR)
		end
		local function awningY(x: number): number
			return gy + 20 - (x0 - x) * 0.4
		end
		kit.box(fr, "PorchBeam", px, gy + 15.6, pz0, px + 3, gy + 16.6, pz1, TEAK, Enum.Material.Wood)
		do
			-- Tiled awning sloping down from the wall over the pillars.
			local xa, xb = px - 3, x0
			local ya, yb = awningY(xa), awningY(xb)
			local len = math.sqrt((xb - xa) ^ 2 + (yb - ya) ^ 2)
			local frame = CFrame.new((xa + xb) / 2, (ya + yb) / 2, (pz0 + pz1) / 2) * CFrame.Angles(0, 0, math.atan2(yb - ya, xb - xa))
			kit.part(fr, { Name = "AwningTiles", Size = Vector3.new(len, 1, pz1 - pz0 + 4), CFrame = frame, Color = TILE, Material = Enum.Material.RoofShingles })
			kit.part(fr, with(DECOR, { Name = "AwningBoards", Size = Vector3.new(len, 0.3, pz1 - pz0 + 4), CFrame = frame * CFrame.new(0, -0.66, 0),
				Color = Color3.fromRGB(122, 74, 40), Material = Enum.Material.WoodPlanks }))
		end
		-- Carved double door with brass studs.
		local dz0, dz1 = zc - 5, zc + 5
		kit.box(fr, "DoorFrame", x0 - 1.2, gy + 3, dz0 - 1.4, x0, gy + 18, dz1 + 1.4, TEAK, Enum.Material.Wood)
		kit.box(fr, "Door", x0 - 1.5, gy + 3, dz0, x0 - 1.2, gy + 16.5, dz1, Color3.fromRGB(120, 66, 34), Enum.Material.Wood)
		kit.box(fr, "DoorSplit", x0 - 1.6, gy + 3, zc - 0.15, x0 - 1.5, gy + 16.5, zc + 0.15, TEAK, Enum.Material.Wood)
		for r = 0, 4 do
			for c = 0, 3 do
				kit.part(fr, with(DECOR, { Name = "Stud", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5),
					CFrame = CFrame.new(x0 - 1.6, gy + 5 + r * 2.6, dz0 + 1.3 + c * 2.47), Color = BRASS, Material = Enum.Material.Metal }))
			end
		end
		RoomDecor.thoranam(kit, fr, dz0 - 1.6, dz1 + 1.6, gy + 18.2, x0 - 1.6, true)
		RoomDecor.bananaPlant(kit, fr, px + 4, gy + 3, dz0 - 6, -math.pi / 2)
		RoomDecor.bananaPlant(kit, fr, px + 4, gy + 3, dz1 + 6, -math.pi / 2)
		-- Kolam in the yard with two pongal pots boiling on it.
		RoomDecor.flowerKolam(kit, fr, px - 20, gy, zc, 7)
		for side = -1, 1, 2 do
			kit.paanai(fr, px - 20, gy, zc + side * 11, 1.3)
			kit.sugarcane(fr, px - 18, gy, zc + side * 14, side * 8)
		end
		fr.Parent = root
	end

	-- The village round the house.
	local village = Instance.new("Model")
	village.Name = "Village"
	local streetX = x0 - 62
	kit.box(village, "Street", streetX - 7, gy, z0 - 196, streetX + 7, gy + 0.12, z1 + 196, Color3.fromRGB(184, 136, 92), Enum.Material.Ground)
	kit.box(village, "Path", streetX + 7, gy, (z0 + z1) / 2 - 5, x0 - 12, gy + 0.1, (z0 + z1) / 2 + 5, Color3.fromRGB(190, 144, 98), Enum.Material.Ground)
	local houseColors = {
		Color3.fromRGB(246, 170, 180), Color3.fromRGB(150, 204, 236), Color3.fromRGB(250, 220, 110),
		Color3.fromRGB(160, 220, 170), Color3.fromRGB(214, 176, 236), Color3.fromRGB(250, 190, 120),
	}
	local i = 0
	for z = z0 - 150, z1 + 150, 38 do
		i += 1
		local w, d, h = 20 + (i % 3) * 3, 16, 13 + (i % 2) * 2
		-- Across the street, doors facing the house (+X).
		villageHouse(kit, village, CFrame.new(streetX - 7 - 6 - d / 2, gy, z) * CFrame.Angles(0, math.rad(-90), 0), w, d, h, houseColors[(i - 1) % #houseColors + 1])
		-- On the house's side of the street, away from the house itself.
		if z < z0 - 40 or z > z1 + 40 then
			villageHouse(kit, village, CFrame.new(streetX + 7 + 6 + d / 2, gy, z + 19) * CFrame.Angles(0, math.rad(90), 0), w, d, h,
				houseColors[(i + 2) % #houseColors + 1])
		end
	end
	well(kit, village, x0 - 30, gy, z1 + 22)
	sugarcaneField(kit, village, x1 + 16, x1 + 70, z0 + 4, z1 - 4, gy)
	-- Paddy fields beyond, with mud bunds.
	for _, pf in { { x1 + 84, x1 + 150, z0 - 60, z1 / 2 - 4 }, { x1 + 84, x1 + 150, z1 / 2 + 4, z1 + 60 }, { x0, x1, z1 + 30, z1 + 110 } } do
		kit.box(village, "Paddy", pf[1], gy, pf[3], pf[2], gy + 0.4, pf[4], Color3.fromRGB(132, 196, 70), Enum.Material.LeafyGrass)
		kit.box(village, "Bund", pf[1] - 1.5, gy, pf[3] - 1.5, pf[2] + 1.5, gy + 0.6, pf[3], Color3.fromRGB(150, 110, 74), Enum.Material.Ground)
		kit.box(village, "Bund", pf[1] - 1.5, gy, pf[4], pf[2] + 1.5, gy + 0.6, pf[4] + 1.5, Color3.fromRGB(150, 110, 74), Enum.Material.Ground)
	end
	-- Coconut palms near the house and the street.
	local palms = {
		{ x0 - 26, z0 - 8 }, { x0 - 22, z1 + 6 }, { x0 - 46, z0 + 30 }, { x0 - 44, z1 - 20 }, { x0 + 20, z0 - 30 },
		{ x0 + 80, z0 - 26 }, { x1 + 8, z0 - 14 }, { x1 + 10, z1 + 16 }, { x0 + 60, z1 + 18 }, { x0 + 16, z1 + 20 },
		{ x1 + 76, z0 - 4 }, { x1 + 78, z1 + 6 }, { streetX - 46, z0 - 58 }, { streetX - 46, z1 + 56 },
	}
	for n, p in palms do
		coconutPalm(kit, village, p[1], gy, p[2], 34 + (n % 4) * 5, 4 + (n % 3) * 3, n * 1.3, false)
	end
	-- A ring of palms at the edge of the ground, so it doesn't end in a hard line.
	local cx, cz = ctx.groundCenter.X, ctx.groundCenter.Z
	for n = 0, 31 do
		local a = n / 32 * math.pi * 2
		local r = ctx.groundRadius - 40 + (n % 3) * 12
		local px = cx + math.cos(a) * r
		if math.abs(px - streetX) > 12 then
			coconutPalm(kit, village, px, gy, cz + math.sin(a) * r, 30 + (n % 5) * 5, 5, a + 1, true)
		end
	end
	village.Parent = root

	root.Parent = map
end

return HouseExterior
