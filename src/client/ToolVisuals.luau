--!strict
-- Tool models in players' hands and their eating animations (Claude, Dec 8).
--
-- Every client builds, for every character, the tool that player has equipped (the player's
-- EquippedTool attribute), welded to the right hand. Uses play an animation:
--   Hand    grab with alternating hands, stuff it in, chew
--   Spoon   dip, scoop, flick to the mouth
--   Kadai   two-handed sweep right to left, then tip it back into the mouth
--   Anda    lift overhead, slam mouth-down into the pile, lift it back full
--   Cooker  hold it out rattling and steaming, then whistle and blast (recoil)
-- The animations are procedural: each frame (RunService.PreSimulation, after the Animator has
-- posed the character) the arm, waist and neck Motor6D.Transforms are blended toward keyframed
-- poses (Motor6D or, on newer avatars, AnimationConstraint). No animation assets, so nothing to upload, and it works in a live game.
-- Only R15 characters animate; R6 characters just hold the tool.
--
-- The local player's swings start on click (InputController); other players' swings arrive from
-- the server ("ToolSwing"), so everyone sees everyone eat.

local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local ToolVisuals = {}

local localPlayer = Players.LocalPlayer

----------------------------------------------------------------------------------------------
-- Tool models
----------------------------------------------------------------------------------------------

-- Meshes from tools/make_tool_meshes.py (art/tools/*.glb, uploaded as Model assets). meshSize and
-- the points are in the mesh's own units, relative to its bounding-box centre (art/tools/tools.json).
-- An empty mesh id means "not uploaded yet": a rough stand-in shape is used instead.
type ToolDef = {
	mesh: string,
	meshSize: Vector3,
	points: { [string]: Vector3 },
	length: number, -- in-game studs along the mesh's longest side
	color: Color3,
	material: Enum.Material,
	reflectance: number,
	-- Tool axes in the right hand's frame: the mesh's +X and +Y become these hand-local vectors.
	-- (Hand frame: -Y runs out along the fingers, -Z is the back of the hand / up when the arm
	-- points forward.)
	axisX: Vector3,
	axisY: Vector3,
	grip: string, -- point held in the fist
	gripShift: Vector3?, -- extra offset of the grip point in mesh units
	load: string?, -- where the scooped pongal sits
	loadSize: Vector3?,
}

local TOOL_DEFS: { [string]: ToolDef } = {
	Spoon = {
		mesh = "rbxassetid://136908090789052", meshSize = Vector3.new(4.3, 0.6949, 1.1),
		points = { grip = Vector3.new(-1.55, 0.3025, 0), load = Vector3.new(1.35, -0.02, 0) },
		length = 3.0, color = Color3.fromRGB(206, 210, 216), material = Enum.Material.Metal, reflectance = 0.12,
		-- Held like a real spoon: it leaves the fist on the thumb side, the bowl opening toward the
		-- fingertips, so a curled wrist brings the bowl back to the mouth.
		axisX = Vector3.new(0, 0, -1), axisY = Vector3.new(0, -1, 0),
		grip = "grip", load = "load", loadSize = Vector3.new(1.1, 0.55, 0.85),
	},
	Kadai = {
		mesh = "rbxassetid://99076293489238", meshSize = Vector3.new(5.34, 1.1483, 4.5075),
		points = { grip = Vector3.new(2.62, 0.4959, 0), load = Vector3.new(0, -0.05, 0) },
		length = 3.27, color = Color3.fromRGB(46, 44, 46), material = Enum.Material.Metal, reflectance = 0.05,
		-- Right fist on the right loop handle, pan out in front on a diagonal so its back rim clears
		-- the chest; the left hand steadies the near rim (ANIMS.Kadai). Axes solved in Studio.
		axisX = Vector3.new(0.951, 0.307, 0.022), axisY = Vector3.new(-0.002, 0.078, -0.997),
		grip = "grip", load = "load", loadSize = Vector3.new(2.6, 0.9, 2.4),
	},
	Anda = {
		mesh = "rbxassetid://100231306167922", meshSize = Vector3.new(2.2376, 1.5482, 2.2376),
		points = { grip = Vector3.new(1.1, -0.1541, 0), load = Vector3.new(0, 0.62, 0) },
		length = 2.27, color = Color3.fromRGB(216, 164, 64), material = Enum.Material.Metal, reflectance = 0.1,
		-- Hugged in both hands, one on each side of the belly, against the chest. Sized so the left
		-- fist lands on the far side when the arms mirror each other.
		axisX = Vector3.new(0.999, -0.049, 0.001), axisY = Vector3.new(0.009, 0.167, -0.986),
		grip = "grip", load = "load", loadSize = Vector3.new(1.9, 0.7, 1.9),
	},
	Cooker = {
		mesh = "rbxassetid://86365685616365", meshSize = Vector3.new(2.16, 1.76, 2.16),
		points = { handle = Vector3.new(1.0, 0.24, 0), lidHandle = Vector3.new(1.0, 0.44, 0), vent = Vector3.new(0, 0.88, 0) },
		length = 2.1, color = Color3.fromRGB(200, 204, 210), material = Enum.Material.Metal, reflectance = 0.1,
		-- Held by the long body handle; the body sits out in front of the fist.
		axisX = Vector3.new(0, 1, 0), axisY = Vector3.new(0, 0, -1),
		grip = "handle", gripShift = Vector3.new(1.6, 0, 0),
	},
}

local PONGAL = Color3.fromRGB(222, 156, 66)
local templates: { [string]: BasePart } = {}
local IS_STUDIO = game:GetService("RunService"):IsStudio()
-- Roblox's glTF import turns a mesh 180 degrees about Y (glTF faces +Z, Roblox -Z), so the
-- uploaded part's +X is the source's -X. Points in TOOL_DEFS use the source (tools.json) frame;
-- MESH_FIX maps that frame onto the part. It is its own inverse.
local MESH_FIX = CFrame.Angles(0, math.pi, 0)

local function scaleOf(def: ToolDef): number
	local m = def.meshSize
	return def.length / math.max(m.X, m.Y, m.Z)
end

local function newPart(props: { [string]: any }): BasePart
	local p = Instance.new(props.ClassName or "Part") :: BasePart
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "ClassName" then
			(p :: any)[k] = v
		end
	end
	return p
end

-- Weld b to a, keeping b at the CFrame given relative to a.
local function attach(a: BasePart, b: BasePart, rel: CFrame)
	b.CFrame = a.CFrame * rel
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = rel
	w.Parent = b
end

local function mainPart(name: string, def: ToolDef): BasePart
	local k = scaleOf(def)
	local template = templates[name]
	local p: BasePart
	if template then
		p = template:Clone()
	else
		-- Stand-in until the mesh is uploaded: an ellipsoid the size of the mesh.
		p = newPart({ Shape = Enum.PartType.Ball })
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Sphere
		sm.Parent = p
	end
	p.Name = name
	p.Size = def.meshSize * k
	p.Color = def.color
	p.Material = def.material
	p.Reflectance = def.reflectance
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	return p
end

type Visual = {
	model: Model,
	main: BasePart,
	load: BasePart?,
	steam: ParticleEmitter?,
	trail: Trail?,
}

local function buildTool(name: string, hand: BasePart): Visual?
	local def = TOOL_DEFS[name]
	if not def then
		return nil
	end
	local k = scaleOf(def)
	local model = Instance.new("Model")
	model.Name = "ToolVisual"
	local main = mainPart(name, def)
	main.Parent = model
	-- Grip: the tool's grip point sits in the fist (just below the hand's centre).
	local gripMesh = def.points[def.grip] + (def.gripShift or Vector3.zero)
	local orient = CFrame.fromMatrix(Vector3.zero, def.axisX, def.axisY)
	local fist = Vector3.new(0, -hand.Size.Y * 0.35, 0)
	local rel = CFrame.new(fist) * orient * CFrame.new(-gripMesh * k) * MESH_FIX
	attach(hand, main, rel)
	local visual: Visual = { model = model, main = main }

	if def.load then
		local loadPos = def.points[def.load] * k
		local blob = newPart({ Name = "PongalLoad", Shape = Enum.PartType.Ball, Size = (def.loadSize or Vector3.one) * k,
			Color = PONGAL, Material = Enum.Material.SmoothPlastic, Transparency = 1, CastShadow = false })
		blob.Parent = model
		attach(main, blob, MESH_FIX * CFrame.new(loadPos))
		visual.load = blob
	end

	if name == "Cooker" then
		-- Bakelite handles on body and lid, the whistle weight on the vent.
		local s = k
		local hp = def.points.handle * s
		local handle = newPart({ Name = "Handle", Size = Vector3.new(2.0, 0.28, 0.34) * s / 0.88,
			Color = Color3.fromRGB(28, 26, 26), Material = Enum.Material.SmoothPlastic })
		handle.Parent = model
		attach(main, handle, MESH_FIX * CFrame.new(hp + Vector3.new(handle.Size.X / 2 - 0.05, 0, 0)))
		local lp = def.points.lidHandle * s
		local lid = newPart({ Name = "LidHandle", Size = Vector3.new(1.8, 0.2, 0.3) * s / 0.88,
			Color = Color3.fromRGB(28, 26, 26), Material = Enum.Material.SmoothPlastic })
		lid.Parent = model
		attach(main, lid, MESH_FIX * CFrame.new(lp + Vector3.new(lid.Size.X / 2 - 0.05, 0, 0)))
		local vp = def.points.vent * s
		local weight = newPart({ Name = "Weight", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.32, 0.42, 0.42),
			Color = Color3.fromRGB(36, 34, 34), Material = Enum.Material.Metal })
		weight.Parent = model
		attach(main, weight, MESH_FIX * CFrame.new(vp + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)))
		local steam = Instance.new("ParticleEmitter")
		steam.Name = "CookerSteam"
		steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		steam.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		steam.LightInfluence = 0.6
		steam.Rate = 0
		steam.Lifetime = NumberRange.new(0.5, 0.9)
		steam.Speed = NumberRange.new(6, 10)
		steam.SpreadAngle = Vector2.new(12, 12)
		steam.EmissionDirection = Enum.NormalId.Right -- weight cylinder's +X points up
		steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1.6) })
		steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		steam.Parent = weight
		visual.steam = steam
	elseif name == "Kadai" then
		-- A short swoosh trail along the rim while sweeping.
		local r = def.meshSize.X * k / 2 * 0.8
		local a0 = Instance.new("Attachment")
		a0.Position = MESH_FIX * Vector3.new(-r, 0.4 * k, 0)
		a0.Parent = main
		local a1 = Instance.new("Attachment")
		a1.Position = MESH_FIX * Vector3.new(-r, -0.2 * k, 0)
		a1.Parent = main
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.18
		trail.Color = ColorSequence.new(Color3.fromRGB(255, 236, 200))
		trail.Transparency = NumberSequence.new(0.55, 1)
		trail.LightEmission = 0.3
		trail.Enabled = false
		trail.Parent = main
		visual.trail = trail
	end
	return visual
end

----------------------------------------------------------------------------------------------
-- Animations: keyframes of joint angles in degrees (x, y, z), applied to Motor6D.Transform.
-- R15 axes: +x raises an arm forward / bends an elbow or wrist forward / tips the torso or head
-- back; +y turns left; +z swings the right arm out to the side (left arm: mirrored).
----------------------------------------------------------------------------------------------

type Pose = { [string]: Vector3 }
type Key = { t: number, pose: Pose, aim: number? }
type Anim = {
	duration: number, -- at the base tool speed
	minDuration: number, -- fastest it plays at max speed upgrades
	impact: number, -- fraction of the duration where the tool meets the pongal
	keys: { Key },
	hold: Pose?, -- carrying pose while the tool is equipped
	alternate: boolean?, -- left and right hands take turns (Hand)
	load: { number }?, -- fraction window where the scooped pongal shows
	shake: { number }?, -- fraction window where the tool rattles (Cooker)
	trail: { number }?, -- fraction window for the swoosh trail (Kadai)
}

local V = Vector3.new

local ANIMS: { [string]: Anim } = {
	Hand = {
		duration = 0.36, minDuration = 0.22, impact = 0.45, alternate = true, load = { 0.47, 0.8 },
		keys = {
			{ t = 0, pose = { RightShoulder = V(20, 0, -4), RightElbow = V(20, 0, 0) } },
			{ t = 0.36, pose = { RightShoulder = V(100, 0, -8), RightElbow = V(12, 0, 0), RightWrist = V(-25, 0, 0), Waist = V(-14, 10, 0), Neck = V(-8, 0, 0) }, aim = 1 },
			{ t = 0.5, pose = { RightShoulder = V(94, 0, -8), RightElbow = V(26, 0, 0), RightWrist = V(28, 0, 0), Waist = V(-12, 8, 0), Neck = V(-6, 0, 0) }, aim = 1 },
			{ t = 0.78, pose = { RightShoulder = V(48, 0, -32), RightElbow = V(130, 0, 0), RightWrist = V(12, 0, 0), Waist = V(-4, 0, 0), Neck = V(-12, 0, 0) } },
			{ t = 1, pose = { RightShoulder = V(20, 0, -6), RightElbow = V(40, 0, 0), Neck = V(4, 0, 0) } },
		},
	},
	Spoon = {
		-- Ready (raised at the side) -> dip (arm out, spoon into the pile) -> scoop (flick up, bowl
		-- up) -> mouth (fist under the chin, bowl at the lips). Poses found by measuring the bowl
		-- against the head in Studio.
		duration = 0.5, minDuration = 0.2, impact = 0.36, load = { 0.44, 0.86 },
		hold = { RightShoulder = V(20, 0, 10), RightElbow = V(60, 0, 0), RightWrist = V(-20, -40, 0) },
		keys = {
			{ t = 0, pose = { RightShoulder = V(20, 0, 10), RightElbow = V(60, 0, 0), RightWrist = V(-20, -40, 0) } },
			{ t = 0.3, pose = { RightShoulder = V(100, 0, 0), RightElbow = V(10, 0, 0), RightWrist = V(-90, 0, 0), Waist = V(-16, 6, 0), Neck = V(-8, 0, 0) }, aim = 1 },
			{ t = 0.46, pose = { RightShoulder = V(90, 0, -10), RightElbow = V(40, 0, 0), RightWrist = V(0, -30, 0), Waist = V(-14, 6, 0), Neck = V(0, 0, 0) }, aim = 0.5 },
			{ t = 0.76, pose = { RightShoulder = V(55, 0, 25), RightElbow = V(20, 0, 0), RightWrist = V(45, 30, 0), Waist = V(-2, 0, 0), Neck = V(8, 0, 0) } },
			{ t = 1, pose = { RightShoulder = V(20, 0, 10), RightElbow = V(60, 0, 0), RightWrist = V(-20, -40, 0) } },
		},
	},
	Kadai = {
		-- Both shoulders move by the same pitch and the elbows stay put, so the left hand stays on
		-- the rim: wind up, sweep through the pile, then lift and tip the pan toward the mouth.
		duration = 0.7, minDuration = 0.4, impact = 0.5, load = { 0.52, 0.86 }, trail = { 0.22, 0.56 },
		hold = { RightShoulder = V(90, 0, 15), RightElbow = V(0, 0, 0), LeftShoulder = V(70, 0, 0), LeftElbow = V(50, 0, 0) },
		keys = {
			{ t = 0, pose = { RightShoulder = V(90, 0, 15), RightElbow = V(0, 0, 0), LeftShoulder = V(70, 0, 0), LeftElbow = V(50, 0, 0) } },
			{ t = 0.26, pose = { Waist = V(-4, -38, 0), RightShoulder = V(75, 0, 15), RightElbow = V(0, 0, 0), LeftShoulder = V(55, 0, 0), LeftElbow = V(50, 0, 0) }, aim = 0.6 },
			{ t = 0.5, pose = { Waist = V(-14, 36, 0), RightShoulder = V(70, 0, 15), RightElbow = V(0, 0, 0), LeftShoulder = V(50, 0, 0), LeftElbow = V(50, 0, 0), Neck = V(-6, 0, 0) }, aim = 1 },
			{ t = 0.74, pose = { Waist = V(12, 0, 0), RightShoulder = V(130, 0, 15), RightElbow = V(0, 0, 0), LeftShoulder = V(110, 0, 0), LeftElbow = V(50, 0, 0), Neck = V(22, 0, 0) } },
			{ t = 1, pose = { RightShoulder = V(90, 0, 15), RightElbow = V(0, 0, 0), LeftShoulder = V(70, 0, 0), LeftElbow = V(50, 0, 0) } },
		},
	},
	Anda = {
		duration = 0.8, minDuration = 0.5, impact = 0.5, load = { 0.56, 0.92 },
		-- Arms mirror each other with the same sideways angle throughout, so the pot stays between
		-- both hands: heave it up to the face (overhead would cover the head; the arms are too short),
		-- slam, hold it in the pile, pull it back to the chest.
		hold = { RightShoulder = V(70, 0, 3), RightElbow = V(15, 0, 0), LeftShoulder = V(70, 0, -3), LeftElbow = V(15, 0, 0) },
		keys = {
			{ t = 0, pose = { RightShoulder = V(70, 0, 3), RightElbow = V(15, 0, 0), LeftShoulder = V(70, 0, -3), LeftElbow = V(15, 0, 0) } },
			{ t = 0.3, pose = { RightShoulder = V(110, 0, 3), RightElbow = V(0, 0, 0), LeftShoulder = V(110, 0, -3), LeftElbow = V(0, 0, 0), Waist = V(16, 0, 0), Neck = V(14, 0, 0) } },
			{ t = 0.5, pose = { RightShoulder = V(92, 0, 3), RightElbow = V(8, 0, 0), LeftShoulder = V(92, 0, -3), LeftElbow = V(8, 0, 0), Waist = V(-32, 0, 0), Neck = V(-12, 0, 0) }, aim = 1 },
			{ t = 0.62, pose = { RightShoulder = V(88, 0, 3), RightElbow = V(10, 0, 0), LeftShoulder = V(88, 0, -3), LeftElbow = V(10, 0, 0), Waist = V(-28, 0, 0), Neck = V(-10, 0, 0) }, aim = 1 },
			{ t = 0.82, pose = { RightShoulder = V(72, 0, 3), RightElbow = V(15, 0, 0), LeftShoulder = V(72, 0, -3), LeftElbow = V(15, 0, 0), Waist = V(-6, 0, 0) } },
			{ t = 1, pose = { RightShoulder = V(70, 0, 3), RightElbow = V(15, 0, 0), LeftShoulder = V(70, 0, -3), LeftElbow = V(15, 0, 0) } },
		},
	},
	Cooker = {
		duration = 1.2, minDuration = 1.0, impact = 0.55, shake = { 0.06, 0.52 },
		hold = { RightShoulder = V(35, 0, -5), RightElbow = V(55, 0, 0), LeftShoulder = V(30, 0, 22), LeftElbow = V(70, 0, 0) },
		keys = {
			{ t = 0, pose = { RightShoulder = V(35, 0, -5), RightElbow = V(55, 0, 0), LeftShoulder = V(30, 0, 22), LeftElbow = V(70, 0, 0) } },
			{ t = 0.15, pose = { RightShoulder = V(84, 0, -5), RightElbow = V(6, 0, 0), LeftShoulder = V(80, 0, 16), LeftElbow = V(22, 0, 0), Waist = V(-6, 0, 0) }, aim = 1 },
			{ t = 0.52, pose = { RightShoulder = V(84, 0, -5), RightElbow = V(6, 0, 0), LeftShoulder = V(80, 0, 16), LeftElbow = V(22, 0, 0), Waist = V(-8, 0, 0) }, aim = 1 },
			{ t = 0.6, pose = { RightShoulder = V(128, 0, -5), RightElbow = V(30, 0, 0), LeftShoulder = V(118, 0, 16), LeftElbow = V(40, 0, 0), Waist = V(18, 0, 0), Neck = V(18, 0, 0) } },
			{ t = 0.82, pose = { RightShoulder = V(70, 0, -5), RightElbow = V(30, 0, 0), LeftShoulder = V(60, 0, 18), LeftElbow = V(50, 0, 0), Waist = V(4, 0, 0) } },
			{ t = 1, pose = { RightShoulder = V(35, 0, -5), RightElbow = V(55, 0, 0), LeftShoulder = V(30, 0, 22), LeftElbow = V(70, 0, 0) } },
		},
	},
}

local ARM_JOINTS = { "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder", "LeftElbow", "LeftWrist" }
local BODY_JOINTS = { "Waist", "Neck" } -- added on top of the Animator's pose, not replacing it
local MIRROR: { [string]: string } = {
	RightShoulder = "LeftShoulder", RightElbow = "LeftElbow", RightWrist = "LeftWrist",
	LeftShoulder = "RightShoulder", LeftElbow = "RightElbow", LeftWrist = "RightWrist",
	Waist = "Waist", Neck = "Neck",
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function toCF(v: Vector3): CFrame
	return CFrame.Angles(math.rad(v.X), math.rad(v.Y), math.rad(v.Z))
end

-- Pose of a joint at fraction t, plus that key segment's aim weight.
local function sample(anim: Anim, joint: string, t: number): (Vector3, number)
	local keys = anim.keys
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b.t or i == #keys - 1 then
			local u = smooth((t - a.t) / math.max(1e-3, b.t - a.t))
			local va = a.pose[joint] or Vector3.zero
			local vb = b.pose[joint] or Vector3.zero
			local aim = (a.aim or 0) + ((b.aim or 0) - (a.aim or 0)) * u
			return va:Lerp(vb, u), aim
		end
	end
	return Vector3.zero, 0
end

----------------------------------------------------------------------------------------------
-- Characters
----------------------------------------------------------------------------------------------

type Swing = { tool: string, start: number, duration: number, mirror: boolean, aimYaw: number, aimPitch: number }

type Rig = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	motors: { [string]: any }, -- Motor6D or AnimationConstraint (newer avatars): both have Transform
	r15: boolean,
	tool: string,
	visual: Visual?,
	hold: number, -- 0..1 blend into the tool's carrying pose
	swings: { Swing }, -- active swings (two for alternating hands)
	nextMirror: boolean,
}

local rigs: { [Player]: Rig } = {}
local connections: { RBXScriptConnection } = {}

local function destroyVisual(rig: Rig)
	if rig.visual then
		rig.visual.model:Destroy()
		rig.visual = nil
	end
end

local function refreshTool(rig: Rig)
	local tool = (rig.player:GetAttribute("EquippedTool") or "Hand") :: string
	rig.tool = tool
	destroyVisual(rig)
	rig.hold = 0
	local hand = rig.character:FindFirstChild("RightHand") or rig.character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") and TOOL_DEFS[tool] then
		local visual = buildTool(tool, hand)
		if visual then
			visual.model.Parent = rig.character
			rig.visual = visual
		end
	end
end

local function trackCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root or character.Parent == nil then
		return
	end
	local r15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local motors: { [string]: any } = {}
	if r15 then
		for _, name in { "UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand" } do
			character:WaitForChild(name, 10)
		end
		for _, d in character:GetDescendants() do
			if d:IsA("Motor6D") or d:IsA("AnimationConstraint") then
				motors[d.Name] = d
			end
		end
	end
	local rig: Rig = {
		player = player, character = character, humanoid = humanoid, root = root, motors = motors, r15 = r15,
		tool = "Hand", visual = nil, hold = 0, swings = {}, nextMirror = false,
	}
	rigs[player] = rig
	refreshTool(rig)
end

local function trackPlayer(player: Player)
	table.insert(connections, player.CharacterAdded:Connect(function(character)
		trackCharacter(player, character)
	end))
	table.insert(connections, player:GetAttributeChangedSignal("EquippedTool"):Connect(function()
		local rig = rigs[player]
		if rig and rig.character.Parent then
			refreshTool(rig)
		end
	end))
	if player.Character then
		task.spawn(trackCharacter, player, player.Character)
	end
end

local function startSwing(rig: Rig, tool: string, target: Vector3?, duration: number?)
	local anim = ANIMS[tool]
	if not anim then
		return
	end
	local now = os.clock()
	local mirror = false
	if anim.alternate then
		mirror = rig.nextMirror
		rig.nextMirror = not rig.nextMirror
	end
	local yaw, pitch = 0, 0
	if target then
		local dir = rig.root.CFrame:VectorToObjectSpace(target - rig.root.Position)
		if dir.Magnitude > 1e-3 then
			dir = dir.Unit
			yaw = math.deg(math.atan2(-dir.X, -dir.Z))
			pitch = math.deg(math.asin(math.clamp(dir.Y, -1, 1)))
		end
	end
	local swing: Swing = {
		tool = tool, start = now, duration = math.clamp(duration or anim.duration, anim.minDuration, anim.duration),
		mirror = mirror, aimYaw = math.clamp(yaw, -40, 40), aimPitch = math.clamp(pitch, -55, 35),
	}
	-- One swing per hand: a new swing on the same side replaces the old one.
	for i = #rig.swings, 1, -1 do
		if rig.swings[i].mirror == mirror then
			table.remove(rig.swings, i)
		end
	end
	table.insert(rig.swings, swing)
end

----------------------------------------------------------------------------------------------
-- Per-frame posing
----------------------------------------------------------------------------------------------

local function envelope(t: number): number
	return smooth(t / 0.12) * (1 - smooth((t - 0.86) / 0.14))
end

local function poseRig(rig: Rig, dt: number)
	if rig.humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	local anim = ANIMS[rig.tool]
	local hold = anim and anim.hold
	rig.hold = math.min(1, rig.hold + dt * 5)

	-- Per joint: target angles from the hold pose and each active swing.
	local armTarget: { [string]: CFrame } = {}
	local armWeight: { [string]: number } = {}
	local bodyAdd: { [string]: CFrame } = {}
	if hold then
		for joint, v in hold do
			armTarget[joint] = toCF(v)
			armWeight[joint] = rig.hold * 0.9
		end
	end
	local loadOn, shakeOn, trailOn = false, false, false
	for i = #rig.swings, 1, -1 do
		local s = rig.swings[i]
		local t = (now - s.start) / s.duration
		if IS_STUDIO then
			-- Studio-only: workspace attribute DebugToolFreeze (0..1) pins every swing at that phase,
			-- for screenshots of a single frame.
			local freeze = workspace:GetAttribute("DebugToolFreeze")
			if type(freeze) == "number" then
				t = math.clamp(freeze, 0, 0.999)
			end
		end
		local a = ANIMS[s.tool]
		if t >= 1 or not a then
			table.remove(rig.swings, i)
			continue
		end
		local e = envelope(t)
		local joints = {}
		for _, key in a.keys do
			for joint in key.pose do
				joints[joint] = true
			end
		end
		for joint in joints do
			local v, aim = sample(a, joint, t)
			if IS_STUDIO then
				-- Studio-only: workspace attribute DebugPose<Joint> (Vector3, degrees) overrides a joint, for tuning.
				local o = workspace:GetAttribute("DebugPose" .. joint)
				if typeof(o) == "Vector3" then
					v, aim = o, 0
				end
			end
			if aim > 0 then
				if joint == "RightShoulder" or joint == "LeftShoulder" then
					v += Vector3.new(s.aimPitch * aim, 0, 0)
				elseif joint == "Waist" then
					v += Vector3.new(0, s.aimYaw * aim * 0.7, 0)
				end
			end
			local name = joint
			if s.mirror then
				name = MIRROR[joint]
				v = Vector3.new(v.X, -v.Y, -v.Z)
			end
			if name == "Waist" or name == "Neck" then
				local prev = bodyAdd[name] or CFrame.identity
				bodyAdd[name] = prev * CFrame.identity:Lerp(toCF(v), e)
			else
				local base = armTarget[name]
				local cf = toCF(v)
				armTarget[name] = if base then base:Lerp(cf, e) else cf
				armWeight[name] = math.max(if base then armWeight[name] else 0, e * 0.95)
				if base then
					armWeight[name] = math.max(armWeight[name], 0.9)
				end
			end
		end
		if a.load and t >= a.load[1] and t <= a.load[2] then
			loadOn = true
		end
		if a.shake and t >= a.shake[1] and t <= a.shake[2] then
			shakeOn = true
		end
		if a.trail and t >= a.trail[1] and t <= a.trail[2] then
			trailOn = true
		end
	end
	if shakeOn then
		local j = math.sin(now * 150) * 7
		local w = armTarget.RightWrist or CFrame.identity
		armTarget.RightWrist = w * CFrame.Angles(math.rad(j), 0, math.rad(j * 0.5))
		armWeight.RightWrist = math.max(armWeight.RightWrist or 0, 0.9)
	end

	-- Apply on top of what the Animator set this frame.
	if rig.r15 then
		for _, joint in ARM_JOINTS do
			local target = armTarget[joint]
			local motor = rig.motors[joint]
			if target and motor then
				motor.Transform = motor.Transform:Lerp(target, armWeight[joint] or 0)
			end
		end
		for _, joint in BODY_JOINTS do
			local add = bodyAdd[joint]
			local motor = rig.motors[joint]
			if add and motor then
				motor.Transform = motor.Transform * add
			end
		end
	end

	local visual = rig.visual
	if visual then
		if visual.load then
			visual.load.Transparency = if loadOn then 0 else 1
		end
		if visual.steam then
			visual.steam.Rate = if shakeOn then 18 else 0
		end
		if visual.trail then
			visual.trail.Enabled = trailOn
		end
	end
end

----------------------------------------------------------------------------------------------
-- Public
----------------------------------------------------------------------------------------------

local lastLocalSwing: { start: number, duration: number, impact: number }? = nil

-- The local player clicked: animate at once (InputController, before the server answers).
function ToolVisuals.playLocal(toolId: string, target: Vector3, cooldown: number)
	local rig = rigs[localPlayer]
	local anim = ANIMS[toolId]
	if not rig or not anim then
		return
	end
	-- Alternating hands each get two cooldowns; other tools fit one.
	local duration = if anim.alternate then cooldown * 2 else cooldown
	startSwing(rig, toolId, target, duration)
	local s = rig.swings[#rig.swings]
	lastLocalSwing = { start = s.start, duration = s.duration, impact = anim.impact }
end

-- Seconds until the local player's latest swing reaches the pongal (FxController holds the bite
-- burst until then, so crumbs fly when the tool hits, not when the click went out).
function ToolVisuals.impactDelay(): number
	local s = lastLocalSwing
	if not s then
		return 0
	end
	return math.clamp(s.start + s.duration * s.impact - os.clock(), 0, 0.4)
end

-- Steam burst from the cooker's whistle at the blast.
local function cookerBlast(rig: Rig)
	local visual = rig.visual
	if visual and visual.steam then
		task.delay(ANIMS.Cooker.duration * ANIMS.Cooker.impact * 0.95, function()
			if visual.steam and visual.steam.Parent then
				visual.steam:Emit(40)
			end
		end)
	end
end

function ToolVisuals.init()
	for _, p in Players:GetPlayers() do
		trackPlayer(p)
	end
	table.insert(connections, Players.PlayerAdded:Connect(trackPlayer))
	table.insert(connections, Players.PlayerRemoving:Connect(function(p)
		local rig = rigs[p]
		if rig then
			destroyVisual(rig)
		end
		rigs[p] = nil
	end))
	-- Other players' swings, relayed by the server.
	table.insert(connections, Net.get("ToolSwing").OnClientEvent:Connect(function(player: Player, toolId: string, x: number, y: number, z: number)
		local rig = rigs[player]
		if rig and type(toolId) == "string" then
			startSwing(rig, toolId, Vector3.new(x, y, z), nil)
			if toolId == "Cooker" then
				cookerBlast(rig)
			end
		end
	end))
	table.insert(connections, RunService.PreSimulation:Connect(function(dt)
		for _, rig in rigs do
			if rig.character.Parent then
				poseRig(rig, dt)
			end
		end
	end))
	-- Load the uploaded meshes, then rebuild everyone's tools with them.
	task.spawn(function()
		local any = false
		for name, def in TOOL_DEFS do
			if def.mesh ~= "" then
				local ok, part = pcall(function()
					return AssetService:CreateMeshPartAsync(Content.fromUri(def.mesh), {
						CollisionFidelity = Enum.CollisionFidelity.Box,
						RenderFidelity = Enum.RenderFidelity.Precise,
					})
				end)
				if ok and part then
					templates[name] = part
					any = true
				else
					warn("[ToolVisuals] tool mesh failed, using a stand-in shape:", name, part)
				end
			end
		end
		if any then
			for _, rig in rigs do
				if rig.character.Parent then
					refreshTool(rig)
				end
			end
		end
	end)
end

function ToolVisuals.onLocalCooker()
	local rig = rigs[localPlayer]
	if rig then
		cookerBlast(rig)
	end
end

function ToolVisuals.destroy()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for _, rig in rigs do
		destroyVisual(rig)
	end
	table.clear(rigs)
end

return ToolVisuals
