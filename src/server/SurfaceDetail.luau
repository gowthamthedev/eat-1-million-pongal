--!strict
-- Surface detail pass over the finished map (Dec 29). Owner: Claude.
-- Runs after MapBuilder has built every part and before the map is parented, and adds:
--   * PBR MaterialVariants (default.project.json, textures from tools/make_surfaces.py) on walls, floors, wood,
--     roofs, ground, brass and the bonfire embers (emissive glow maps);
--   * colour variation: each village house and roof gets its own slight tint;
--   * decal projection with alpha masks: peeling-paint reveals, grime at the foot of the walls, rain
--     streaks under the window sills and hairline cracks indoors;
--   * fake interior mapping: a painted room behind each exterior window;
--   * texture splatting: bare-earth and dry-grass patches blended into the grass around the house;
--   * caustics on the well and the cattle trough (textures that client Caustics.luau animates).
-- Anything whose image is not uploaded yet (empty id in Shared.Surfaces) is skipped.

local CollectionService = game:GetService("CollectionService")
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

local SurfaceDetail = {}

local WHITE = Color3.new(1, 1, 1)
local BRASS = Color3.fromRGB(201, 150, 58)

local function has(name: string): boolean
	return MaterialService:FindFirstChild(name) ~= nil
end

local function near(a: Color3, b: Color3, tol: number): boolean
	return math.abs(a.R - b.R) * 255 <= tol and math.abs(a.G - b.G) * 255 <= tol and math.abs(a.B - b.B) * 255 <= tol
end

local function isWhiteTrim(c: Color3): boolean
	return math.min(c.R, c.G, c.B) * 255 >= 235
end

local function setVariant(p: BasePart, name: string, material: Enum.Material?, color: Color3?)
	if not has(name) then
		return
	end
	if material then
		p.Material = material
	end
	p.MaterialVariant = name
	if color then
		p.Color = color
	end
end

-- Multiplies a colour by a brightness factor and nudges its hue a little.
local function vary(c: Color3, rng: Random, amount: number): Color3
	local h, s, v = c:ToHSV()
	h = (h + rng:NextNumber(-0.012, 0.012) * amount) % 1
	v = math.clamp(v * (1 + rng:NextNumber(-0.06, 0.04) * amount), 0, 1)
	return Color3.fromHSV(h, s, v)
end

local function materials(map: Instance)
	local rng = Random.new(29)
	local houseTint: { [Instance]: number } = {}
	for _, d in map:GetDescendants() do
		if not d:IsA("BasePart") then
			continue
		end
		local p = d :: BasePart
		local parentName = if p.Parent then p.Parent.Name else ""
		local exterior = p:FindFirstAncestor("Exterior") ~= nil
		local mat = p.Material
		if mat == Enum.Material.Plastic and p.Name == "Walkway" then
			setVariant(p, "RedOxide", nil, Color3.fromRGB(255, 246, 240))
		elseif mat == Enum.Material.Plaster then
			if exterior and not isWhiteTrim(p.Color) then
				setVariant(p, "PeelingPaint")
			else
				setVariant(p, "LimePlaster")
			end
		elseif mat == Enum.Material.Wood then
			if p.Name == "Log" and (parentName == "BhogiBonfire" or parentName == "WoodFire") then
				setVariant(p, "EmberLogs", nil, vary(WHITE, rng, 1.5))
			elseif p.Name ~= "Trunk" and p.Name ~= "Opening" then
				setVariant(p, "Teak")
			end
		elseif mat == Enum.Material.WoodPlanks then
			setVariant(p, "TeakPlanks")
		elseif mat == Enum.Material.RoofShingles then
			-- The colour map carries the clay colours; each roof gets its own slight shade.
			local model = p:FindFirstAncestorWhichIsA("Model") or p
			local t = houseTint[model]
			if not t then
				t = rng:NextNumber(0.86, 1)
				houseTint[model] = t
			end
			setVariant(p, "ClayTile", nil, Color3.new(1, 0.97 * t + 0.03, 0.95 * t + 0.03):Lerp(Color3.new(t, t, t), 0.5))
		elseif mat == Enum.Material.Grass and p.Name == "Ground" then
			setVariant(p, "VillageGrass", nil, WHITE)
		elseif mat == Enum.Material.Ground then
			setVariant(p, "PackedMud")
		elseif mat == Enum.Material.Metal and near(p.Color, BRASS, 30) then
			-- Plain polished metal. The PBR brass texture read as cracked orange clay in the warm rooms.
			p.Color = vary(Color3.fromRGB(214, 184, 100), rng, 1)
		elseif mat == Enum.Material.Neon and p.Name == "Embers" then
			setVariant(p, "EmberBed", Enum.Material.Slate, WHITE)
		end
	end
	-- Colour variation between the village houses: each house's walls get their own shade.
	for _, m in map:GetDescendants() do
		if m:IsA("Model") and m.Name == "VillageHouse" then
			local r = Random.new(math.floor((m:GetPivot().Position.X * 13 + m:GetPivot().Position.Z * 7)))
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and p.Material == Enum.Material.Plaster then
					p.Color = vary(p.Color, r, 1)
				end
			end
		end
	end
end

-- An invisible carrier part with a Decal on its Front (-Z) face, so a decal can sit anywhere on a
-- surface at any size (a Decal straight on the wall would stretch over the whole face).
local function projected(parent: Instance, cf: CFrame, w: number, h: number, image: string, transparency: number?, zIndex: number?): Decal
	local p = Instance.new("Part")
	p.Name = "SurfaceDecal"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(w, h, 0.05)
	p.CFrame = cf
	local d = Instance.new("Decal")
	d.Texture = image
	d.Face = Enum.NormalId.Front
	d.Transparency = transparency or 0
	d.ZIndex = zIndex or 1
	d.Parent = p
	p.Parent = parent
	return d
end

type Face = { n: Vector3, center: Vector3, right: Vector3, w: number, h: number, bottom: number }

-- The four vertical faces of a box part (wider than minWidth).
local function sideFaces(p: BasePart, minWidth: number): { Face }
	local out = {}
	local cf, s = p.CFrame, p.Size
	for _, f in {
		{ cf.RightVector, s.X, s.Z, cf.LookVector },
		{ -cf.RightVector, s.X, s.Z, -cf.LookVector },
		{ cf.LookVector, s.Z, s.X, -cf.RightVector },
		{ -cf.LookVector, s.Z, s.X, cf.RightVector },
	} do
		local n, depth, width, right = f[1], f[2], f[3], f[4]
		if math.abs(n.Y) < 0.2 and width >= minWidth then
			table.insert(out, {
				n = n, center = cf.Position + n * (depth / 2), right = right,
				w = width, h = s.Y, bottom = cf.Position.Y - s.Y / 2,
			})
		end
	end
	return out
end

local function faceCF(face: Face, u: number, y: number, roll: number?): CFrame
	-- Front (-Z) points out of the face; the carrier sits just proud of the surface.
	local pos = face.center + face.right * u + Vector3.new(0, y - face.center.Y, 0) + face.n * 0.04
	return CFrame.lookAt(pos, pos + face.n) * CFrame.Angles(0, 0, roll or 0)
end

local function wallDecals(map: Instance, folder: Folder)
	local peel = { Surfaces.id("peel_1"), Surfaces.id("peel_2"), Surfaces.id("peel_3") }
	local grime, cracks = Surfaces.id("grime"), Surfaces.id("cracks")
	local rng = Random.new(1229)
	local exterior = map:FindFirstChild("Exterior")
	if exterior then
		for _, d in exterior:GetDescendants() do
			if not d:IsA("BasePart") or d.Material ~= Enum.Material.Plaster or isWhiteTrim(d.Color) then
				continue
			end
			local isWall = d.Name == "Paint" or d.Name == "Walls" or d.Name:match("^Tower") ~= nil or d.Name == "Base"
			if not isWall then
				continue
			end
			for _, face in sideFaces(d, 6) do
				if grime and face.h >= 3 then
					-- In ~12-stud pieces, so the band isn't stretched along long walls.
					local pieces = math.max(1, math.round(face.w / 12))
					local pw = face.w / pieces
					for i = 1, pieces do
						local u = -face.w / 2 + pw * (i - 0.5)
						projected(folder, faceCF(face, u, face.bottom + 1.6), pw + 0.02, 3.2, grime, 0.1, 2)
					end
				end
				if d.Name ~= "Base" and #peel > 0 then
					local count = math.clamp(math.floor(face.w * face.h / 700), 1, 3)
					for _ = 1, count do
						local img = peel[rng:NextInteger(1, #peel)]
						if img then
							local size = rng:NextNumber(3, 7)
							local u = rng:NextNumber(-face.w / 2 + size / 2, face.w / 2 - size / 2)
							local y = face.bottom + rng:NextNumber(math.min(2, face.h / 3), math.max(2.5, face.h * 0.8))
							projected(folder, faceCF(face, u, y, rng:NextNumber(0, math.pi * 2)), size, size * rng:NextNumber(0.75, 1.1), img, 0, 3)
						end
					end
				end
			end
		end
		-- Rain streaks under each window sill, and a painted room seen through each window.
		local rooms = { Surfaces.id("room_1"), Surfaces.id("room_2"), Surfaces.id("room_3") }
		local streak = Surfaces.id("rainstreak")
		for _, m in exterior:GetDescendants() do
			if not (m:IsA("Model") and m.Name == "Window") then
				continue
			end
			local sill = m:FindFirstChild("Sill") :: BasePart?
			local opening = m:FindFirstChild("Opening") :: BasePart?
			local frame = m:FindFirstChild("Frame") :: BasePart?
			if not (sill and opening and frame) then
				continue
			end
			-- Outward normal: the opening panel sits proud of the frame. (Don't use the parts'
			-- LookVector: on some walls it points into the wall, which hid these decals.)
			local d = opening.Position - frame.Position
			local n = Vector3.new(d.X, 0, d.Z).Unit
			local wallPoint = frame.Position - n * (frame.Size.Z / 2)
			if streak then
				local h = rng:NextNumber(4, 6.5)
				local y = sill.Position.Y - sill.Size.Y / 2 - h / 2
				local pos = Vector3.new(wallPoint.X, y, wallPoint.Z) + n * 0.05
				projected(folder, CFrame.lookAt(pos, pos + n), sill.Size.X - 0.8, h, streak, 0.15, 2)
			end
			local room = rooms[rng:NextInteger(1, 3)]
			if room then
				local pos = opening.Position + n * (opening.Size.Z / 2 + 0.03)
				local dec = projected(folder, CFrame.lookAt(pos, pos + n), opening.Size.X, opening.Size.Y, room, 0, 1)
				dec.Name = "InteriorRoom"
			end
		end
	end
	-- A few hairline cracks on the inner walls.
	local walls = map:FindFirstChild("Walls")
	if walls and cracks then
		for _, d in walls:GetDescendants() do
			if d:IsA("BasePart") and d.Material == Enum.Material.Plaster then
				for _, face in sideFaces(d, 10) do
					for _ = 1, 2 do
						local s = rng:NextNumber(4, 8)
						local u = rng:NextNumber(-face.w / 2 + s, face.w / 2 - s)
						local y = face.bottom + rng:NextNumber(3, math.max(4, face.h - 3))
						projected(folder, faceCF(face, u, y, rng:NextNumber(0, math.pi * 2)), s, s, cracks, 0.2, 2)
					end
				end
			end
		end
	end
end

-- Texture splatting: alpha-masked earth and dry-grass patches blended into the grass.
local function groundSplats(map: Instance, folder: Folder)
	local ground = map:FindFirstChild("Ground") :: BasePart?
	local imgs = { Surfaces.id("splat_1"), Surfaces.id("splat_2") }
	if not ground or not (imgs[1] or imgs[2]) then
		return
	end
	local walls = map:FindFirstChild("Walls")
	local centre = ground.Position
	local half = Vector3.new(60, 0, 60)
	if walls and walls:IsA("Folder") then
		local mn, mx = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
		for _, p in walls:GetDescendants() do
			if p:IsA("BasePart") then
				mn = mn:Min(p.Position - p.Size / 2)
				mx = mx:Max(p.Position + p.Size / 2)
			end
		end
		if mn.X < mx.X then
			centre = (mn + mx) / 2
			half = (mx - mn) / 2 + Vector3.new(8, 0, 8)
		end
	end
	local top = ground.Position.Y + ground.Size.Y / 2
	local rng = Random.new(77)
	local placed = 0
	for _ = 1, 400 do
		if placed >= 90 then
			break
		end
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(math.max(half.X, half.Z) * 0.9, 300)
		local x, z = centre.X + math.cos(a) * r, centre.Z + math.sin(a) * r
		if math.abs(x - centre.X) < half.X and math.abs(z - centre.Z) < half.Z then
			continue
		end
		local img = imgs[rng:NextInteger(1, 2)] or imgs[1] or imgs[2]
		local s = rng:NextNumber(10, 28)
		local pos = Vector3.new(x, top + 0.03 + placed * 0.0004, z)
		local cf = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * CFrame.Angles(math.pi / 2, 0, 0)
		projected(folder, cf, s, s * rng:NextNumber(0.6, 1), img :: string, 0.05, 1)
		placed += 1
	end
end

-- Caustics: two scrolling layers of the caustic net on each water surface (animated on clients).
local function caustics(map: Instance)
	local img = Surfaces.id("caustics")
	if not img then
		return
	end
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "TroughWater" or (d.Name == "Water" and d.Parent and d.Parent.Name == "Well")) then
			for i, spec in { { 3.2, 0.25 }, { 4.6, 0.45 } } do
				local t = Instance.new("Texture")
				t.Name = "Caustics" .. i
				t.Texture = img
				-- A cylinder's cap is its +X face; vertCyl turns +X to point up.
				t.Face = if d:IsA("Part") and d.Shape == Enum.PartType.Cylinder then Enum.NormalId.Right else Enum.NormalId.Top
				t.StudsPerTileU = spec[1]
				t.StudsPerTileV = spec[1]
				t.Transparency = spec[2]
				t.Color3 = Color3.fromRGB(230, 255, 255)
				t:SetAttribute("CausticSpeed", if i == 1 then 0.35 else -0.24)
				t.Parent = d
				CollectionService:AddTag(t, "Caustics")
			end
			-- Polished water: a little reflectance for the sky and lamp highlights.
			d.Reflectance = 0.15
		end
	end
end

function SurfaceDetail.apply(map: Instance)
	materials(map)
	local folder = Instance.new("Folder")
	folder.Name = "SurfaceDecals"
	wallDecals(map, folder)
	groundSplats(map, folder)
	caustics(map)
	folder.Parent = map
end

return SurfaceDetail
