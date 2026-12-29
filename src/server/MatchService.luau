local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Shop = require(Shared.Shop)
local Rewards = require(script.Parent.Rewards)

local MatchService = {}
local announce
local completeEvent
local matches
local vaultPrompt
local runEaten = 0
local floors = 1
local runStart = 0
local state = "Resetting"
local resetToken = 0
local connections = {}
local riding = setmetatable({}, {__mode = "k"}) -- players mid lift ride

local function getMap()
	return assert(workspace:FindFirstChild("Map"), "MapBuilder must create workspace.Map")
end

local function setState(value)
	state = value
	ReplicatedStorage:SetAttribute("RunState", value)
end

function MatchService.isPlaying()
	return state == "Playing"
end

local function addEaten(amount)
	local previous = runEaten
	runEaten += amount
	ReplicatedStorage:SetAttribute("RunEaten", runEaten)
	if previous < Config.GOAL and runEaten >= Config.GOAL then
		vaultPrompt.Enabled = true
		announce:FireAllClients("VaultReady", {})
	end
end

-- The storey players are on now: the lowest open one.
local function activeStorey()
	return Config.STOREYS - floors
end

local function publishFloorProgress()
	local fraction = matches.pile.storeyEatenFraction(activeStorey())
	-- Shown as "how finished is this floor", where FLOOR_CLEAR_FRACTION counts as 100%.
	local shown = math.clamp(math.floor(fraction / Config.FLOOR_CLEAR_FRACTION * 100), 0, 100)
	if ReplicatedStorage:GetAttribute("FloorProgress") ~= shown then
		ReplicatedStorage:SetAttribute("FloorProgress", shown)
		matches.mapBuilder.setFloorProgress(activeStorey(), shown)
	end
end

function MatchService.progress(amount)
	if not MatchService.isPlaying() then
		return
	end
	if amount > 0 then
		addEaten(amount)
	end
	local uncovered, swept = matches.pile.getFloorsUncovered()
	if swept > 0 then
		-- A finished floor's last crumbs still count, so the run can reach the goal.
		addEaten(swept * matches.pile.perCell)
	end
	for floor = floors + 1, uncovered do
		announce:FireAllClients("FloorUncovered", {floor = floor})
		Rewards.awardAll("Floor" .. floor)
	end
	if uncovered > floors then
		floors = uncovered
		ReplicatedStorage:SetAttribute("FloorsUncovered", floors)
		matches.mapBuilder.setFloorsOpen(floors)
		local spawnLocation = getMap().SpawnLocation
		for _, player in Players:GetPlayers() do
			player.RespawnLocation = spawnLocation
		end
	end
	publishFloorProgress()
end

local function promptPosition(prompt)
	local parent = prompt.Parent
	if parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("BasePart") then
		return parent.Position
	end
	return parent:GetPivot().Position
end

local function canInteract(player, prompt)
	if not prompt.Enabled or not MatchService.isPlaying() then
		return false
	end
	local root, head = matches.playerState.characterParts(player)
	if not root then
		return false
	end
	local position = promptPosition(prompt)
	local distance = math.min((root.Position - position).Magnitude, (head.Position - position).Magnitude)
	return distance <= prompt.MaxActivationDistance
end

local function resetCounters()
	runStart = workspace:GetServerTimeNow()
	runEaten, floors = 0, 1
	ReplicatedStorage:SetAttribute("RunStart", runStart)
	ReplicatedStorage:SetAttribute("RunEaten", runEaten)
	ReplicatedStorage:SetAttribute("FloorsUncovered", floors)
	ReplicatedStorage:SetAttribute("FloorProgress", 0)
	matches.mapBuilder.setFloorsOpen(floors)
end

local function findPrompt(model, name)
	local prompt = model:FindFirstChild(name, true)
	assert(prompt and prompt:IsA("ProximityPrompt"), "MapBuilder is missing " .. name)
	return prompt
end

local bindPrompts

local function reset()
	resetToken += 1
	setState("Resetting")
	matches.pile.generate()
	matches.mapBuilder.onReset()
	Rewards.onMapReset()
	bindPrompts()
	resetCounters()
	local spawnLocation = getMap().SpawnLocation
	for _, player in Players:GetPlayers() do
		matches.playerState.reset(player)
		player.RespawnLocation = spawnLocation
		local root, _, character = matches.playerState.characterParts(player)
		if root then
			character:PivotTo(spawnLocation.CFrame + Vector3.new(0, spawnLocation.Size.Y / 2 + 4, 0))
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
	matches.pile.sendSnapshot()
	setState("Playing")
end

local function finish(player)
	resetToken += 1
	local myToken = resetToken
	setState("Complete")
	vaultPrompt.Enabled = false
	local elapsed = workspace:GetServerTimeNow() - runStart
	announce:FireAllClients("PongaloPongal", {name = player.DisplayName})
	for _, participant in Players:GetPlayers() do
		if matches.playerState.get(participant) then
			local reward = if participant == player or participant:GetAttribute("Eaten") > 0 then Config.VAULT_THANGA_BONUS else 0
			if reward > 0 then
				Rewards.award(participant, "Pongalo")
				if elapsed < Shop.SPEED_RUN_SECONDS then
					Rewards.award(participant, "SpeedRun")
				end
			end
			local newBest = reward > 0 and matches.playerState.rewardRun(participant, elapsed, reward)
			completeEvent:FireClient(participant, {
				time = elapsed, eaten = runEaten, thanga = reward, newBest = newBest,
			})
		end
	end
	task.delay(Config.RESET_DELAY, function()
		if resetToken == myToken and state == "Complete" then
			reset()
		end
	end)
end

-- Sell the belly to the doctor. auto = the Auto-Sell pass did it (no clinic walk).
function MatchService.deposit(player, auto)
	local belly = player:GetAttribute("Vayiru")
	if not MatchService.isPlaying() or belly <= 0 then
		return false
	end
	local mult = player:GetAttribute("CashMult")
	if player:GetAttribute("Pass_DoubleRupees") then
		mult *= Shop.DOUBLE_RUPEES_MULT
	end
	local rupees = math.floor(belly * mult)
	local sugar = Config.sugarReading(belly, player:GetAttribute("VayiruMax"))
	player:SetAttribute("Vayiru", 0)
	player:SetAttribute("Rupees", player:GetAttribute("Rupees") + rupees)
	announce:FireClient(player, "Deposit", {rupees = rupees, pongal = belly, sugar = sugar, auto = auto or nil})
	Rewards.award(player, "FirstSale")
	return true
end

function MatchService.resetRun()
	if state == "Resetting" then
		return false
	end
	reset()
	return true
end

function MatchService.forceFinish(player)
	if not MatchService.isPlaying() or not player then
		return false
	end
	if runEaten < Config.GOAL then
		addEaten(Config.GOAL - runEaten)
	end
	finish(player)
	return true
end

function MatchService.unlockVault()
	if not MatchService.isPlaying() then
		return false
	end
	if runEaten < Config.GOAL then
		addEaten(Config.GOAL - runEaten)
	else
		vaultPrompt.Enabled = true
		announce:FireAllClients("VaultReady", {})
	end
	return true
end

function MatchService.clearActiveFloor(fraction)
	if not MatchService.isPlaying() then
		return false
	end
	local eaten = matches.pile.debugEatStorey(activeStorey(), fraction or Config.FLOOR_CLEAR_FRACTION)
	MatchService.progress(eaten * matches.pile.perCell)
	return true
end

function MatchService.unlockAllFloors()
	if not MatchService.isPlaying() then
		return false
	end
	for storey = activeStorey(), 1, -1 do
		local eaten = matches.pile.debugEatStorey(storey, Config.FLOOR_CLEAR_FRACTION)
		MatchService.progress(eaten * matches.pile.perCell)
	end
	return true
end

bindPrompts = function()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)

	local map = getMap()
	for storey = 0, Config.STOREYS - 1 do
		local prompt = findPrompt(map["Storey" .. storey].Clinic, "DepositPrompt")
		table.insert(connections, prompt.Triggered:Connect(function(player)
			if not matches.playerState.allow(player, "Deposit", 2, 2) or not canInteract(player, prompt) then
				return
			end
			MatchService.deposit(player, false)
		end))
	end

	-- Lifts: walking into an open lift takes you down to the next floor.
	for storey = 1, Config.STOREYS - 1 do
		local lift = map["Storey" .. storey]:FindFirstChild("Lift")
		local trigger = lift and lift:FindFirstChild("RideTrigger")
		if trigger and trigger:IsA("BasePart") then
			table.insert(connections, trigger.Touched:Connect(function(hit)
				local character = hit.Parent
				local player = character and Players:GetPlayerFromCharacter(character)
				if not player or riding[player] or not MatchService.isPlaying() then
					return
				end
				-- Open only once this storey is finished (it is open when the floor below is).
				if activeStorey() >= storey then
					return
				end
				riding[player] = true
				announce:FireClient(player, "LiftRide", {floor = Config.STOREYS - storey + 1})
				task.delay(Config.LIFT_RIDE_SECONDS, function()
					local root = character:FindFirstChild("HumanoidRootPart")
					if root and character.Parent then
						character:PivotTo(matches.mapBuilder.liftExit(storey - 1))
						root.AssemblyLinearVelocity = Vector3.zero
					end
					task.wait(0.6)
					riding[player] = nil
				end)
			end))
		end
	end

	local prompt = findPrompt(map.Vault, "VaultPrompt")
	vaultPrompt = prompt
	prompt.Enabled = false
	local started = setmetatable({}, {__mode = "k"})
	table.insert(connections, prompt.PromptButtonHoldBegan:Connect(function(player)
		started[player] = nil
		if matches.playerState.allow(player, "VaultHold", 2, 2) and canInteract(player, prompt) then
			started[player] = {time = workspace:GetServerTimeNow(), character = player.Character}
		end
	end))
	-- Note: Roblox fires PromptButtonHoldEnded BEFORE Triggered when a hold completes (verified in a
	-- Studio playtest), so the hold record must survive HoldEnded. Triggered consumes it instead,
	-- and HoldBegan replaces it on the next attempt.
	table.insert(connections, prompt.Triggered:Connect(function(player)
		if runEaten < Config.GOAL or not matches.playerState.allow(player, "Vault", 2, 2) or not canInteract(player, prompt) then
			return
		end
		if prompt.HoldDuration > 0 then
			local hold = started[player]
			if not hold or hold.character ~= player.Character
				or workspace:GetServerTimeNow() - hold.time < prompt.HoldDuration - 0.15
			then
				return
			end
			started[player] = nil
		end
		finish(player)
	end))
end

function MatchService.start(playerState, pile, mapBuilder)
	matches = {playerState = playerState, pile = pile, mapBuilder = mapBuilder}
	announce = Net.get("Announce")
	completeEvent = Net.get("RunComplete")
	ReplicatedStorage:SetAttribute("RunGoal", Config.GOAL)
	bindPrompts()
	resetCounters()
	setState("Playing")
end

return MatchService
