--!strict
-- First-time guide: eat -> sell to Doctor Mama -> buy an upgrade. Owner: Claude.
-- Shows once per player: when it ends (or is skipped) the client fires "GuideDone" and the server
-- saves it, setting the player's "GuideDone" attribute on later joins.
-- A card above the hotbar says what to do; on the sell step a gold beam leads to the clinic on
-- the player's floor (the clinic has its own big sign); on the upgrade step Upgrades pulses.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Strings = require(Shared:WaitForChild("Strings"))
local Fonts = require(Shared:WaitForChild("Fonts"))

local Guide = {}

local GOLD = Color3.fromRGB(255, 204, 100)
local INK = Color3.fromRGB(26, 21, 44)
local WHITE = Color3.fromRGB(255, 251, 255)

local localPlayer = Players.LocalPlayer
local step = "off" -- off | eat | sell | upgrade | done
local card: Frame? = nil
local text: TextLabel? = nil
local skipBtn: TextButton? = nil
local beam: Beam? = nil
local rootAttach: Attachment? = nil
local clinicAttach: Attachment? = nil
local pulse: UIStroke? = nil
local upgradesButton: GuiObject? = nil
local getLang: () -> string = function()
	return "en"
end
local isModalOpen: () -> boolean = function()
	return false
end
local connections: { RBXScriptConnection } = {}

local function clearWorldHints()
	if beam then beam:Destroy() end
	if rootAttach then rootAttach:Destroy() end
	if clinicAttach then clinicAttach:Destroy() end
	beam, rootAttach, clinicAttach = nil, nil, nil
end

local function clearPulse()
	if pulse then
		pulse:Destroy()
		pulse = nil
	end
end

local function clinicPart(): BasePart?
	local map = workspace:FindFirstChild("Map")
	local storey = Config.STOREYS - (ReplicatedStorage:GetAttribute("FloorsUncovered") or 1)
	local model = map and map:FindFirstChild("Storey" .. storey)
	local clinic = model and model:FindFirstChild("Clinic")
	local prompt = clinic and clinic:FindFirstChild("DepositPrompt", true)
	local parent = prompt and prompt.Parent
	if parent and parent:IsA("Attachment") then
		parent = parent.Parent
	end
	return if parent and parent:IsA("BasePart") then parent else nil
end

local function showWorldHints()
	clearWorldHints()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local target = clinicPart()
	if not root or not target then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "GuideBeamFrom"
	a0.Position = Vector3.new(0, -2.6, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "GuideBeamTo"
	a1.Parent = target
	a1.WorldPosition = Vector3.new(target.Position.X, a0.WorldPosition.Y, target.Position.Z)
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Width0, b.Width1 = 1.1, 1.1
	b.FaceCamera = true
	b.LightEmission = 0.6
	b.Color = ColorSequence.new(GOLD)
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.4), NumberSequenceKeypoint.new(1, 0.25),
	})
	b.Segments = 20
	b.Parent = root
	beam, rootAttach, clinicAttach = b, a0, a1
end

local function setStep(newStep: string)
	step = newStep
	clearWorldHints()
	clearPulse()
	if not card or not text then
		return
	end
	card.Visible = newStep ~= "off"
	local lang = getLang()
	if newStep == "eat" then
		local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		text.Text = Strings.get(if touch then "Guide_EatTouch" else "Guide_Eat", lang)
	elseif newStep == "sell" then
		text.Text = Strings.get("Guide_Sell", lang)
		showWorldHints()
	elseif newStep == "upgrade" then
		text.Text = Strings.get("Guide_Upgrade", lang)
		if upgradesButton then
			local s = Instance.new("UIStroke")
			s.Name = "GuidePulse"
			s.Color = GOLD
			s.Thickness = 5
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Parent = upgradesButton
			pulse = s
		end
	elseif newStep == "done" then
		text.Text = Strings.get("Guide_Done", lang)
	end
	if skipBtn then
		skipBtn.Text = Strings.get("Guide_Skip", lang)
		skipBtn.Visible = newStep ~= "done"
	end
end

local function finish()
	if step == "off" then
		return
	end
	setStep("off")
	Net.get("GuideDone"):FireServer()
end

local function anyUpgrade(): boolean
	for _, id in Config.UPGRADE_ORDER do
		if (localPlayer:GetAttribute("Lvl_" .. id) or 0) > 0 then
			return true
		end
	end
	return false
end

-- Move forward when the player has done what the current step asks.
local function advance()
	if step == "eat" and ((localPlayer:GetAttribute("Vayiru") or 0) > 0 or (localPlayer:GetAttribute("Rupees") or 0) > 0) then
		setStep("sell")
	end
	if step == "sell" and (localPlayer:GetAttribute("Rupees") or 0) > 0 then
		setStep("upgrade")
	end
	if step == "upgrade" and anyUpgrade() then
		setStep("done")
		task.delay(6, function()
			if step == "done" then
				finish()
			end
		end)
	end
end

local function build(screenGui: ScreenGui)
	local f = Instance.new("Frame")
	f.Name = "Guide"
	f.Size = UDim2.fromOffset(520, 64)
	f.Position = UDim2.new(0.5, 0, 1, -128) -- above the controls hint and hotbar
	f.AnchorPoint = Vector2.new(0.5, 1)
	f.BackgroundColor3 = INK
	f.BackgroundTransparency = 0.08
	f.Visible = false
	f.ZIndex = 15
	f.Parent = screenGui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 14)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = GOLD
	s.Thickness = 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f

	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, -110, 1, -12)
	t.Position = UDim2.fromOffset(14, 6)
	t.BackgroundTransparency = 1
	t.FontFace = Fonts.Strong
	Fonts.fit(t, 19)
	t.TextWrapped = true
	t.TextColor3 = WHITE
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.ZIndex = 16
	t.Parent = f

	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(80, 36)
	b.Position = UDim2.new(1, -90, 0.5, 0)
	b.AnchorPoint = Vector2.new(0, 0.5)
	b.BackgroundColor3 = Color3.fromRGB(65, 51, 97)
	b.FontFace = Fonts.Strong
	Fonts.fit(b, 17)
	b.TextColor3 = WHITE
	b.ZIndex = 16
	b.Parent = f
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 8)
	bc.Parent = b
	b.Activated:Connect(finish)

	card, text, skipBtn = f, t, b
end

function Guide.init(screenGui: ScreenGui, langGetter: () -> string, upgradesBtn: GuiObject?, modalGetter: () -> boolean)
	getLang = langGetter
	isModalOpen = modalGetter
	upgradesButton = upgradesBtn
	build(screenGui)

	task.spawn(function()
		-- Give the saved "GuideDone" flag time to load, and wait for a character and a live run.
		local character = localPlayer.Character or localPlayer.CharacterAdded:Wait()
		character:WaitForChild("HumanoidRootPart", 10)
		task.wait(4)
		while ReplicatedStorage:GetAttribute("RunState") ~= "Playing" do
			task.wait(1)
		end
		if localPlayer:GetAttribute("GuideDone") then
			return
		end
		setStep("eat")
		advance()
	end)

	table.insert(connections, localPlayer.AttributeChanged:Connect(function(name: string)
		if name == "GuideDone" and localPlayer:GetAttribute("GuideDone") and step ~= "off" and step ~= "done" then
			setStep("off")
		elseif step ~= "off" then
			advance()
		end
	end))
	-- Floors change and characters respawn: re-aim the beam.
	table.insert(connections, ReplicatedStorage:GetAttributeChangedSignal("FloorsUncovered"):Connect(function()
		if step == "sell" then
			showWorldHints()
		end
	end))
	table.insert(connections, localPlayer.CharacterAdded:Connect(function(character: Model)
		character:WaitForChild("HumanoidRootPart", 10)
		if step == "sell" then
			showWorldHints()
		end
	end))
	local t0 = os.clock()
	table.insert(connections, RunService.RenderStepped:Connect(function()
		if card then
			card.Visible = step ~= "off" and not isModalOpen() -- never on top of an open window
		end
		if pulse then
			pulse.Transparency = 0.5 + 0.5 * math.sin((os.clock() - t0) * 6)
		end
		if beam then
			local glow = 0.25 + 0.15 * math.sin((os.clock() - t0) * 4)
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.15, glow), NumberSequenceKeypoint.new(1, glow),
			})
		end
	end))
end

function Guide.refreshLanguage()
	if step ~= "off" then
		setStep(step)
	end
end

function Guide.destroy()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	clearWorldHints()
	clearPulse()
end

return Guide
