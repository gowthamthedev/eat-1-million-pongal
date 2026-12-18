--!strict
-- PC mouse lock (Claude). By default the mouse is locked to the screen centre and a crosshair
-- shows where you aim; moving the mouse turns the camera and your character faces where you look.
-- Ctrl toggles a free cursor (for menus, the HUD, or just looking around). The lock also lets go
-- on its own while a menu is open, the Roblox menu is open, or the window loses focus.
-- Roblox's own shift lock is off (StarterPlayer.EnableMouseLockOption in default.project.json):
-- Shift is sprint here, and the two locks fought over the mouse and camera offset.
-- Touch-only devices never lock.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MouseLock = {}

local SHOULDER_OFFSET = Vector3.new(1.75, 0, 0) -- like Roblox shift lock, so you aim past your own head
local localPlayer = Players.LocalPlayer

local wantLocked = true -- the player's choice, flipped by Ctrl
local active = false -- what is applied this frame
local windowFocused = true
local isBlockedFn: (() -> boolean)? = nil
local crosshair: Frame? = nil
local connections: { RBXScriptConnection } = {}
local hadControl = false -- whether we changed the humanoid, so we only restore what we touched

local function isPcMouse(): boolean
	return UserInputService.MouseEnabled
end

local function getHumanoid(): (Humanoid?, BasePart?)
	local character = localPlayer.Character
	if not character then
		return nil, nil
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if hum and root and root:IsA("BasePart") then
		return hum, root
	end
	return nil, nil
end

local function buildCrosshair()
	local gui = Instance.new("ScreenGui")
	gui.Name = "PongalCrosshair"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	-- A small turmeric ring with a dot, outlined so it reads on both the pale pile and dark walls.
	-- Everything is Interactable = false so it never counts as "clicking the HUD".
	local root = Instance.new("Frame")
	root.Name = "Crosshair"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(22, 22)
	root.BackgroundTransparency = 1
	root.Interactable = false
	root.Visible = false
	root.Parent = gui

	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(1, 1)
	ring.BackgroundTransparency = 1
	ring.Interactable = false
	ring.Parent = root
	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(0.5, 0)
	ringCorner.Parent = ring
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Color = Color3.fromRGB(255, 196, 40)
	ringStroke.Thickness = 2.5
	ringStroke.Parent = ring

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(5, 5)
	dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	dot.BorderSizePixel = 0
	dot.Interactable = false
	dot.Parent = root
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(0.5, 0)
	dotCorner.Parent = dot
	local dotStroke = Instance.new("UIStroke")
	dotStroke.Color = Color3.fromRGB(70, 40, 20)
	dotStroke.Thickness = 1
	dotStroke.Parent = dot

	crosshair = root
end

local function releaseHumanoid()
	if not hadControl then
		return
	end
	hadControl = false
	local hum = getHumanoid()
	if hum then
		hum.AutoRotate = true
		hum.CameraOffset = Vector3.zero
	end
end

-- Runs after the default camera scripts each frame, so our MouseBehavior wins.
local function update()
	local blocked = (isBlockedFn ~= nil and isBlockedFn()) or GuiService.MenuIsOpen or not windowFocused
	active = isPcMouse() and wantLocked and not blocked

	if active then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	elseif isPcMouse() then
		-- In first person the camera module would keep the mouse locked; a free cursor must win.
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
	if crosshair then
		crosshair.Visible = active
		local gui = crosshair.Parent :: Instance
		-- Readable state for playtests and bug reports.
		gui:SetAttribute("WantLocked", wantLocked)
		gui:SetAttribute("WindowFocused", windowFocused)
		gui:SetAttribute("Blocked", blocked)
	end

	local hum, root = getHumanoid()
	local camera = workspace.CurrentCamera
	if active and hum and root and camera and hum.Health > 0 and not hum.Sit then
		-- Face where the camera looks (yaw only) and shift the camera over the right shoulder.
		hadControl = true
		hum.AutoRotate = false
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 1e-3 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
		end
		local firstPerson = (camera.Focus.Position - camera.CFrame.Position).Magnitude < 1.5
		hum.CameraOffset = if firstPerson then Vector3.zero else SHOULDER_OFFSET
	else
		releaseHumanoid()
	end
end

function MouseLock.isLocked(): boolean
	return active
end

function MouseLock.toggle(): boolean
	wantLocked = not wantLocked
	return wantLocked
end

-- fn returns true while a menu is open and the cursor must be free.
function MouseLock.init(isBlocked: (() -> boolean)?)
	isBlockedFn = isBlocked
	buildCrosshair()

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		-- Any input reaching the game means its window has focus, even if WindowFocused was missed
		-- (seen in Studio on macOS: the lock stayed off after clicking back into the game).
		windowFocused = true
		if gameProcessed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl then
			MouseLock.toggle()
		end
	end))
	table.insert(connections, UserInputService.WindowFocusReleased:Connect(function()
		windowFocused = false
	end))
	table.insert(connections, UserInputService.WindowFocused:Connect(function()
		windowFocused = true
	end))
	table.insert(connections, localPlayer.CharacterAdded:Connect(function()
		hadControl = false
	end))

	RunService:BindToRenderStep("PongalMouseLock", Enum.RenderPriority.Camera.Value + 2, update)
end

function MouseLock.destroy()
	RunService:UnbindFromRenderStep("PongalMouseLock")
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	releaseHumanoid()
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	if crosshair and crosshair.Parent then
		(crosshair.Parent :: Instance):Destroy()
	end
end

return MouseLock
