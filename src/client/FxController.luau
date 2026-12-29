--!strict
-- Client visual & physics effects: pooled spill debris, BillboardGui +N popups,
-- Cooker blast & camera shake, steam/ghee sparkles, Lighting effects per tier, and Auto quality.
-- Owner: agy.

local AssetService = game:GetService("AssetService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Strings = require(Shared:WaitForChild("Strings"))
local Fonts = require(Shared:WaitForChild("Fonts"))

local Format = require(script.Parent:WaitForChild("Format"))
local PileTerrain = require(script.Parent:WaitForChild("PileTerrain"))
local PongalGarnish = require(script.Parent:WaitForChild("PongalGarnish"))
local QualityPolicy = require(script.Parent:WaitForChild("QualityPolicy"))

local FxController = {}

-- Eating debris (Dec 8 rework): bits of pongal thrown out of each bite. Mostly "clump" (a lumpy
-- blob in the pile's own Mud/SakkaraiPongal material, so it looks like the same rice and
-- jaggery), with the odd cashew or raisin piece. They land and slide (sticky, no bounce), then
-- get pulled into the player and shrink away: the genre's "collect" feel.
type DebrisKind = "clump" | "cashew" | "raisin"

type DebrisItem = {
	part: BasePart,
	kind: DebrisKind,
	age: number,
	pullStart: number,
	size: Vector3,
	absorb: number?, -- seconds since it reached the player (then it shrinks away)
}

type PopupItem = {
	part: Part,
	gui: BillboardGui,
	label: TextLabel,
	age: number,
	duration: number,
	startPos: Vector3,
	riseHeight: number,
}

local localPlayer = Players.LocalPlayer
local OFFSCREEN_CF = CFrame.new(0, -5200, 0)
local DEBRIS_POOL_CAP = 220
local POPUP_POOL_CAP = 28

local debrisFolder: Folder = (function()
	local existing = workspace:FindFirstChild("FxDebris")
	if existing and existing:IsA("Folder") then
		existing:ClearAllChildren()
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "FxDebris"
	f.Parent = workspace
	return f
end)()

local popupFolder: Folder = (function()
	local existing = workspace:FindFirstChild("FxPopups")
	if existing and existing:IsA("Folder") then
		existing:ClearAllChildren()
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "FxPopups"
	f.Parent = workspace
	return f
end)()

local particleAnchor: Part = (function()
	local existing = workspace:FindFirstChild("FxParticleAnchor")
	if existing and existing:IsA("Part") then
		return existing
	end
	local p = Instance.new("Part")
	p.Name = "FxParticleAnchor"
	p.Size = Vector3.new(1, 1, 1)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.CFrame = OFFSCREEN_CF
	p.Parent = workspace
	return p
end)()

local steamEmitter: ParticleEmitter
local grainEmitter: ParticleEmitter
local gheeEmitter: ParticleEmitter
local bloomEffect: BloomEffect
local sunRaysEffect: SunRaysEffect
local dofEffect: DepthOfFieldEffect
local atmosphereEffect: Atmosphere? = nil
local atmosphereCreatedByFx = false
local originalAtmosphereProps: {
	Density: number,
	Offset: number,
	Color: Color3,
	Decay: Color3,
	Glare: number,
	Haze: number,
}? = nil

local debrisPools: { [DebrisKind]: { BasePart } } = { clump = {}, cashew = {}, raisin = {} }
local debrisTemplates: { [DebrisKind]: BasePart? } = {}
local activeDebris: { DebrisItem } = {}
local popupPool: { { part: Part, gui: BillboardGui, label: TextLabel } } = {}
local activePopups: { PopupItem } = {}

local qualityMode = "Auto" -- "Auto" | "Low" | "Medium" | "High" | "Ultra"
local activeTier: QualityPolicy.TierName = "Medium"
local autoEvaluated = false
local autoElapsed = 0
local autoFrames = 0
local fpsWindowElapsed = 0
local fpsWindowFrames = 0
local liveFps = 60

local currentLang = "en"
local trauma = 0
local shakeStepBound = false
local lastHypeTime = 0
local lastBlastClock = -10
local onTierChangedCallback: ((tier: string, mode: string, fps: number) -> ())? = nil
local getLastToolFn: (() -> (string, number))? = nil
local connections: { RBXScriptConnection } = {}

local DEBRIS_COLORS = {
	Color3.fromRGB(Config.COLORS.SAKKARAI[1], Config.COLORS.SAKKARAI[2], Config.COLORS.SAKKARAI[3]),
	Color3.fromRGB(176, 104, 46), -- dark jaggery
	Color3.fromRGB(226, 160, 78), -- ghee-glossed
	Color3.fromRGB(80, 36, 40), -- raisin
	Color3.fromRGB(240, 196, 120), -- cashew bit
}

local function setupLightingEffects()
	local b = Lighting:FindFirstChild("PongalBloom")
	if b and b:IsA("BloomEffect") then
		bloomEffect = b
	else
		bloomEffect = Instance.new("BloomEffect")
		bloomEffect.Name = "PongalBloom"
		bloomEffect.Parent = Lighting
	end

	local sr = Lighting:FindFirstChild("PongalSunRays")
	if sr and sr:IsA("SunRaysEffect") then
		sunRaysEffect = sr
	else
		sunRaysEffect = Instance.new("SunRaysEffect")
		sunRaysEffect.Name = "PongalSunRays"
		sunRaysEffect.Parent = Lighting
	end

	local dof = Lighting:FindFirstChild("PongalDOF")
	if dof and dof:IsA("DepthOfFieldEffect") then
		dofEffect = dof
	else
		dofEffect = Instance.new("DepthOfFieldEffect")
		dofEffect.Name = "PongalDOF"
		dofEffect.Parent = Lighting
	end

	-- Adopt existing map Atmosphere (and save its baseline for teardown) or create our own
	local existingAtm = Lighting:FindFirstChildOfClass("Atmosphere")
	if existingAtm then
		atmosphereEffect = existingAtm
		atmosphereCreatedByFx = (existingAtm.Name == "PongalAtmosphere")
		if not atmosphereCreatedByFx then
			originalAtmosphereProps = {
				Density = existingAtm.Density,
				Offset = existingAtm.Offset,
				Color = existingAtm.Color,
				Decay = existingAtm.Decay,
				Glare = existingAtm.Glare,
				Haze = existingAtm.Haze,
			}
		end
	else
		local atm = Instance.new("Atmosphere")
		atm.Name = "PongalAtmosphere"
		atm.Parent = Lighting
		atmosphereEffect = atm
		atmosphereCreatedByFx = true
	end
end

local GRAIN_TEXTURE = "rbxassetid://77633205073348" -- art/particles/grains.png (tools/make_grain_sprite.py)
local SOFT_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

local function setupParticles()
	-- Steam from the fresh bite: the inside of the pongal is hot.
	steamEmitter = Instance.new("ParticleEmitter")
	steamEmitter.Name = "PongalSteam"
	steamEmitter.Enabled = false
	steamEmitter.Texture = SOFT_TEXTURE
	steamEmitter.Lifetime = NumberRange.new(1.2, 2.0)
	steamEmitter.Speed = NumberRange.new(2, 4)
	steamEmitter.SpreadAngle = Vector2.new(25, 25)
	steamEmitter.Acceleration = Vector3.new(0, 3, 0)
	steamEmitter.Drag = 0.8
	steamEmitter.Rotation = NumberRange.new(0, 360)
	steamEmitter.RotSpeed = NumberRange.new(-25, 25)
	steamEmitter.LightInfluence = 0.6
	steamEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 2.2),
	})
	steamEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	steamEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 250, 240))
	steamEmitter.Parent = particleAnchor

	-- Single rice grains sprayed out of the bite (2x2 flipbook of grain variants).
	grainEmitter = Instance.new("ParticleEmitter")
	grainEmitter.Name = "PongalGrains"
	grainEmitter.Enabled = false
	grainEmitter.Texture = GRAIN_TEXTURE
	grainEmitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
	grainEmitter.FlipbookMode = Enum.ParticleFlipbookMode.Random
	grainEmitter.Lifetime = NumberRange.new(0.5, 0.8)
	grainEmitter.Speed = NumberRange.new(5, 10)
	grainEmitter.SpreadAngle = Vector2.new(30, 30)
	grainEmitter.Acceleration = Vector3.new(0, -50, 0)
	grainEmitter.Drag = 0.5
	grainEmitter.Rotation = NumberRange.new(0, 360)
	grainEmitter.RotSpeed = NumberRange.new(-360, 360)
	grainEmitter.LightInfluence = 1
	grainEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4, 0.12), NumberSequenceKeypoint.new(1, 0.4, 0.12) })
	grainEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.8, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	grainEmitter.Parent = particleAnchor

	-- Drops of ghee/jaggery syrup: small glossy amber drops that fall, stretched along their fall.
	gheeEmitter = Instance.new("ParticleEmitter")
	gheeEmitter.Name = "GheeDrops"
	gheeEmitter.Enabled = false
	gheeEmitter.Texture = SOFT_TEXTURE
	gheeEmitter.Lifetime = NumberRange.new(0.4, 0.7)
	gheeEmitter.Speed = NumberRange.new(4, 8)
	gheeEmitter.SpreadAngle = Vector2.new(40, 40)
	gheeEmitter.Acceleration = Vector3.new(0, -70, 0)
	gheeEmitter.LightEmission = 0.25
	gheeEmitter.Brightness = 1.5
	gheeEmitter.LightInfluence = 0.7
	gheeEmitter.Squash = NumberSequence.new(-0.6)
	gheeEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15, 0.04), NumberSequenceKeypoint.new(1, 0.1, 0.03) })
	gheeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	gheeEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 192, 72), Color3.fromRGB(214, 126, 30))
	gheeEmitter.Parent = particleAnchor
end

local function applyLightingForTier(tier: QualityPolicy.TierName)
	local baseColor = if originalAtmosphereProps then originalAtmosphereProps.Color else Color3.fromRGB(255, 214, 160)
	local baseDecay = if originalAtmosphereProps then originalAtmosphereProps.Decay else Color3.fromRGB(200, 120, 70)

	if tier == "Low" then
		bloomEffect.Enabled = false
		sunRaysEffect.Enabled = false
		dofEffect.Enabled = false
		if atmosphereEffect then
			atmosphereEffect.Density = 0.08
			atmosphereEffect.Offset = 0
			atmosphereEffect.Color = baseColor
			atmosphereEffect.Decay = baseDecay
			atmosphereEffect.Glare = 0
			atmosphereEffect.Haze = 0.4
		end
	elseif tier == "Medium" then
		bloomEffect.Enabled = true
		bloomEffect.Intensity = 0.1
		bloomEffect.Size = 12
		bloomEffect.Threshold = 1.4
		sunRaysEffect.Enabled = false
		dofEffect.Enabled = false
		if atmosphereEffect then
			atmosphereEffect.Density = 0.12
			atmosphereEffect.Offset = 0.1
			atmosphereEffect.Color = baseColor
			atmosphereEffect.Decay = baseDecay
			atmosphereEffect.Glare = 0
			atmosphereEffect.Haze = 0.4
		end
	elseif tier == "High" then
		-- Dec 8 polish: bloom only on the brightest ghee glints, light haze, no sun rays. The old
		-- softer settings washed the grain detail out of the pile.
		bloomEffect.Enabled = true
		bloomEffect.Intensity = 0.18
		bloomEffect.Size = 14
		bloomEffect.Threshold = 1.3
		sunRaysEffect.Enabled = false
		dofEffect.Enabled = false
		if atmosphereEffect then
			-- Dec 8 exterior pass: colours come from the map's clear blue-sky atmosphere.
			atmosphereEffect.Density = 0.2
			atmosphereEffect.Offset = 0.2
			atmosphereEffect.Color = baseColor
			atmosphereEffect.Decay = baseDecay
			-- Dec 29: a little glare scatters warm light round the low sun (atmospheric scattering).
			atmosphereEffect.Glare = 0.2
			atmosphereEffect.Haze = 0.5
		end
	else -- Ultra
		bloomEffect.Enabled = true
		bloomEffect.Intensity = 0.22
		bloomEffect.Size = 16
		bloomEffect.Threshold = 1.25
		sunRaysEffect.Enabled = true
		sunRaysEffect.Intensity = 0.03
		sunRaysEffect.Spread = 0.5
		-- Only a faint blur far away. Up close, DOF made the pongal look fuzzy in playtests.
		dofEffect.Enabled = true
		dofEffect.FarIntensity = 0.08
		dofEffect.FocusDistance = 60
		dofEffect.InFocusRadius = 60
		dofEffect.NearIntensity = 0
		if atmosphereEffect then
			atmosphereEffect.Density = 0.22
			atmosphereEffect.Offset = 0.2
			atmosphereEffect.Color = baseColor
			atmosphereEffect.Decay = baseDecay
			atmosphereEffect.Glare = 0.3 -- Dec 29: sun scattering halo (was 0.05)
			atmosphereEffect.Haze = 0.7 -- distant palms and fields fade into blue haze (was 0.5)
		end
	end
end

-- Colour for crumbs that have no texture (stand-in balls, special-coloured bits).
local CLUMP_TINT = Color3.fromRGB(214, 150, 62) -- fallback balls and tinted (special) bits
local CLUMP_TEXTURE = "rbxassetid://92872307824806" -- the pile's colour map (MaterialService.SakkaraiPongal)
local DEBRIS_PHYSICS = PhysicalProperties.new(0.8, 1.2, 0.02, 50, 50) -- sticky: no bounce, slides to a stop

local function createDebrisPart(kind: DebrisKind): BasePart
	local template = debrisTemplates[kind]
	local p: BasePart
	if template then
		p = template:Clone()
	else
		-- Until the meshes load (or if they can't), a plain ball in the pongal's colour.
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Material = Enum.Material.SmoothPlastic
		ball.Color = if kind == "raisin" then Color3.fromRGB(70, 30, 22) elseif kind == "cashew" then Color3.fromRGB(226, 182, 112) else CLUMP_TINT
		p = ball
	end
	p.Name = "Debris"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CustomPhysicalProperties = DEBRIS_PHYSICS
	p.CFrame = OFFSCREEN_CF
	p.Parent = debrisFolder
	return p
end

-- Debris meshes reuse the topping meshes: the rounded raisin body is a good lumpy clump when it
-- wears the pile's colour map instead of its photo. Loaded once in the background.
local function loadDebrisTemplates()
	local function load(name: string, kind: DebrisKind, keepTexture: boolean)
		local spec = PongalGarnish.meshSpec(name)
		if not spec or spec.mesh == "" then
			return
		end
		local ok, part = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri(spec.mesh), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
		end)
		if not ok or not part then
			return
		end
		local mp = part :: MeshPart
		-- Clumps wear the pile's own colour map. (The Mud material variant renders dark brown on
		-- meshes, like beans; the texture reads as a crumb of the same rice and jaggery.)
		mp.TextureID = if keepTexture then spec.texture else CLUMP_TEXTURE
		mp.Material = Enum.Material.SmoothPlastic
		mp.Color = Color3.new(1, 1, 1)
		debrisTemplates[kind] = mp
		-- Swap pooled stand-in balls for the mesh.
		for _, old in debrisPools[kind] do
			old:Destroy()
		end
		table.clear(debrisPools[kind])
	end
	load("Raisin", "clump", false)
	load("Cashew", "cashew", true)
	load("Raisin", "raisin", true)
end

local function createPopupSlot(): { part: Part, gui: BillboardGui, label: TextLabel }
	local p = Instance.new("Part")
	p.Name = "PopupAnchor"
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.CFrame = OFFSCREEN_CF
	p.Parent = popupFolder

	local gui = Instance.new("BillboardGui")
	gui.Adornee = p
	gui.Size = UDim2.fromOffset(150, 44)
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.Parent = p

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Fonts.Strong
	Fonts.fit(label, 28)
	label.TextColor3 = Color3.fromRGB(255, 224, 92)
	label.Text = ""
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(60, 26, 12)
	stroke.Parent = label

	return { part = p, gui = gui, label = label }
end

local function prewarmPools()
	for _ = 1, 40 do
		table.insert(debrisPools.clump, createDebrisPart("clump"))
	end
	for _ = 1, POPUP_POOL_CAP do
		table.insert(popupPool, createPopupSlot())
	end
end

function FxController.spawnPopup(pos: Vector3, text: string, color: Color3?, riseHeight: number?)
	local slot: { part: Part, gui: BillboardGui, label: TextLabel }? = nil
	if #popupPool > 0 then
		slot = table.remove(popupPool)
	elseif #activePopups > 0 then
		local oldest = table.remove(activePopups, 1) :: PopupItem
		slot = { part = oldest.part, gui = oldest.gui, label = oldest.label }
	end
	if not slot then
		return
	end

	local jitter = Vector3.new((math.random() - 0.5) * 1.6, 0.6 + math.random() * 0.6, (math.random() - 0.5) * 1.6)
	local startPos = pos + jitter
	slot.part.Position = startPos
	slot.label.Text = text
	slot.label.TextColor3 = color or Color3.fromRGB(255, 224, 92)
	slot.label.TextTransparency = 0
	slot.gui.Enabled = true

	table.insert(activePopups, {
		part = slot.part,
		gui = slot.gui,
		label = slot.label,
		age = 0,
		duration = 0.95,
		startPos = startPos,
		riseHeight = riseHeight or 3.2,
	})
end

local function recycleDebris(i: number)
	local item = table.remove(activeDebris, i) :: DebrisItem
	local p = item.part
	p.Anchored = true
	p.CanCollide = false
	p.AssemblyLinearVelocity = Vector3.zero
	p.AssemblyAngularVelocity = Vector3.zero
	p.CFrame = OFFSCREEN_CF
	if debrisTemplates[item.kind] and not p:IsA("MeshPart") then
		p:Destroy() -- a stand-in ball from before the mesh loaded
	else
		table.insert(debrisPools[item.kind], p)
	end
end

local function pickKind(): DebrisKind
	local r = math.random()
	if r < 0.03 then
		return "cashew"
	elseif r < 0.05 then
		return "raisin"
	end
	return "clump"
end

local function debrisSize(kind: DebrisKind, sizeScale: number): Vector3
	if kind == "cashew" then
		return Vector3.new(1, 0.26, 0.74) * (0.9 + math.random() * 0.3) * math.sqrt(sizeScale)
	elseif kind == "raisin" then
		return Vector3.new(1, 0.42, 0.72) * (0.6 + math.random() * 0.25) * math.sqrt(sizeScale)
	end
	-- A small lumpy crumb, a little flattened. Smaller than the pile's giant grains on purpose:
	-- bigger bits read as rocks flying out (Dec 8 playtest).
	local l = (0.45 + math.random() * 0.4) * sizeScale
	return Vector3.new(l, l * (0.5 + math.random() * 0.2), l * (0.65 + math.random() * 0.2))
end

-- A burst of pongal bits from a bite: surface = where the bite is on the pile's surface,
-- normal = the surface's outward normal, toward = flat direction to the player (may be zero).
function FxController.spawnBiteBurst(surface: Vector3, normal: Vector3, toward: Vector3, count: number, sizeScale: number, speedScale: number, specialColor: Color3?)
	if count <= 0 then
		return
	end
	local n = if normal.Magnitude > 1e-3 then normal.Unit else Vector3.yAxis
	-- A gentle spill: out of the bite and a little up, not a fountain.
	local aim = n * 0.7 + toward * 0.2 + Vector3.yAxis * 0.35
	aim = if aim.Magnitude > 1e-3 then aim.Unit else Vector3.yAxis
	for _ = 1, count do
		local kind = if specialColor then "clump" else pickKind()
		local pool = debrisPools[kind]
		local p: BasePart? = table.remove(pool)
		if not p then
			if #activeDebris < DEBRIS_POOL_CAP then
				p = createDebrisPart(kind)
			else
				recycleDebris(1)
				p = table.remove(pool) or createDebrisPart(kind)
			end
		end
		local part = p :: BasePart
		local size = debrisSize(kind, sizeScale)
		part.Size = size
		if kind == "clump" and not part:IsA("MeshPart") then
			part.Color = specialColor or CLUMP_TINT
		end
		part.Transparency = 0
		-- Start just outside the surface so it can't get stuck inside the pile.
		local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.8
		jitter -= n * jitter:Dot(n)
		local start = surface + n * (size.Y * 0.6 + 0.25) + jitter
		part.CFrame = CFrame.new(start) * CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		part.Anchored = false
		part.CanCollide = true
		local spread = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.6
		local dir = (aim + spread).Unit
		part.AssemblyLinearVelocity = dir * (4 + math.random() * 4) * speedScale
		part.AssemblyAngularVelocity = Vector3.new(math.random(-4, 4), math.random(-4, 4), math.random(-4, 4))
		table.insert(activeDebris, {
			part = part,
			kind = kind,
			age = 0,
			pullStart = 0.7 + math.random() * 0.4,
			size = size,
		})
	end
end

-- Simple burst straight up (the sugar check's balls landing on the glucometer).
function FxController.spawnDebrisBurst(origin: Vector3, count: number, speedScale: number, isSpecialColor: Color3?)
	FxController.spawnBiteBurst(origin, Vector3.yAxis, Vector3.zero, count, 0.6, speedScale, isSpecialColor)
end

function FxController.addTrauma(amount: number)
	trauma = math.min(1, trauma + amount)
end

local function emitScoopParticles(pos: Vector3, normal: Vector3, isBlast: boolean)
	local effects = (Config.GRAPHICS :: any)[activeTier].effects
	if effects == "minimal" then
		return
	end
	-- Point the anchor's top along the surface normal: emitters spray out of its Top face.
	local up = if normal.Magnitude > 1e-3 then normal.Unit else Vector3.yAxis
	local right = up:Cross(Vector3.zAxis)
	if right.Magnitude < 0.1 then
		right = up:Cross(Vector3.xAxis)
	end
	right = right.Unit
	particleAnchor.CFrame = CFrame.fromMatrix(pos + up * 0.6, right, up)
	steamEmitter:Emit(if isBlast then 12 else 2)
	if effects == "full" or effects == "ultra" then
		local mult = if isBlast then 3 else 1
		grainEmitter:Emit((if effects == "ultra" then 6 else 4) * mult)
		gheeEmitter:Emit((if effects == "ultra" then 3 else 2) * mult)
	end
end

-- Where a bite is on the pile's surface. The server sends the eaten cells' centre, which is
-- inside the pile, so cast from the player's head toward it and use the first surface hit.
-- Returns the surface point, its outward normal, and the flat direction back to the player.
local surfaceParams = RaycastParams.new()
surfaceParams.FilterType = Enum.RaycastFilterType.Exclude
local function biteSurface(pos: Vector3): (Vector3, Vector3, Vector3)
	local character = localPlayer.Character
	local head = character and character:FindFirstChild("Head")
	local from = if head and head:IsA("BasePart") then head.Position else pos + Vector3.new(0, 6, 0)
	local delta = pos - from
	if delta.Magnitude < 0.5 then
		return pos, Vector3.yAxis, Vector3.zero
	end
	local dir = delta.Unit
	local flat = Vector3.new(-dir.X, 0, -dir.Z)
	local toward = if flat.Magnitude > 0.05 then flat.Unit else Vector3.zero
	local exclude: { Instance } = { debrisFolder, popupFolder, particleAnchor }
	if character then
		table.insert(exclude, character)
	end
	local toppings = workspace:FindFirstChild("PileToppings")
	if toppings then
		table.insert(exclude, toppings)
	end
	surfaceParams.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(from, dir * (delta.Magnitude + 4), surfaceParams)
	if hit then
		return hit.Position, hit.Normal, toward
	end
	return pos - dir * 1.5, -dir, toward
end

local impactDelayFn: (() -> number)? = nil

-- ToolVisuals: seconds until the local tool swing reaches the pongal.
function FxController.setImpactDelayGetter(fn: () -> number)
	impactDelayFn = fn
end

local function showEatResult(amount: number, x: number, y: number, z: number, info: { karumbu: number?, nei: boolean?, full: boolean?, tool: string? }?)
	local surface, normal, toward = biteSurface(Vector3.new(x, y, z))
	local pos = surface
	local tierCfg = (Config.GRAPHICS :: any)[activeTier] or Config.GRAPHICS.Medium

	local perCell = (ReplicatedStorage:GetAttribute("PerCell") or 1) :: number
	local toolId = if info and type(info.tool) == "string" then info.tool else nil
	local isCookerBlast: boolean
	local isAndaSlam: boolean
	if toolId then
		isCookerBlast = (toolId == "Cooker")
		isAndaSlam = (toolId == "Anda")
	else
		local lastTool = "Hand"
		local lastClock = 0
		if getLastToolFn then
			lastTool, lastClock = getLastToolFn()
		end
		local nowClock = os.clock()
		isCookerBlast = (lastTool == "Cooker" and nowClock - lastClock < 1.2) or (amount >= perCell * 50)
		isAndaSlam = (lastTool == "Anda" and nowClock - lastClock < 0.8)
	end

	local formatted = Format.number(amount, currentLang)
	FxController.spawnPopup(pos, "+" .. formatted, Color3.fromRGB(255, 224, 92), 3.4)

	if info then
		if info.karumbu and info.karumbu > 0 then
			FxController.spawnPopup(
				pos + Vector3.new(0, 1.2, 0),
				Strings.get("Popup_Karumbu", currentLang, { amount = info.karumbu }),
				Color3.fromRGB(140, 235, 110),
				4.2
			)
		end
		if info.nei then
			FxController.spawnPopup(
				pos + Vector3.new(0, 1.8, 0),
				Strings.get("Popup_Nei", currentLang),
				Color3.fromRGB(255, 240, 120),
				4.5
			)
		end
		if info.full then
			FxController.spawnPopup(
				pos + Vector3.new(0, 1.4, 0),
				Strings.get("Popup_Full", currentLang),
				Color3.fromRGB(255, 95, 75),
				4.0
			)
		end
	end

	-- Occasional Tamil/Tanglish flavor popup on big scoops
	local now = os.clock()
	if amount >= perCell * 12 and (now - lastHypeTime > 3.5) then
		lastHypeTime = now
		local hypeKey = if isCookerBlast
			then "Popup_Mass"
			elseif amount >= perCell * 30 then "Popup_VeraLevel"
			else "Popup_Semma"
		FxController.spawnPopup(
			pos + Vector3.new(0, 2.2, 0),
			Strings.get(hypeKey, currentLang),
			Color3.fromRGB(255, 248, 231),
			4.8
		)
	end

	-- Bigger bites throw more and bigger bits: one Hand cell gives a few small clumps, a Spoon
	-- or Anda scoop a handful of big ones.
	local cells = math.max(1, amount / perCell)
	local sizeScale = math.clamp(0.85 + 0.15 * math.sqrt(cells), 0.9, 1.8)
	local debrisCount = math.max(1, math.floor(tierCfg.debris * math.clamp(math.sqrt(cells) / 5, 0.15, 1.6) + 0.5))
	local speedScale = 1
	if isCookerBlast then
		debrisCount = math.min(DEBRIS_POOL_CAP, math.max(debrisCount * 2, 12))
		speedScale = 2.2
		if now - lastBlastClock > 0.25 then
			lastBlastClock = now
			FxController.addTrauma(0.75)
		end
	elseif isAndaSlam then
		FxController.addTrauma(0.22)
	end

	local specialColor: Color3? = nil
	if info and info.nei then
		specialColor = Color3.fromRGB(255, 226, 120)
	elseif info and type(info.karumbu) == "number" and info.karumbu > 0 then -- 0 is truthy in Luau
		specialColor = Color3.fromRGB(168, 84, 50)
	end

	FxController.spawnBiteBurst(surface, normal, toward, debrisCount, sizeScale, speedScale, specialColor)
	emitScoopParticles(surface, normal, isCookerBlast)
end

-- The bite burst waits for the swing to land (Dec 8 tool animations), so crumbs fly when the
-- spoon or kadai actually hits.
local function onEatResult(amount: number, x: number, y: number, z: number, info: { karumbu: number?, nei: boolean?, full: boolean?, tool: string? }?)
	local delay = if impactDelayFn then impactDelayFn() else 0
	if delay > 0.02 then
		task.delay(delay, showEatResult, amount, x, y, z, info)
	else
		showEatResult(amount, x, y, z, info)
	end
end

function FxController.setLanguage(lang: string)
	currentLang = lang
end

function FxController.setLastToolGetter(fn: () -> (string, number))
	getLastToolFn = fn
end

function FxController.setOnTierChanged(cb: (tier: string, mode: string, fps: number) -> ())
	onTierChangedCallback = cb
end

function FxController.getQualityState(): (string, string, number)
	return qualityMode, activeTier, math.floor(liveFps + 0.5)
end

function FxController.setQualityMode(mode: string)
	if mode == "Auto" then
		qualityMode = "Auto"
		local savedVal = 0
		pcall(function()
			local ugs = UserSettings():GetService("UserGameSettings")
			savedVal = ugs.SavedQualityLevel.Value
		end)
		activeTier = QualityPolicy.tierFromSavedQuality(savedVal)
		autoEvaluated = false
		autoElapsed = 0
		autoFrames = 0
	else
		local clamped = QualityPolicy.clampTier(mode)
		qualityMode = clamped
		activeTier = clamped
		autoEvaluated = true
	end

	applyLightingForTier(activeTier)
	if onTierChangedCallback then
		onTierChangedCallback(activeTier, qualityMode, math.floor(liveFps + 0.5))
	end
end

-- Pile steam (Claude): soft wisps rise from random visible lumps near the camera, so the pile
-- reads as hot, fresh pongal. None on Low.
local PILE_STEAM_INTERVAL = { Low = 0, Medium = 0.6, High = 0.3, Ultra = 0.2 }
local pileSteamEmitter: ParticleEmitter? = nil
local pileSteamAnchor: Part? = nil
local pileSteamTimer = 0
local pileLumps: { Instance } = {}
local pileLumpsAge = math.huge

local function setupPileSteam()
	local anchor = Instance.new("Part")
	anchor.Name = "PileSteamAnchor"
	anchor.Size = Vector3.new(1.5, 0.2, 1.5)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.CFrame = OFFSCREEN_CF
	anchor.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Name = "PileSteam"
	e.Enabled = false
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 250, 238))
	e.LightInfluence = 0.6
	e.Lifetime = NumberRange.new(2.2, 3.4)
	e.Speed = NumberRange.new(1.2, 2.4)
	e.SpreadAngle = Vector2.new(14, 14)
	e.Acceleration = Vector3.new(0.4, 1.2, 0)
	e.Drag = 0.6
	e.RotSpeed = NumberRange.new(-20, 20)
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 3.6) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = anchor
	pileSteamEmitter = e
	pileSteamAnchor = anchor
end

local function stepPileSteam(dt: number)
	local interval = PILE_STEAM_INTERVAL[activeTier] or 0
	local emitter, anchor = pileSteamEmitter, pileSteamAnchor
	if interval <= 0 or not emitter or not anchor then
		return
	end
	pileSteamTimer += dt
	pileLumpsAge += dt
	if pileSteamTimer < interval then
		return
	end
	pileSteamTimer = 0
	local folder = workspace:FindFirstChild("PileParts")
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if Config.PILE_STYLE == "terrain" then
		-- The pile is one terrain mass: puff from a known surface spot near the camera.
		local spot = PileTerrain.surfacePointNear(camera.CFrame.Position, 70)
		if spot then
			anchor.CFrame = CFrame.new(spot + Vector3.new(0, 0.4, 0))
			emitter:Emit(1)
		end
		return
	end
	if not folder then
		return
	end
	if pileLumpsAge > 3 then
		pileLumps = folder:GetChildren() -- refreshed rarely; the pool is reused, not rebuilt
		pileLumpsAge = 0
	end
	local camPos = camera.CFrame.Position
	for _ = 1, 8 do -- a few tries to find a drawn lump near the camera
		local lump = pileLumps[math.random(1, math.max(1, #pileLumps))]
		if lump and lump:IsA("BasePart") then
			local pos = lump.Position
			if pos.Y > -1000 and (pos - camPos).Magnitude < 70 then
				anchor.CFrame = CFrame.new(pos + Vector3.new(0, lump.Size.Y * 0.45, 0))
				emitter:Emit(1)
				return
			end
		end
	end
end

-- Sugar check (Claude): on a deposit, a handful of sakkarai pongal balls arc from the player
-- into Doctor Mama's glucometer, the screen shows the reading, and rupees pop over your head.
local DIP_BALLS = { Low = 3, Medium = 5, High = 8, Ultra = 10 }

local function nearestGlucometer(from: Vector3): BasePart?
	local map = workspace:FindFirstChild("Map")
	if not map then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = math.huge
	for _, storey in map:GetChildren() do
		local station = storey:FindFirstChild("Clinic")
		local screen = station and station:FindFirstChild("Glucometer")
		if screen and screen:IsA("BasePart") then
			local d = (screen.Position - from).Magnitude
			if d < bestDist then
				best, bestDist = screen, d
			end
		end
	end
	return if bestDist <= 40 then best else nil
end

local function arc(p: BasePart, from: Vector3, to: () -> Vector3, height: number, duration: number, onDone: () -> ())
	local t = 0
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function(dt)
		t = math.min(1, t + dt / duration)
		local target = to()
		local pos = from:Lerp(target, t) + Vector3.new(0, math.sin(t * math.pi) * height, 0)
		p.CFrame = CFrame.new(pos)
		if t >= 1 then
			conn:Disconnect()
			onDone()
		end
	end)
end

local function showReading(screen: BasePart, sugar: number)
	local gui = screen:FindFirstChildOfClass("SurfaceGui")
	local label = gui and gui:FindFirstChildOfClass("TextLabel")
	if not label then
		return
	end
	-- Count up to the reading in red, hold it, then settle back to 90.
	local steps = 12
	for i = 1, steps do
		task.delay(i * 0.05, function()
			label.Text = tostring(math.floor(Config.SUGAR.BASE + (sugar - Config.SUGAR.BASE) * i / steps)) .. "\nmg/dL"
			label.TextColor3 = Color3.fromRGB(170, 20, 20)
		end)
	end
	task.delay(2.6, function()
		label.Text = tostring(Config.SUGAR.BASE) .. "\nmg/dL"
		label.TextColor3 = Color3.fromRGB(20, 40, 24)
	end)
end

local function playSugarCheck(rupees: number, sugar: number)
	local character = localPlayer.Character
	local head = character and character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local screen = nearestGlucometer(head.Position)
	if not screen then
		return
	end
	local target = screen.Position
	local count = DIP_BALLS[activeTier] or 5
	for i = 1, count do
		task.delay((i - 1) * 0.07, function()
			if not head.Parent then
				return
			end
			local p = Instance.new("Part")
			p.Name = "SugarBall"
			p.Shape = Enum.PartType.Ball
			p.Size = Vector3.new(0.8, 0.8, 0.8)
			p.Color = DEBRIS_COLORS[math.random(1, 3)]
			p.Material = Enum.Material.SmoothPlastic
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			local start = head.Position + Vector3.new((math.random() - 0.5) * 1.2, -0.3, (math.random() - 0.5) * 1.2)
			p.CFrame = CFrame.new(start)
			p.Parent = debrisFolder
			arc(p, start, function() return target end, 3, 0.42, function()
				FxController.spawnDebrisBurst(target, 1, 0.3, p.Color)
				p:Destroy()
			end)
		end)
	end
	task.delay((count - 1) * 0.07 + 0.45, function()
		showReading(screen, sugar)
	end)
	task.delay((count - 1) * 0.07 + 0.9, function()
		if head.Parent then
			FxController.spawnPopup(head.Position + Vector3.new(0, 1.5, 0), "+₹" .. Format.number(rupees, currentLang), Color3.fromRGB(255, 214, 92), 4)
		end
	end)
end

-- Signs inside the house (storey names, the clinic) are BillboardGuis; from a camera zoomed out
-- past the walls they still drew over the outside of the house. Hide them while the camera is
-- outside the building (Dec 8 exterior pass).
local function watchIndoorSigns()
	local C = Config.CELL
	local x0 = Config.ORIGIN.x - Config.WALKWAY_WIDTH
	local x1 = Config.ORIGIN.x + Config.GRID.X * C
	local z0, z1 = Config.ORIGIN.z, Config.ORIGIN.z + Config.GRID.Z * C
	local yTop = Config.ORIGIN.y + Config.GRID.Y * C + 14
	local inside: boolean? = nil
	local accum = 0
	RunService.RenderStepped:Connect(function(dt)
		accum += dt
		if accum < 0.2 then
			return
		end
		accum = 0
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local p = cam.CFrame.Position
		local now = p.X > x0 and p.X < x1 and p.Z > z0 and p.Z < z1 and p.Y < yTop
		if now == inside then
			return
		end
		inside = now
		local map = workspace:FindFirstChild("Map")
		if map then
			for _, g in map:GetDescendants() do
				if g:IsA("BillboardGui") then
					g.Enabled = now
				end
			end
		end
	end)
end

function FxController.init(initialLang: string?)
	if initialLang then
		currentLang = initialLang
	end
	setupLightingEffects()
	setupParticles()
	watchIndoorSigns()
	setupPileSteam()
	prewarmPools()
	task.spawn(loadDebrisTemplates)
	FxController.setQualityMode("Auto")

	table.insert(connections, Net.get("EatResult").OnClientEvent:Connect(onEatResult))
	table.insert(connections, Net.get("Announce").OnClientEvent:Connect(function(key: string, args: any)
		if key == "Deposit" and type(args) == "table" then
			playSugarCheck(tonumber(args.rupees) or 0, tonumber(args.sugar) or Config.SUGAR.MAX)
		end
	end))

	RunService:BindToRenderStep("PongalCamShake", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		if trauma <= 0 then
			return
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local shake = trauma * trauma
		local rx = (math.random() - 0.5) * 0.05 * shake
		local ry = (math.random() - 0.5) * 0.05 * shake
		local rz = (math.random() - 0.5) * 0.07 * shake
		camera.CFrame = camera.CFrame * CFrame.Angles(rx, ry, rz)
		trauma = math.max(0, trauma - dt * 1.9)
	end)
	shakeStepBound = true
end

function FxController.step(dt: number)
	stepPileSteam(dt)
	-- Rolling FPS + 10s Auto Quality check
	fpsWindowElapsed += dt
	fpsWindowFrames += 1
	if fpsWindowElapsed >= 1.0 then
		liveFps = fpsWindowFrames / fpsWindowElapsed
		fpsWindowElapsed = 0
		fpsWindowFrames = 0
	end

	if qualityMode == "Auto" and not autoEvaluated then
		autoElapsed += dt
		autoFrames += 1
		if autoElapsed >= QualityPolicy.AUTO_SAMPLE_SECONDS then
			autoEvaluated = true
			local avgFps = autoFrames / autoElapsed
			local newTier, changed = QualityPolicy.evaluateAutoTier(activeTier, avgFps, autoElapsed, true)
			if changed then
				activeTier = newTier
				applyLightingForTier(activeTier)
				if onTierChangedCallback then
					onTierChangedCallback(activeTier, qualityMode, math.floor(avgFps + 0.5))
				end
			end
		end
	end

	-- Update active spill debris & popups with clamped dt so long frames don't skip animations
	local animDt = math.min(dt, 0.1)
	local playerPos: Vector3? = nil
	local char = localPlayer.Character
	if char then
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			playerPos = root.Position
		end
	end

	local lifetime = Config.DEBRIS_LIFETIME
	for i = #activeDebris, 1, -1 do
		local item = activeDebris[i]
		item.age += animDt
		local p = item.part
		if item.age >= lifetime or not p.Parent then
			recycleDebris(i)
		elseif item.absorb then
			-- Reached the player: shrink away quickly.
			item.absorb += animDt
			local k = 1 - item.absorb / 0.15
			if k <= 0 then
				recycleDebris(i)
			else
				p.Size = item.size * k
			end
		else
			if playerPos and item.age >= item.pullStart then
				local toPlayer = playerPos - p.Position
				local dist = toPlayer.Magnitude
				if dist < 3 then
					item.absorb = 0
					p.Anchored = true
				elseif dist < 50 then
					-- Pulled in: stop colliding so nothing on the pile can snag it on the way.
					p.CanCollide = false
					p.AssemblyLinearVelocity = p.AssemblyLinearVelocity:Lerp(toPlayer.Unit * 30, math.min(1, animDt * 6))
				end
			end
			local fadeStart = lifetime - 0.6
			if item.age > fadeStart then
				p.Transparency = math.clamp((item.age - fadeStart) / 0.6, 0, 1)
			end
		end
	end

	-- Update floating +N popups
	for i = #activePopups, 1, -1 do
		local pop = activePopups[i]
		pop.age += animDt
		if pop.age >= pop.duration then
			pop.gui.Enabled = false
			pop.part.CFrame = OFFSCREEN_CF
			table.remove(activePopups, i)
			table.insert(popupPool, { part = pop.part, gui = pop.gui, label = pop.label })
		else
			local u = pop.age / pop.duration
			local ease = 1 - (1 - u) * (1 - u)
			pop.part.Position = pop.startPos + Vector3.new(0, pop.riseHeight * ease, 0)
			if u > 0.6 then
				pop.label.TextTransparency = (u - 0.6) / 0.4
			end
		end
	end
end

function FxController.destroy()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	if shakeStepBound then
		pcall(function()
			RunService:UnbindFromRenderStep("PongalCamShake")
		end)
		shakeStepBound = false
	end
	if atmosphereEffect and atmosphereEffect.Parent and originalAtmosphereProps then
		atmosphereEffect.Density = originalAtmosphereProps.Density
		atmosphereEffect.Offset = originalAtmosphereProps.Offset
		atmosphereEffect.Color = originalAtmosphereProps.Color
		atmosphereEffect.Decay = originalAtmosphereProps.Decay
		atmosphereEffect.Glare = originalAtmosphereProps.Glare
		atmosphereEffect.Haze = originalAtmosphereProps.Haze
	end
	debrisFolder:Destroy()
	popupFolder:Destroy()
	particleAnchor:Destroy()
end

return FxController
