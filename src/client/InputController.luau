--!strict
-- Handles PC (mouse hold, 1-5 hotkeys, scroll wheel, Shift sprint, V first-person)
-- and Touch (hold non-UI to scoop, sprint toggle, hotbar taps) aiming & tool firing.
-- Owner: agy.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Grid = require(Shared:WaitForChild("Grid"))
local Net = require(Shared:WaitForChild("Net"))

local PileRenderer = require(script.Parent:WaitForChild("PileRenderer"))

local InputController = {}

local MAX_WORLD_RAY_DIST = 200
local EQUIP_COALESCE_INTERVAL = 0.08
local PENDING_RECONCILE_TIMEOUT = 1.0

local localPlayer = Players.LocalPlayer
local isHoldingMouse = false
local activeTouch: InputObject? = nil
local shiftHeld = false
local sprintToggled = false
local firstPerson = false
local nextFireTime = 0
local lastFullWarnTime = 0
local lastFiredTool = "Hand"
local lastFiredClock = 0

local pendingTool: string? = nil
local pendingToolSetAt = 0
local pendingEquipDirty = false
local lastEquipSentAt = 0
local lastEquipSentTool: string? = nil

local onToolFiredCallback: ((toolId: string, targetPos: Vector3) -> ())? = nil
local toolFiredListeners: { (toolId: string, targetPos: Vector3, cooldown: number) -> () } = {}
local onToolChangedCallback: ((toolId: string) -> ())? = nil
local onSprintChangedCallback: ((sprinting: boolean) -> ())? = nil
local onCameraModeChangedCallback: ((isFirstPerson: boolean) -> ())? = nil

local connections: { RBXScriptConnection } = {}
local isMouseLockedFn: (() -> boolean)? = nil -- set by init.client from MouseLock (Claude)
local worldRayParams = RaycastParams.new()
worldRayParams.FilterType = Enum.RaycastFilterType.Exclude
worldRayParams.IgnoreWater = true

local function refreshRayFilter()
	local excludes: { Instance } = {}
	if localPlayer.Character then
		table.insert(excludes, localPlayer.Character)
	end
	local pileFolder = workspace:FindFirstChild("PileParts")
	if pileFolder then
		table.insert(excludes, pileFolder)
	end
	-- The pile drawn as terrain (PileTerrain) and its toppings: aim uses the grid instead.
	table.insert(excludes, workspace.Terrain)
	local toppings = workspace:FindFirstChild("PileToppings")
	if toppings then
		table.insert(excludes, toppings)
	end
	local fxDebris = workspace:FindFirstChild("FxDebris")
	if fxDebris then
		table.insert(excludes, fxDebris)
	end
	local fxPopups = workspace:FindFirstChild("FxPopups")
	if fxPopups then
		table.insert(excludes, fxPopups)
	end
	worldRayParams.FilterDescendantsInstances = excludes
end

function InputController.isToolUnlocked(toolId: string): boolean
	local def = (Config.TOOLS :: any)[toolId]
	if not def then
		return false
	end
	if def.consumable then
		return (localPlayer:GetAttribute(def.consumable) or 0) > 0
	end
	if not def.unlock then
		return true
	end
	return (localPlayer:GetAttribute("Lvl_" .. def.unlock) or 0) >= 1
end

local function getReplicatedEquippedTool(): string
	local toolId = localPlayer:GetAttribute("EquippedTool")
	if type(toolId) == "string" and (Config.TOOLS :: any)[toolId] then
		return toolId
	end
	return "Hand"
end

function InputController.getEquippedTool(): string
	if pendingTool and InputController.isToolUnlocked(pendingTool) then
		if pendingEquipDirty or (os.clock() - pendingToolSetAt) <= PENDING_RECONCILE_TIMEOUT then
			return pendingTool
		end
	end
	return getReplicatedEquippedTool()
end

function InputController.getToolCooldown(toolId: string): number
	local def = (Config.TOOLS :: any)[toolId]
	if not def then
		return 0.25
	end
	local cd: number
	if type(def.cooldown) == "number" then
		cd = def.cooldown
	else
		local upg = (Config.UPGRADES :: any)[def.cooldown]
		local lvl = (localPlayer:GetAttribute("Lvl_" .. def.cooldown) or 0) :: number
		cd = if upg then (upg.values[lvl + 1] or upg.values[1]) else 0.3
	end
	local feverUntil = (localPlayer:GetAttribute("NeiFeverUntil") or 0) :: number
	if feverUntil > workspace:GetServerTimeNow() then
		cd *= Config.NEI_FEVER_COOLDOWN_MULT
	end
	return cd
end

local function flushPendingEquip(force: boolean)
	if not pendingEquipDirty or not pendingTool then
		return
	end
	if not InputController.isToolUnlocked(pendingTool) then
		pendingTool = nil
		pendingEquipDirty = false
		return
	end
	local now = os.clock()
	if not force and (now - lastEquipSentAt < EQUIP_COALESCE_INTERVAL) then
		return
	end
	pendingEquipDirty = false
	if pendingTool == lastEquipSentTool and pendingTool == getReplicatedEquippedTool() then
		return
	end
	lastEquipSentAt = now
	lastEquipSentTool = pendingTool
	Net.get("EquipTool"):FireServer(pendingTool)
end

function InputController.equipTool(toolId: string)
	if not InputController.isToolUnlocked(toolId) then
		return
	end
	pendingTool = toolId
	pendingToolSetAt = os.clock()
	pendingEquipDirty = true
	lastEquipSentTool = nil
	flushPendingEquip(true)
	if onToolChangedCallback then
		onToolChangedCallback(toolId)
	end
end

function InputController.cycleTool(delta: number)
	local unlocked: { string } = {}
	local current = InputController.getEquippedTool()
	local currentIdx = 1
	for _, toolId in Config.TOOL_ORDER do
		if InputController.isToolUnlocked(toolId) then
			table.insert(unlocked, toolId)
			if toolId == current then
				currentIdx = #unlocked
			end
		end
	end
	if #unlocked <= 1 then
		return
	end
	local nextIdx = ((currentIdx - 1 + delta) % #unlocked) + 1
	local nextTool = unlocked[nextIdx]
	pendingTool = nextTool
	pendingToolSetAt = os.clock()
	pendingEquipDirty = true
	if onToolChangedCallback then
		onToolChangedCallback(nextTool)
	end
end

function InputController.isSprinting(): boolean
	return shiftHeld or sprintToggled
end

local function applyWalkSpeed()
	local char = localPlayer.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		local adminSpeed = localPlayer:GetAttribute("AdminWalkSpeed")
		if type(adminSpeed) == "number" and adminSpeed > 0 then
			hum.WalkSpeed = adminSpeed
			return
		end
		local speed = if InputController.isSprinting() then Config.SPRINT_SPEED else Config.WALK_SPEED
		-- Sugar rush: a high blood sugar reading makes you faster.
		local eaten = (localPlayer:GetAttribute("Vayiru") or 0) :: number
		local limit = (localPlayer:GetAttribute("VayiruMax") or 0) :: number
		if limit > 0 and eaten / limit >= Config.SUGAR.RUSH_FRACTION then
			speed += Config.SUGAR.RUSH_SPEED_BONUS
		end
		hum.WalkSpeed = speed
	end
end

function InputController.setSprintToggle(enabled: boolean)
	sprintToggled = enabled
	applyWalkSpeed()
	if onSprintChangedCallback then
		onSprintChangedCallback(InputController.isSprinting())
	end
end

function InputController.toggleSprint(): boolean
	InputController.setSprintToggle(not sprintToggled)
	return sprintToggled
end

function InputController.isFirstPerson(): boolean
	return firstPerson
end

function InputController.toggleFirstPerson(): boolean
	firstPerson = not firstPerson
	localPlayer.CameraMode = if firstPerson then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
	if onCameraModeChangedCallback then
		onCameraModeChangedCallback(firstPerson)
	end
	return firstPerson
end

-- While the mouse is locked, aim through the screen centre (the crosshair) and never treat
-- clicks as HUD clicks: a locked cursor cannot be on a button.
function InputController.setMouseLockedGetter(fn: () -> boolean)
	isMouseLockedFn = fn
end

local function mouseLocked(): boolean
	return isMouseLockedFn ~= nil and isMouseLockedFn()
end

-- Extra listeners for tool use (ToolVisuals plays the swing animation).
function InputController.addToolFiredListener(fn: (toolId: string, targetPos: Vector3, cooldown: number) -> ())
	table.insert(toolFiredListeners, fn)
end

function InputController.getLastFiredTool(): (string, number)
	return lastFiredTool, lastFiredClock
end

function InputController.setCallbacks(callbacks: {
	onToolFired: ((toolId: string, targetPos: Vector3) -> ())?,
	onToolChanged: ((toolId: string) -> ())?,
	onSprintChanged: ((sprinting: boolean) -> ())?,
	onCameraModeChanged: ((isFirstPerson: boolean) -> ())?,
})
	onToolFiredCallback = callbacks.onToolFired
	onToolChangedCallback = callbacks.onToolChanged
	onSprintChangedCallback = callbacks.onSprintChanged
	onCameraModeChangedCallback = callbacks.onCameraModeChanged
end

local function getCharacterAimOrigin(): Vector3?
	local char = localPlayer.Character
	if not char then
		return nil
	end
	local head = char:FindFirstChild("Head") :: BasePart?
	if head then
		return head.Position
	end
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		return root.Position + Vector3.new(0, 1.5, 0)
	end
	return nil
end

local function intersectGridBounds(
	ox: number, oy: number, oz: number,
	dx: number, dy: number, dz: number,
	sx: number, sy: number, sz: number,
	maxCellDist: number
): (number?, number?)
	local tMin, tMax = 0, maxCellDist
	local function clipAxis(o: number, d: number, limit: number): boolean
		if math.abs(d) < 1e-8 then
			return o >= 0 and o < limit
		end
		local t0 = (0 - o) / d
		local t1 = (limit - o) / d
		if t0 > t1 then
			t0, t1 = t1, t0
		end
		tMin = math.max(tMin, t0)
		tMax = math.min(tMax, t1)
		return tMin <= tMax
	end
	if not (clipAxis(ox, dx, sx) and clipAxis(oy, dy, sy) and clipAxis(oz, dz, sz)) then
		return nil, nil
	end
	return tMin, tMax
end

local function axisEntryDist(o: number, d: number, cell: number): number
	if d > 1e-8 then
		return (cell - o) / d
	elseif d < -1e-8 then
		return (cell + 1 - o) / d
	end
	return -math.huge
end

local function computeAimTarget(screenRay: Ray): Vector3
	refreshRayFilter()
	local worldHit = workspace:Raycast(screenRay.Origin, screenRay.Direction * MAX_WORLD_RAY_DIST, worldRayParams)
	local worldDist = if worldHit then worldHit.Distance else math.huge

	local grid = PileRenderer.getGrid()
	if grid then
		local ox, oy, oz = Grid.worldToCell(Config, screenRay.Origin.X, screenRay.Origin.Y, screenRay.Origin.Z)
		local dir = screenRay.Direction
		local maxCellDist = MAX_WORLD_RAY_DIST / Config.CELL
		local tMin, tMax = intersectGridBounds(ox, oy, oz, dir.X, dir.Y, dir.Z, grid.sx, grid.sy, grid.sz, maxCellDist)
		if tMin and tMax then
			local tStart = if tMin > 0 then math.min(tMax, tMin + 1e-4) else 0
			local rx = math.clamp(ox + dir.X * tStart, 0, grid.sx - 1e-5)
			local ry = math.clamp(oy + dir.Y * tStart, 0, grid.sy - 1e-5)
			local rz = math.clamp(oz + dir.Z * tStart, 0, grid.sz - 1e-5)
			local hx, hy, hz, ht = grid:raycast(rx, ry, rz, dir.X, dir.Y, dir.Z, math.max(0, tMax - tStart))
			if hx and hy and hz and ht and grid:inBounds(hx, hy, hz) then
				local gridHitT = math.max(
					0,
					axisEntryDist(ox, dir.X, hx),
					axisEntryDist(oy, dir.Y, hy),
					axisEntryDist(oz, dir.Z, hz)
				)
				local gridHitDist = gridHitT * Config.CELL
				if gridHitDist < worldDist then
					if Grid.isEatable(ht) then
						local wx, wy, wz = Grid.cellCenter(Config, hx, hy, hz)
						return Vector3.new(wx, wy, wz)
					else
						return screenRay.Origin + dir * gridHitDist
					end
				end
			end
		end
	end

	if worldHit then
		return worldHit.Position
	end
	return screenRay.Origin + screenRay.Direction * 60
end

local function isBlockingGuiObject(obj: GuiObject): boolean
	if not obj.Visible then
		return false
	end
	if obj:IsA("GuiButton") or obj:IsA("TextBox") or obj:IsA("ScrollingFrame") then
		return true
	end
	if obj.BackgroundTransparency < 0.99 then
		return true
	end
	if obj:IsA("ImageLabel") and obj.Image ~= "" and obj.ImageTransparency < 0.99 then
		return true
	end
	return false
end

local function isPointOverBlockedHud(posX: number, posY: number): boolean
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	local objects = playerGui:GetGuiObjectsAtPosition(posX, posY)
	for _, obj in objects do
		if isBlockingGuiObject(obj) then
			return true
		end
	end
	return false
end

local function clearHeldInputs()
	isHoldingMouse = false
	activeTouch = nil
	if shiftHeld then
		shiftHeld = false
		applyWalkSpeed()
		if onSprintChangedCallback then
			onSprintChangedCallback(InputController.isSprinting())
		end
	else
		applyWalkSpeed()
	end
end

local function tryUseEquippedTool(isFreshPress: boolean)
	local runState = ReplicatedStorage:GetAttribute("RunState")
	if runState and runState ~= "Playing" then
		return
	end

	local now = os.clock()
	if now < nextFireTime then
		return
	end

	flushPendingEquip(true)
	local toolId = InputController.getEquippedTool()
	if not InputController.isToolUnlocked(toolId) then
		return
	end

	-- Avoid spamming server when Vayiru is full; let a fresh tap trigger feedback once per 1.5s
	local vayiru = (localPlayer:GetAttribute("Vayiru") or 0) :: number
	local vayiruMax = (localPlayer:GetAttribute("VayiruMax") or 0) :: number
	local perCell = math.max(1, (ReplicatedStorage:GetAttribute("PerCell") or 1) :: number)
	if vayiruMax > 0 and (vayiruMax - vayiru) < perCell then
		if not isFreshPress or (now - lastFullWarnTime < 1.5) then
			return
		end
		lastFullWarnTime = now
	end

	local camera = workspace.CurrentCamera
	local origin = getCharacterAimOrigin()
	if not camera or not origin then
		return
	end

	local screenRay: Ray
	if activeTouch then
		local pos = activeTouch.Position
		screenRay = camera:ScreenPointToRay(pos.X, pos.Y)
	elseif mouseLocked() then
		local size = camera.ViewportSize
		screenRay = camera:ViewportPointToRay(size.X / 2, size.Y / 2)
	else
		local mouseLoc = UserInputService:GetMouseLocation()
		screenRay = camera:ViewportPointToRay(mouseLoc.X, mouseLoc.Y)
	end

	local targetPos = computeAimTarget(screenRay)
	local delta = targetPos - origin
	local dir = if delta.Magnitude > 1e-4 then delta.Unit else camera.CFrame.LookVector

	local cooldown = InputController.getToolCooldown(toolId)
	nextFireTime = now + cooldown
	lastFiredTool = toolId
	lastFiredClock = now
	Net.get("UseTool"):FireServer(toolId, origin.X, origin.Y, origin.Z, dir.X, dir.Y, dir.Z)

	if onToolFiredCallback then
		onToolFiredCallback(toolId, targetPos)
	end
	for _, fn in toolFiredListeners do
		fn(toolId, targetPos, cooldown)
	end
end

local KEY_TO_INDEX: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
}

function InputController.init()
	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not mouseLocked() and isPointOverBlockedHud(input.Position.X, input.Position.Y) then
				return
			end
			isHoldingMouse = true
			tryUseEquippedTool(true)
		elseif input.UserInputType == Enum.UserInputType.Touch then
			if not activeTouch then
				if isPointOverBlockedHud(input.Position.X, input.Position.Y) then
					return
				end
				activeTouch = input
				tryUseEquippedTool(true)
			end
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			local toolIdx = KEY_TO_INDEX[input.KeyCode]
			if toolIdx then
				local toolId = Config.TOOL_ORDER[toolIdx]
				if toolId then
					InputController.equipTool(toolId)
				end
			elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
				shiftHeld = true
				applyWalkSpeed()
				if onSprintChangedCallback then
					onSprintChangedCallback(InputController.isSprinting())
				end
			elseif input.KeyCode == Enum.KeyCode.V then
				InputController.toggleFirstPerson()
			end
		end
	end))

	table.insert(connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			isHoldingMouse = false
		elseif input.UserInputType == Enum.UserInputType.Touch then
			if activeTouch == input then
				activeTouch = nil
			end
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
				shiftHeld = false
				applyWalkSpeed()
				if onSprintChangedCallback then
					onSprintChangedCallback(InputController.isSprinting())
				end
			end
		end
	end))

	table.insert(connections, UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			if input.Position.Z > 0 then
				InputController.cycleTool(-1)
			elseif input.Position.Z < 0 then
				InputController.cycleTool(1)
			end
		end
	end))

	table.insert(connections, UserInputService.WindowFocusReleased:Connect(function()
		clearHeldInputs()
	end))

	table.insert(connections, localPlayer:GetAttributeChangedSignal("EquippedTool"):Connect(function()
		local replicated = getReplicatedEquippedTool()
		lastEquipSentTool = replicated
		if pendingTool == replicated then
			pendingTool = nil
			pendingEquipDirty = false
		elseif pendingTool and not pendingEquipDirty then
			if not InputController.isToolUnlocked(pendingTool) or (os.clock() - pendingToolSetAt) > PENDING_RECONCILE_TIMEOUT then
				pendingTool = nil
			end
		end
		if onToolChangedCallback then
			onToolChangedCallback(InputController.getEquippedTool())
		end
	end))

	table.insert(connections, localPlayer:GetAttributeChangedSignal("Vayiru"):Connect(applyWalkSpeed))
	table.insert(connections, localPlayer:GetAttributeChangedSignal("AdminWalkSpeed"):Connect(applyWalkSpeed))
	table.insert(connections, localPlayer.CharacterAdded:Connect(function(char: Model)
		local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
		if hum then
			applyWalkSpeed()
		end
	end))

	applyWalkSpeed()
end

function InputController.step()
	if pendingTool and not pendingEquipDirty then
		if not InputController.isToolUnlocked(pendingTool) or (os.clock() - pendingToolSetAt) > PENDING_RECONCILE_TIMEOUT then
			pendingTool = nil
			if onToolChangedCallback then
				onToolChangedCallback(InputController.getEquippedTool())
			end
		end
	end
	flushPendingEquip(false)

	if isHoldingMouse and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		isHoldingMouse = false
	end

	if activeTouch then
		local state = activeTouch.UserInputState
		if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			activeTouch = nil
		elseif isPointOverBlockedHud(activeTouch.Position.X, activeTouch.Position.Y) then
			-- Suspend hold while finger is over a HUD element
			return
		end
	end

	if isHoldingMouse and not mouseLocked() then
		local mouseLoc = UserInputService:GetMouseLocation()
		local inset = GuiService:GetGuiInset()
		if isPointOverBlockedHud(mouseLoc.X - inset.X, mouseLoc.Y - inset.Y) then
			return
		end
	end

	if isHoldingMouse or activeTouch ~= nil then
		tryUseEquippedTool(false)
	end
end

function InputController.destroy()
	clearHeldInputs()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
end

return InputController
