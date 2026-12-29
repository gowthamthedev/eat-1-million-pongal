--!strict
-- Builds the static map around the pongal grid. Owner: Claude.
-- Contract hooks: workspace.Map.Storey<k>.Clinic (ProximityPrompt "DepositPrompt"),
-- workspace.Map.Vault (ProximityPrompt "VaultPrompt", disabled until the server enables it),
-- workspace.Map.SpawnLocation.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fonts = require(ReplicatedStorage.Shared.Fonts)

local RoomDecor = require(script.Parent:WaitForChild("RoomDecor"))
local HouseExterior = require(script.Parent:WaitForChild("HouseExterior"))
local SurfaceDetail = require(script.Parent:WaitForChild("SurfaceDetail"))

local MapBuilder = {}

local C = Config.CELL
local GX, GY, GZ = Config.GRID.X * C, Config.GRID.Y * C, Config.GRID.Z * C -- grid size in studs
local OX, OY, OZ = Config.ORIGIN.x, Config.ORIGIN.y, Config.ORIGIN.z
local WW = Config.WALKWAY_WIDTH

local STOREY_NAMES = { [0] = "MAATTU PONGAL SHED", [1] = "THAI PONGAL STREET", [2] = "BHOGI COURTYARD" }
-- Pongal's days in order, top floor first. English: Roblox can't draw Tamil letters (see Fonts).
local STOREY_DAY = { [2] = "Floor 1 · Pongal Day 1", [1] = "Floor 2 · Pongal Day 2", [0] = "Floor 3 · Pongal Day 3" }

local PALETTE = {
	turmeric = Color3.fromRGB(236, 180, 40),
	terracotta = Color3.fromRGB(176, 84, 52),
	kolam = Color3.fromRGB(250, 246, 236),
	leaf = Color3.fromRGB(58, 132, 52),
	brass = Color3.fromRGB(201, 150, 58),
	steel = Color3.fromRGB(196, 200, 206),
	marigold = Color3.fromRGB(255, 140, 20),
	wall = Color3.fromRGB(240, 230, 212), -- lime-washed (Dec 8 room pass)
	floor = Color3.fromRGB(196, 120, 80),
	kumkum = Color3.fromRGB(196, 30, 58),
}

-- The floor under the pile is pongal-cream, so gaps between the bottom lumps read as more
-- pongal instead of dark holes.
local SLAB_COLOR = Color3.fromRGB(224, 206, 148)

local function part(parent: Instance, props: { [string]: any }): BasePart
	local className = props.ClassName or "Part"
	local p = Instance.new(className) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "ClassName" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- Box from min/max corners (studs).
local function box(parent: Instance, name: string, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number, color: Color3, material: Enum.Material?): BasePart
	return part(parent, {
		Name = name,
		Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0),
		CFrame = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

local function slabTop(k: number): number
	return OY + (k * Config.STOREY_HEIGHT + 1) * C
end

local SIGN_BRIGHTNESS = 1.3 -- undoes Lighting.ExposureCompensation (-0.4), so signs stay crisp

-- size is in studs (UDim2.fromScale), so a sign keeps its place in the room. In pixels it grew as you
-- walked away, until half of it was inside the wall and cut off.
local function label(parent: BasePart, text: string, sub: string?, size: UDim2, height: number?)
	local gui = Instance.new("BillboardGui")
	gui.Size = size
	gui.StudsOffset = Vector3.new(0, height or 4, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	gui.Brightness = SIGN_BRIGHTNESS
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, sub and 0.62 or 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.FontFace = Fonts.Title
	t.TextColor3 = PALETTE.kolam
	local stroke = Instance.new("UIStroke")
	stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize -- a share of the text size
	stroke.Thickness = 0.1
	stroke.Color = Color3.fromRGB(110, 44, 22) -- dark enough to read on the cream walls
	stroke.Parent = t
	t.Parent = gui
	if sub then
		local s = Instance.new("TextLabel")
		s.Size = UDim2.fromScale(1, 0.38)
		s.Position = UDim2.fromScale(0, 0.62)
		s.BackgroundTransparency = 1
		s.Text = sub
		s.TextScaled = true
		s.FontFace = Fonts.Strong
		s.TextColor3 = PALETTE.turmeric
		local s2 = Instance.new("UIStroke")
		s2.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		s2.Thickness = 0.1
		s2.Color = Color3.fromRGB(60, 30, 10)
		s2.Parent = s
		s.Parent = gui
	end
	gui.Parent = parent
end

local function lamp(parent: Instance, x: number, y: number, z: number)
	-- Kuthu vilakku: brass stand with a flame and a warm light.
	local m = Instance.new("Model")
	m.Name = "KuthuVilakku"
	part(m, { Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 1.6, 1.6),
		CFrame = CFrame.new(x, y + 0.2, z) * CFrame.Angles(0, 0, math.rad(90)), Color = PALETTE.brass, Material = Enum.Material.Metal })
	part(m, { Name = "Stem", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.2, 0.35, 0.35),
		CFrame = CFrame.new(x, y + 2, z) * CFrame.Angles(0, 0, math.rad(90)), Color = PALETTE.brass, Material = Enum.Material.Metal })
	part(m, { Name = "Bowl", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 1.4, 1.4),
		CFrame = CFrame.new(x, y + 3.7, z) * CFrame.Angles(0, 0, math.rad(90)), Color = PALETTE.brass, Material = Enum.Material.Metal })
	local flame = part(m, { Name = "Flame", Shape = Enum.PartType.Ball, Size = Vector3.new(0.45, 0.7, 0.45),
		CFrame = CFrame.new(x, y + 4.2, z), Color = PALETTE.marigold, Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 22
	light.Brightness = 0.4 -- it stands right beside the wall, which it was bleaching yellow
	light.Shadows = true
	light.Parent = flame
	m.Parent = parent
end

local function kolam(parent: Instance, cx: number, y: number, cz: number, n: number)
	-- Pulli kolam: an n x n dot grid with a rotated loop square around it.
	local m = Instance.new("Model")
	m.Name = "Kolam"
	local step = 1.6
	local half = (n - 1) * step / 2
	for i = 0, n - 1 do
		for j = 0, n - 1 do
			part(m, { Name = "Dot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.35, 0.35),
				CFrame = CFrame.new(cx - half + i * step, y + 0.03, cz - half + j * step) * CFrame.Angles(0, 0, math.rad(90)),
				Color = PALETTE.kolam, Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
		end
	end
	local r = half + 1.2
	for side = 0, 3 do
		local a = math.rad(45 + side * 90)
		local len = r * math.sqrt(2)
		part(m, { Name = "Line", Size = Vector3.new(len, 0.05, 0.22),
			CFrame = CFrame.new(cx, y + 0.03, cz) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, r / math.sqrt(2)),
			Color = PALETTE.kolam, Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
	end
	-- Coloured petals in the middle.
	local petals = { PALETTE.kumkum, PALETTE.marigold, PALETTE.leaf, PALETTE.turmeric }
	for i, col in petals do
		local a = math.rad(i * 90)
		part(m, { Name = "Petal", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.12, 0.9),
			CFrame = CFrame.new(cx + math.cos(a) * 0.7, y + 0.06, cz + math.sin(a) * 0.7),
			Color = col, Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
	end
	m.Parent = parent
end

local function sugarcane(parent: Instance, x: number, y: number, z: number, lean: number)
	local m = Instance.new("Model")
	m.Name = "Karumbu"
	local h = 14
	local cf = CFrame.new(x, y, z) * CFrame.Angles(math.rad(lean), 0, 0)
	for s = 0, 6 do
		part(m, { Name = "Node", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h / 7 - 0.1, 0.7, 0.7),
			CFrame = cf * CFrame.new(0, s * h / 7 + h / 14, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = (s % 2 == 0) and Color3.fromRGB(96, 40, 70) or Color3.fromRGB(120, 56, 84), Material = Enum.Material.SmoothPlastic })
	end
	for l = 1, 3 do
		part(m, { Name = "Leaf", Size = Vector3.new(0.12, 5, 0.9), CanCollide = false,
			CFrame = cf * CFrame.new(0, h + 1.5, 0) * CFrame.Angles(math.rad(25), math.rad(l * 120), 0) * CFrame.new(0, 1.5, 0),
			Color = PALETTE.leaf, Material = Enum.Material.SmoothPlastic })
	end
	m.Parent = parent
end

local function paanai(parent: Instance, x: number, y: number, z: number, scale: number): Model
	-- Clay pongal pot with a turmeric-plant tie, on three stones.
	local m = Instance.new("Model")
	m.Name = "Paanai"
	local s = scale
	for i = 0, 2 do
		local a = math.rad(i * 120)
		part(m, { Name = "Stone", Size = Vector3.new(0.9, 1.2, 0.9) * s, CFrame = CFrame.new(x + math.cos(a) * 1.1 * s, y + 0.6 * s, z + math.sin(a) * 1.1 * s),
			Color = Color3.fromRGB(110, 100, 92), Material = Enum.Material.Slate })
	end
	part(m, { Name = "Pot", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 2.8, 3) * s, CFrame = CFrame.new(x, y + 2.4 * s, z),
		Color = PALETTE.terracotta, Material = Enum.Material.Slate })
	part(m, { Name = "Neck", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.8, 2, 2) * s,
		CFrame = CFrame.new(x, y + 3.9 * s, z) * CFrame.Angles(0, 0, math.rad(90)), Color = PALETTE.terracotta, Material = Enum.Material.Slate })
	part(m, { Name = "Pongal", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 0.9, 2) * s, CFrame = CFrame.new(x, y + 4.3 * s, z),
		Color = Color3.fromRGB(238, 196, 92), Material = Enum.Material.SmoothPlastic })
	-- kumkum stripes
	part(m, { Name = "Stripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 3.05, 3.05) * s,
		CFrame = CFrame.new(x, y + 2.6 * s, z) * CFrame.Angles(0, 0, math.rad(90)), Color = PALETTE.kolam, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	m.Parent = parent
	return m
end

local function marigoldGarland(parent: Instance, x0: number, x1: number, y: number, z: number)
	local m = Instance.new("Model")
	m.Name = "Garland"
	local n = math.max(2, math.floor(math.abs(x1 - x0) / 0.9))
	for i = 0, n do
		local t = i / n
		local sag = math.sin(t * math.pi) * 2.2
		part(m, { Name = "Flower", Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8),
			CFrame = CFrame.new(x0 + (x1 - x0) * t, y - sag, z), Color = (i % 4 == 0) and PALETTE.kolam or PALETTE.marigold,
			Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
	end
	m.Parent = parent
end

local function vertCyl(m: Instance, name: string, x: number, y: number, z: number, height: number, diameter: number, color: Color3, material: Enum.Material?, extra: { [string]: any }?): BasePart
	-- Roblox cylinders run along X; rotate so the axis points up. (x, y, z) is the base center.
	local props: { [string]: any } = {
		Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(x, y + height / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color, Material = material or Enum.Material.SmoothPlastic,
	}
	if extra then
		for k, v in extra do
			props[k] = v
		end
	end
	return part(m, props)
end

local function clinic(parent: Instance, x: number, y: number, z: number): Model
	-- Cash-in station: Doctor Mama's sugar clinic. Players eat sakkarai pongal, walk here with a
	-- sky-high blood sugar, and the doctor pays rupees for the reading (and brings it back to 90).
	-- (x, y, z) is the desk's centre on the walkway floor; the doctor stands behind it, against
	-- the back wall, facing the pile (+X).
	local m = Instance.new("Model")
	m.Name = "Clinic"
	local white = Color3.fromRGB(246, 246, 242)
	local red = Color3.fromRGB(214, 40, 44)
	local wood = Color3.fromRGB(150, 98, 58)
	local skin = Color3.fromRGB(156, 104, 70)
	local black = Color3.fromRGB(24, 22, 22)

	-- Desk: white front panel with a red cross, wooden top.
	local deskH = 3.6
	box(m, "DeskBody", x - 1.6, y, z - 5, x + 1.6, y + deskH - 0.3, z + 5, white)
	local desk = box(m, "Desk", x - 1.9, y + deskH - 0.3, z - 5.3, x + 1.9, y + deskH + 0.1, z + 5.3, wood, Enum.Material.WoodPlanks)
	part(m, { Name = "DeskCross", Size = Vector3.new(0.1, 2.2, 0.7), CFrame = CFrame.new(x + 1.62, y + 1.6, z),
		Color = red, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(m, { Name = "DeskCross", Size = Vector3.new(0.1, 0.7, 2.2), CFrame = CFrame.new(x + 1.62, y + 1.6, z),
		Color = red, Material = Enum.Material.SmoothPlastic, CanCollide = false })

	-- Giant glucometer on the desk, screen towards the players.
	local top = y + deskH + 0.1
	local gx, gz = x + 0.4, z + 2.6
	part(m, { Name = "GlucometerBody", Size = Vector3.new(0.9, 3.4, 2.2), CFrame = CFrame.new(gx, top + 1.7, gz),
		Color = Color3.fromRGB(70, 78, 92), Material = Enum.Material.SmoothPlastic })
	local screen = part(m, { Name = "Glucometer", Size = Vector3.new(0.1, 1.5, 1.8), CFrame = CFrame.new(gx + 0.48, top + 2.35, gz),
		Color = Color3.fromRGB(176, 214, 170), Material = Enum.Material.SmoothPlastic, CanCollide = false })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0
	gui.Brightness = SIGN_BRIGHTNESS
	local reading = Instance.new("TextLabel")
	reading.Size = UDim2.fromScale(1, 1)
	reading.BackgroundTransparency = 1
	reading.Text = "90\nmg/dL"
	reading.FontFace = Fonts.Mono
	Fonts.fit(reading, 32)
	reading.TextColor3 = Color3.fromRGB(20, 40, 24)
	reading.Parent = gui
	gui.Parent = screen
	part(m, { Name = "GlucometerButton", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5),
		CFrame = CFrame.new(gx + 0.42, top + 1.0, gz), Color = red, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	-- Test strips and a jar of sweets (the doctor's secret).
	vertCyl(m, "SweetJar", x + 0.2, top, z - 3, 2.2, 1.8, Color3.fromRGB(220, 236, 240), Enum.Material.Glass, { Transparency = 0.35, CanCollide = false })
	for i = 1, 6 do
		local a = i * 1.1
		part(m, { Name = "Laddu", Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6),
			CFrame = CFrame.new(x + 0.2 + math.cos(a) * 0.4, top + 0.4 + (i % 3) * 0.5, z - 3 + math.sin(a) * 0.4),
			Color = Color3.fromRGB(240, 170, 40), Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
	end

	-- Doctor Mama: a blocky figure in a white coat, glasses, moustache and stethoscope.
	local S = 1.5
	local base = CFrame.lookAt(Vector3.new(x - 4.2, y, z), Vector3.new(x + 10, y, z)) -- -Z faces the pile
	local function body(name: string, size: Vector3, offset: Vector3, color: Color3, extra: { [string]: any }?): BasePart
		local props: { [string]: any } = { Name = name, Size = size * S, CFrame = base * CFrame.new(offset * S),
			Color = color, Material = Enum.Material.SmoothPlastic, CanCollide = false }
		if extra then
			for k, v in extra do
				props[k] = v
			end
		end
		return part(m, props)
	end
	body("LeftLeg", Vector3.new(1, 2, 1), Vector3.new(-0.5, 1, 0), Color3.fromRGB(44, 48, 66))
	body("RightLeg", Vector3.new(1, 2, 1), Vector3.new(0.5, 1, 0), Color3.fromRGB(44, 48, 66))
	body("Torso", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), white, { CanCollide = true })
	body("CoatTail", Vector3.new(2.06, 1.1, 1.06), Vector3.new(0, 1.55, 0), white)
	body("Shirt", Vector3.new(0.6, 1.7, 0.05), Vector3.new(0, 3.1, -0.52), Color3.fromRGB(150, 196, 236))
	body("Tie", Vector3.new(0.22, 1.3, 0.06), Vector3.new(0, 3.0, -0.55), Color3.fromRGB(150, 30, 40))
	body("LeftArm", Vector3.new(1, 2, 1), Vector3.new(-1.5, 3, 0), white)
	body("RightArm", Vector3.new(1, 2, 1), Vector3.new(1.5, 3, 0), white)
	body("LeftHand", Vector3.new(0.8, 0.5, 0.8), Vector3.new(-1.5, 1.8, 0), skin)
	body("RightHand", Vector3.new(0.8, 0.5, 0.8), Vector3.new(1.5, 1.8, 0), skin)
	local head = body("Head", Vector3.new(2, 1, 1), Vector3.new(0, 4.5, 0), skin)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local face = Instance.new("Decal")
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head
	body("Hair", Vector3.new(2.2, 0.7, 1.25), Vector3.new(0, 5.05, 0.08), black, { Shape = Enum.PartType.Ball })
	body("Moustache", Vector3.new(0.75, 0.14, 0.08), Vector3.new(0, 4.28, -0.62), black)
	for _, side in { -1, 1 } do
		body("Glasses", Vector3.new(0.06, 0.42, 0.42), Vector3.new(side * 0.32, 4.62, -0.62), black,
			{ Shape = Enum.PartType.Cylinder, CFrame = base * CFrame.new(Vector3.new(side * 0.32, 4.62, -0.64) * S) * CFrame.Angles(0, math.rad(90), 0) })
		body("Stethoscope", Vector3.new(0.1, 1.3, 0.08), Vector3.new(side * 0.42, 3.35, -0.54), Color3.fromRGB(40, 40, 46))
	end
	body("GlassesBridge", Vector3.new(0.26, 0.06, 0.06), Vector3.new(0, 4.66, -0.64), black)
	body("StethoscopeBell", Vector3.new(0.08, 0.36, 0.36), Vector3.new(0.42, 2.62, -0.56), Color3.fromRGB(200, 204, 210),
		{ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal, CFrame = base * CFrame.new(Vector3.new(0.42, 2.62, -0.58) * S) * CFrame.Angles(0, math.rad(90), 0) })
	body("Badge", Vector3.new(0.5, 0.3, 0.05), Vector3.new(-0.6, 3.5, -0.52), Color3.fromRGB(40, 110, 200))

	-- Red cross sign on the back wall, beside the clinic's name (it used to sit right behind it).
	local crossZ = z - 10
	local wallX = x - 9.6
	part(m, { Name = "CrossPanel", Size = Vector3.new(0.3, 6, 6), CFrame = CFrame.new(wallX, y + 12, crossZ),
		Color = white, Material = Enum.Material.SmoothPlastic })
	part(m, { Name = "Cross", Size = Vector3.new(0.4, 4.4, 1.4), CFrame = CFrame.new(wallX + 0.1, y + 12, crossZ),
		Color = red, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(m, { Name = "Cross", Size = Vector3.new(0.4, 1.4, 4.4), CFrame = CFrame.new(wallX + 0.1, y + 12, crossZ),
		Color = red, Material = Enum.Material.SmoothPlastic, CanCollide = false })

	label(desk, "DR. MAMA'S CLINIC", "Sell your blood sugar! [E]", UDim2.fromScale(14, 3.6), 9)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DepositPrompt"
	prompt.ActionText = "Check Sugar"
	prompt.ObjectText = "Doctor"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.CLINIC_PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = desk
	m.PrimaryPart = desk
	m.Parent = parent
	return m
end

local function vault(parent: Instance): Model
	local v = Config.VAULT
	local x0, y0, z0 = OX + v.x0 * C, OY + v.y0 * C, OZ + v.z0 * C
	local x1, y1, z1 = OX + (v.x1 + 1) * C, OY + (v.y1 + 1) * C, OZ + (v.z1 + 1) * C
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local m = Instance.new("Model")
	m.Name = "Vault"
	local w = x1 - x0
	part(m, { Name = "Plinth", Size = Vector3.new(w, y1 - y0, z1 - z0), CFrame = CFrame.new(cx, (y0 + y1) / 2, cz),
		Color = PALETTE.terracotta, Material = Enum.Material.Brick })
	local pot = part(m, { Name = "BrassPaanai", Shape = Enum.PartType.Ball, Size = Vector3.new(w * 0.95, w * 0.7, w * 0.95),
		CFrame = CFrame.new(cx, y1 + w * 0.3, cz), Color = PALETTE.brass, Material = Enum.Material.Metal })
	part(m, { Name = "Lid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.8, w * 0.6, w * 0.6),
		CFrame = CFrame.new(cx, y1 + w * 0.63, cz) * CFrame.Angles(0, 0, math.rad(90)), Color = PALETTE.brass, Material = Enum.Material.Metal })
	part(m, { Name = "Band", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, w * 0.97, w * 0.97),
		CFrame = CFrame.new(cx, y1 + w * 0.3, cz) * CFrame.Angles(0, 0, math.rad(90)), Color = PALETTE.kumkum, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 226, 170)
	glow.Range = 30
	glow.Brightness = 0.9
	-- In front of the pot, on the side players dig in from, so it lights the gold (not from inside it).
	local glowAt = Instance.new("Attachment")
	glowAt.Position = Vector3.new(-9, 7, -9)
	glowAt.Parent = pot
	glow.Parent = glowAt
	label(pot, "THANGA PAANAI", "Eat 10 Lakh pongal to open!", UDim2.fromScale(12, 3.4), 6.4)
	-- The real pot shape: the same Anda model as the tool and the HUD counter. The ball, lid and band
	-- above stay as its (hidden) solid body, and show only if the model can't load.
	task.spawn(function()
		local ok, mesh = pcall(function()
			return game:GetService("AssetService"):CreateMeshPartAsync(Content.fromUri("rbxassetid://100231306167922"), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
		end)
		if not ok or not pot.Parent then
			return
		end
		local shown = mesh :: MeshPart
		local raw = shown.MeshSize
		shown.Name = "PaanaiMesh"
		shown.Size = raw * (w * 0.8 / math.max(raw.X, raw.Z))
		shown.CFrame = CFrame.new(cx, y1 + shown.Size.Y / 2, cz)
		shown.Anchored = true
		shown.CanCollide = false
		shown.CanQuery = false
		shown.CanTouch = false
		shown.Material = Enum.Material.Metal
		shown.Color = Color3.fromRGB(255, 205, 80)
		shown.Parent = m
		for _, name in { "BrassPaanai", "Lid", "Band" } do
			(m:FindFirstChild(name) :: BasePart).Transparency = 1
		end
	end)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VaultPrompt"
	prompt.ActionText = "Open the Paanai"
	prompt.ObjectText = "Thanga Paanai"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 2
	prompt.MaxActivationDistance = 18
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = pot
	m.PrimaryPart = pot
	m.Parent = parent
	return m
end

local function setupLighting()
	pcall(function()
		(Lighting :: any).Technology = Enum.Technology.Future
	end)
	-- Low, warm late-afternoon sun (Dec 8 polish, after Codex and agy reviews). It comes from the
	-- open -X side at about 33 degrees up; through the roof's courtyard opening it lays a beam
	-- of sun on the top floor's pile.
	-- Dec 8 exterior pass: bright and colourful, like a festival day. Now that the house has a
	-- roof, most of what players see is indoors, so the indoor ambient is a lot higher (warm, so
	-- shaded jaggery stays golden, not olive), shadows are softer, and the grade adds saturation
	-- with only a little contrast. Lanterns and lamps still give the pile its modelling.
	Lighting.GeographicLatitude = 55
	Lighting.ClockTime = 15.3
	Lighting.Brightness = 3
	-- Dec 29: at 0, with the lamps at full, the cream walls burned out to flat yellow-white and lost
	-- their plaster. Exposure, every lamp and the saturation came down together.
	Lighting.ExposureCompensation = -0.4
	Lighting.Ambient = Color3.fromRGB(132, 124, 114)
	Lighting.OutdoorAmbient = Color3.fromRGB(160, 150, 140)
	Lighting.EnvironmentDiffuseScale = 0.6
	-- Dec 29: full sky reflections on the polished red-oxide floor, brass and water (Roblox has no
	-- planar reflections; low-roughness PBR maps reflecting the sky are the nearest thing).
	Lighting.EnvironmentSpecularScale = 1
	pcall(function()
		(Lighting :: any).ShadowSoftness = 0.45
	end)
	if not Lighting:FindFirstChild("PongalGrade") then
		local grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "PongalGrade"
		grade.Saturation = 0.1
		grade.Contrast = 0.06
		grade.Brightness = 0.02
		grade.TintColor = Color3.fromRGB(255, 252, 246)
		grade.Parent = Lighting
	end
	Lighting.GlobalShadows = true
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local a = Instance.new("Atmosphere")
		-- Clear blue festival sky; distant palms fade to blue, not orange.
		a.Density = 0.2
		a.Offset = 0.2
		a.Color = Color3.fromRGB(208, 226, 250)
		a.Decay = Color3.fromRGB(140, 176, 222)
		a.Glare = 0
		a.Haze = 0.4
		a.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("Sky") then
		local s = Instance.new("Sky")
		s.SunAngularSize = 6
		s.Parent = Lighting
	end
end

-- Lifts (Dec 8): each storey's lift sits behind a carved door in the -Z end wall. A storey's
-- door opens when that storey is finished; walking into the open cabin takes you down a floor
-- (MatchService watches RideTrigger). The bottom storey's lift is where you arrive, so its door
-- stands open and has no trigger.
local TweenService = game:GetService("TweenService")
local liftDoors: { [number]: { leaves: { { part: BasePart, closed: CFrame, open: CFrame } }, lock: BasePart?, status: TextLabel? } } = {}

local function liftStatusText(k: number, isOpen: boolean, progress: number?): string
	if k == 0 then
		return "LAST FLOOR · find the vault!"
	elseif isOpen then
		return "OPEN · walk in to go down"
	end
	return string.format("Finish this floor: %d%%", progress or 0)
end

local function lift(storey: Model, k: number)
	local L = Config.LIFT
	local y = slabTop(k)
	local x0, x1, cx = L.x0, L.x1, (L.x0 + L.x1) / 2
	local zWall = OZ - 2
	local m = Instance.new("Model")
	m.Name = "Lift"
	local teak = Color3.fromRGB(96, 54, 28)
	local brassC = PALETTE.brass
	-- Cabin behind the wall: brass-lined box with a warm light.
	local zb = zWall - L.depth
	box(m, "CabinFloor", x0, y - 1, zb, x1, y, zWall, Color3.fromRGB(120, 60, 40), Enum.Material.Wood)
	box(m, "CabinCeiling", x0, y + L.height, zb, x1, y + L.height + 1, zWall, teak, Enum.Material.Wood)
	box(m, "CabinBack", x0, y, zb - 1, x1, y + L.height, zb, brassC, Enum.Material.Metal)
	box(m, "CabinLeft", x0 - 1, y, zb - 1, x0, y + L.height + 1, zWall, brassC, Enum.Material.Metal)
	box(m, "CabinRight", x1, y, zb - 1, x1 + 1, y + L.height + 1, zWall, brassC, Enum.Material.Metal)
	local bulb = part(m, { Name = "CabinLamp", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2),
		CFrame = CFrame.new(cx, y + L.height - 1, zb + L.depth / 2), Color = Color3.fromRGB(255, 214, 140),
		Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 196, 120)
	light.Range = 16
	light.Brightness = 0.8
	light.Shadows = true -- keeps the glow inside the cabin (it leaked through the lift tower)
	light.Parent = bulb
	if k > 0 then
		part(m, { Name = "RideTrigger", Size = Vector3.new(x1 - x0 - 1, 7, L.depth - 2),
			CFrame = CFrame.new(cx, y + 3.5, zb + (L.depth - 2) / 2 + 0.5), Transparency = 1,
			CanCollide = false, CanQuery = false, CanTouch = true })
	end
	-- Carved teak frame on the room side, with a thick lintel and a brass band.
	box(m, "FrameL", x0 - 1.4, y, OZ, x0, y + L.height + 1.4, OZ + 0.8, teak, Enum.Material.Wood)
	box(m, "FrameR", x1, y, OZ, x1 + 1.4, y + L.height + 1.4, OZ + 0.8, teak, Enum.Material.Wood)
	box(m, "Lintel", x0 - 1.8, y + L.height, OZ, x1 + 1.8, y + L.height + 2.2, OZ + 1.1, teak, Enum.Material.Wood)
	box(m, "LintelBand", x0 - 1.8, y + L.height + 0.8, OZ + 1.1, x1 + 1.8, y + L.height + 1.3, OZ + 1.25, brassC, Enum.Material.Metal)
	-- Two door leaves hinged at the frame, swinging into the room.
	local leafW = (x1 - x0) / 2
	local leaves = {}
	for side = -1, 1, 2 do
		local hingeX = if side < 0 then x0 else x1
		local hinge = CFrame.new(hingeX, y + (L.height - 0.2) / 2, OZ + 0.3)
		local offset = CFrame.new(-side * leafW / 2, 0, 0)
		local leaf = part(m, { Name = "DoorLeaf", Size = Vector3.new(leafW - 0.05, L.height - 0.2, 0.5),
			CFrame = hinge * offset, Color = Color3.fromRGB(122, 68, 34), Material = Enum.Material.Wood })
		-- Brass studs in a grid, welded to the leaf so they swing with it.
		for row = 0, 3 do
			for col = 0, 1 do
				local stud = part(m, { Name = "Stud", Shape = Enum.PartType.Ball, Size = Vector3.new(0.45, 0.45, 0.45),
					CFrame = leaf.CFrame * CFrame.new((col - 0.5) * leafW * 0.5, (row - 1.5) * 2.6, 0.3),
					Color = brassC, Material = Enum.Material.Metal, CanCollide = false, CastShadow = false })
				stud.Anchored = false
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = leaf, stud
				weld.Parent = stud
			end
		end
		-- Open = turned ~95 degrees into the room about the hinge.
		local openCf = hinge * CFrame.Angles(0, math.rad(side * 95), 0) * offset
		table.insert(leaves, { part = leaf, closed = hinge * offset, open = openCf })
	end
	local lock = part(m, { Name = "Padlock", Size = Vector3.new(1, 1.3, 0.5), CFrame = CFrame.new(cx, y + L.height / 2, OZ + 0.85),
		Color = brassC, Material = Enum.Material.Metal, CanCollide = false })
	-- Sign board above the lintel.
	local board = box(m, "LiftSign", x0 - 1, y + L.height + 2.4, OZ, x1 + 1, y + L.height + 6.4, OZ + 0.4, Color3.fromRGB(70, 36, 18), Enum.Material.Wood)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- the face toward +Z (into the room)
	gui.CanvasSize = Vector2.new(560, 160)
	gui.LightInfluence = 0.3
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.55)
	title.BackgroundTransparency = 1
	title.FontFace = Fonts.Title
	Fonts.fit(title, 46)
	title.TextColor3 = PALETTE.turmeric
	title.Text = if k > 0 then string.format("LIFT · DOWN TO FLOOR %d", Config.STOREYS - k + 1) else "LIFT"
	title.Parent = gui
	local status = Instance.new("TextLabel")
	status.Size = UDim2.fromScale(1, 0.4)
	status.Position = UDim2.fromScale(0, 0.57)
	status.BackgroundTransparency = 1
	status.FontFace = Fonts.Strong
	Fonts.fit(status, 40)
	status.TextColor3 = PALETTE.kolam
	status.Text = liftStatusText(k, k == 0, 0)
	status.Parent = gui
	gui.Parent = board
	m.Parent = storey
	liftDoors[k] = { leaves = leaves, lock = lock, status = status }
	if k == 0 then
		-- Arrival lift: always open.
		for _, l in leaves do
			l.part.CFrame = l.open
			l.part.CanCollide = false
		end
		lock:Destroy()
		liftDoors[k].lock = nil
	end
end

local function setLiftOpen(k: number, isOpen: boolean)
	local d = liftDoors[k]
	if not d or k == 0 then
		return
	end
	for _, l in d.leaves do
		l.part.CanCollide = not isOpen
		TweenService:Create(l.part, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = if isOpen then l.open else l.closed,
		}):Play()
	end
	if d.lock then
		d.lock.Transparency = if isOpen then 1 else 0
	end
	if d.status then
		d.status.Text = liftStatusText(k, isOpen, 0)
	end
end

function MapBuilder.build()
	-- Guard the loop: from anywhere you can cash in, no (non-consumable) tool may reach the pile.
	local maxRange = 0
	for _, tool in Config.TOOLS do
		if not tool.consumable then
			maxRange = math.max(maxRange, tool.range)
		end
	end
	local dipToPile = WW - Config.CLINIC_FROM_WALL - Config.CLINIC_PROMPT_DISTANCE
	if dipToPile <= maxRange then
		warn(string.format("[MapBuilder] The clinic is too close to the pile: %d studs from its prompt zone, tool range %d", dipToPile, maxRange))
	end
	local old = workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	setupLighting()

	local map = Instance.new("Folder")
	map.Name = "Map"

	-- Ground outside the building.
	-- 2048 studs wide (the largest part), so the fields run to the hazy horizon instead of ending
	-- in an edge over the void.
	box(map, "Ground", OX + GX / 2 - 1024, OY - 4, OZ + GZ / 2 - 1024, OX + GX / 2 + 1024, OY - 0.01, OZ + GZ / 2 + 1024, Color3.fromRGB(110, 172, 70), Enum.Material.Grass)

	-- Outer walls (the pile's out-of-bounds sides are SOLID; the -X side opens onto the walkways).
	local wallTop = OY + GY + 14
	local walls = Instance.new("Folder")
	walls.Name = "Walls"
	walls.Parent = map
	box(walls, "WallPosX", OX + GX, OY, OZ - 2, OX + GX + 2, wallTop, OZ + GZ + 2, PALETTE.wall, Enum.Material.Plaster)
	-- The -Z end wall has a lift opening on each storey (see lift()), so it is built in pieces.
	do
		local L = Config.LIFT
		box(walls, "WallNegZ_A", OX - WW - 2, OY, OZ - 2, L.x0, wallTop, OZ, PALETTE.wall, Enum.Material.Plaster)
		box(walls, "WallNegZ_B", L.x1, OY, OZ - 2, OX + GX + 2, wallTop, OZ, PALETTE.wall, Enum.Material.Plaster)
		local y = OY
		for k = 0, Config.STOREYS - 1 do
			local open0 = slabTop(k)
			box(walls, "WallNegZ_Lift" .. k, L.x0, y, OZ - 2, L.x1, open0, OZ, PALETTE.wall, Enum.Material.Plaster)
			y = open0 + L.height
		end
		box(walls, "WallNegZ_Top", L.x0, y, OZ - 2, L.x1, wallTop, OZ, PALETTE.wall, Enum.Material.Plaster)
	end
	box(walls, "WallPosZ", OX - WW - 2, OY, OZ + GZ, OX + GX + 2, wallTop, OZ + GZ + 2, PALETTE.wall, Enum.Material.Plaster)
	box(walls, "WallNegX", OX - WW - 2, OY, OZ - 2, OX - WW, wallTop, OZ + GZ + 2, PALETTE.wall, Enum.Material.Plaster)
	-- Terracotta stripe bands on the inside of the walls, every storey.
	for k = 0, Config.STOREYS - 1 do
		local y = slabTop(k) + 20
		box(walls, "BandPosX" .. k, OX + GX - 0.2, y, OZ, OX + GX, y + 1.2, OZ + GZ, PALETTE.terracotta)
		box(walls, "BandNegX" .. k, OX - WW, y, OZ, OX - WW + 0.2, y + 1.2, OZ + GZ, PALETTE.terracotta)
	end

	for k = 0, Config.STOREYS - 1 do
		local storey = Instance.new("Model")
		storey.Name = "Storey" .. k
		local y0 = OY + k * Config.STOREY_HEIGHT * C
		local y1 = y0 + C
		-- Slab under the pile (matches the SOLID slab layer). Floors are locked: no shaft.
		box(storey, "Slab", OX, y0, OZ, OX + GX, y1, OZ + GZ, SLAB_COLOR, Enum.Material.SmoothPlastic)
		-- Walkway strip on the open -X side.
		-- Polished red-oxide floor (Dec 8 room pass): dark and warm, so coloured kolams pop.
		box(storey, "Walkway", OX - WW, y0, OZ, OX, y1, OZ + GZ, Color3.fromRGB(162, 74, 52), Enum.Material.Plastic)
		-- Ramp from the walkway up to the top of the pile (+Z end).
		local rise = Config.HEAP_FRONT_HEIGHT * C -- meets the front edge of the heap
		local runLen = 34
		local ramp = part(storey, {
			ClassName = "WedgePart", Name = "Ramp",
			Size = Vector3.new(8, rise, runLen),
			CFrame = CFrame.new(OX - 4, y1 + rise / 2, OZ + GZ - runLen / 2 - 1),
			Color = PALETTE.terracotta, Material = Enum.Material.Brick,
		})
		ramp.Name = "Ramp"
		box(storey, "RampTop", OX - 8, y1 + rise - 1, OZ + GZ - 3, OX, y1 + rise, OZ + GZ, PALETTE.terracotta, Enum.Material.Brick)

		-- Banana-leaf skirt along the front edge of the heap: green under gold says "pongal on a
		-- leaf" at a glance. Flat and non-colliding, so nobody trips on it.
		do
			local leafRng = Random.new(31 + k)
			local zLeaf = OZ + 2
			while zLeaf < OZ + GZ - 2 do
				local len = 9 + leafRng:NextNumber() * 3
				-- Dec 8 polish: deeper, less glossy green, laid at looser angles.
				local leafColor = Color3.fromRGB(56, 118, 36):Lerp(Color3.fromRGB(78, 144, 50), leafRng:NextNumber())
				local cf = CFrame.new(OX - 1.6, y1 + 0.12 + leafRng:NextNumber() * 0.06, zLeaf + len / 2)
					* CFrame.Angles(0, math.rad(leafRng:NextNumber(-18, 18)), 0)
				part(storey, { Name = "BananaLeaf", Size = Vector3.new(4.2, 0.2, len), CFrame = cf, Color = leafColor,
					Material = Enum.Material.Plastic, CanCollide = false, CanQuery = false, CastShadow = false })
				part(storey, { Name = "LeafRib", Size = Vector3.new(0.25, 0.22, len), CFrame = cf * CFrame.new(-1.2, 0.02, 0),
					Color = Color3.fromRGB(140, 178, 86), Material = Enum.Material.Plastic, CanCollide = false, CanQuery = false, CastShadow = false })
				zLeaf += len * 0.82
			end
			-- Contact shade: a dark, ghee-soaked band where the pongal meets the leaf, so the heap
			-- looks heavy and sits down even on low settings without shadows. Two strips fake a soft edge.
			for _, band in { { w = 0.7, t = 0.25 }, { w = 1.6, t = 0.65 } } do
				part(storey, { Name = "ContactShade", Size = Vector3.new(band.w, 0.05, GZ - 2),
					CFrame = CFrame.new(OX - band.w / 2, y1 + 0.26, OZ + GZ / 2),
					Color = Color3.fromRGB(62, 40, 16), Material = Enum.Material.SmoothPlastic, Transparency = band.t,
					CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
			end
		end

		-- Deposit station: against the back wall, mid-way along, out of tool range of the pile.
		local walkTop = y1
		local clinicX = OX - WW + Config.CLINIC_FROM_WALL
		clinic(storey, clinicX, walkTop, OZ + GZ / 2)
		-- Storey sign above the walkway.
		local signPost = part(storey, { Name = "Sign", Size = Vector3.new(0.5, 0.5, 0.5), CFrame = CFrame.new(OX - WW / 2, walkTop + 18, OZ + 22),
			Transparency = 1, CanCollide = false })
		label(signPost, STOREY_NAMES[k], STOREY_DAY[k], UDim2.fromScale(20, 4.4))
		-- Room dressing (pillars, kolams, lamps, lights, the floor's festival set piece).
		RoomDecor.build(storey, k, {
			part = part, box = box, vertCyl = vertCyl, lamp = lamp, kolam = kolam, sugarcane = sugarcane,
			paanai = paanai, garland = marigoldGarland, palette = PALETTE,
			-- The top storey's ceiling is the roof's tie-beam level (Dec 8 exterior pass).
			walkTop = walkTop, ceiling = if k < Config.STOREYS - 1 then slabTop(k + 1) - C else wallTop,
			roofed = k == Config.STOREYS - 1,
			x0 = OX - WW, x1 = OX, z0 = OZ, z1 = OZ + GZ, pileX1 = OX + GX, clinicX = clinicX,
		})
		lift(storey, k)
		storey.Parent = map
	end

	vault(map)

	-- Roof, painted outside walls, front porch and the village (HouseExterior).
	do
		local L = Config.LIFT
		local tops = {}
		for k = 0, Config.STOREYS - 1 do
			table.insert(tops, slabTop(k))
		end
		HouseExterior.build(map, {
			kit = {
				part = part, box = box, vertCyl = vertCyl, lamp = lamp, kolam = kolam, sugarcane = sugarcane,
				paanai = paanai, garland = marigoldGarland, palette = PALETTE,
				walkTop = OY, ceiling = nil, x0 = OX - WW, x1 = OX, z0 = OZ, z1 = OZ + GZ, pileX1 = OX + GX, clinicX = 0,
			},
			bx0 = OX - WW - 2, bx1 = OX + GX + 2, bz0 = OZ - 2, bz1 = OZ + GZ + 2,
			gy = OY, wallTop = wallTop, storeyTops = tops,
			liftX0 = L.x0, liftX1 = L.x1, liftDepth = L.depth,
			-- Roof trusses: three of them over the top floor's hanging lanterns (RoomDecor hangs
			-- them at x0 + 24, x1 + 20 and x1 + 58), the others spaced between.
			trussX = { OX - WW + 24, OX - 2, OX + 20, OX + 39, OX + 58, OX + 78 },
			groundCenter = Vector3.new(OX + GX / 2, OY, OZ + GZ / 2), groundRadius = GX / 2 + 200,
		})
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnLocation"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	-- Invisible: the yellow pad looked like a dropped block on the floor (Dec 8).
	spawn.Size = Vector3.new(6, 0.2, 6)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CFrame = CFrame.new(OX - WW / 2, slabTop(Config.STOREYS - 1) + 0.1, OZ + 20)
	spawn.Color = PALETTE.turmeric
	spawn.Material = Enum.Material.SmoothPlastic
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
	spawn.Parent = map

	-- Dec 29: PBR textures, decals, window interiors, ground splats and caustics (SurfaceDetail).
	SurfaceDetail.apply(map)
	map.Parent = workspace
	return map
end

-- Called with how many floors are open (1 = only the top storey): opens the finished storeys'
-- lifts and moves the spawn to the lowest open storey.
function MapBuilder.setFloorsOpen(floors: number)
	local active = Config.STOREYS - floors
	for k = 1, Config.STOREYS - 1 do
		setLiftOpen(k, k > active)
	end
	local map = workspace:FindFirstChild("Map")
	local spawn = map and map:FindFirstChild("SpawnLocation")
	if spawn and spawn:IsA("BasePart") then
		spawn.CFrame = CFrame.new(OX - WW / 2, slabTop(active) + 0.1, OZ + 20)
	end
end

-- The lift sign on a storey shows how finished it is (0-100, where 100 opens the lift).
function MapBuilder.setFloorProgress(k: number, percent: number)
	local d = liftDoors[k]
	if d and d.status and k > 0 and d.lock and d.lock.Transparency == 0 then
		d.status.Text = liftStatusText(k, false, percent)
	end
end

-- Where the lift lets you out on storey k: in front of its door, facing into the room.
function MapBuilder.liftExit(k: number): CFrame
	local L = Config.LIFT
	local pos = Vector3.new((L.x0 + L.x1) / 2, slabTop(k) + 3, OZ + 7)
	return CFrame.lookAt(pos, pos + Vector3.zAxis)
end

function MapBuilder.onReset()
	local map = workspace:FindFirstChild("Map")
	local v = map and map:FindFirstChild("Vault")
	local pot = v and v:FindFirstChild("BrassPaanai")
	local prompt = pot and pot:FindFirstChild("VaultPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
	end
end

return MapBuilder
