--!strict
-- Server-authoritative Admin Panel service for Eat 1 Million Pongal.
-- Validates every command against AdminAuth before executing or replying.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AdminAuth = require(Shared:WaitForChild("AdminAuth"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local AdminService = {}

local MAX_LOGS = 50
local TELEPORT_OFFSET = CFrame.new(0, 0, -4)

local admins: { [Player]: boolean } = {}
local logs: { { time: number, admin: string, action: string, detail: string } } = {}
local adminSync: RemoteEvent
local announceEvent: RemoteEvent
local services: {
	playerState: any,
	match: any,
	pile: any,
	mapBuilder: any,
}

local function resolveCreatorType(): string
	if game.CreatorType == Enum.CreatorType.Group then
		return "Group"
	end
	return "User"
end

local function checkAdmin(player: Player): boolean
	if admins[player] ~= nil then
		return admins[player]
	end
	local groupId = Config.ADMINS and Config.ADMINS.groupId or 0
	if groupId == 0 and game.CreatorType == Enum.CreatorType.Group then
		groupId = game.CreatorId
	end
	local fast = AdminAuth.isAuthorized(Config.ADMINS, {
		userId = player.UserId,
		isStudio = RunService:IsStudio(),
		creatorType = resolveCreatorType(),
		creatorId = game.CreatorId,
		groupRank = 0,
	})
	admins[player] = fast
	player:SetAttribute("IsAdmin", fast)

	if not fast and groupId > 0 and player.UserId > 0 then
		task.spawn(function()
			local ok, rank = pcall(function()
				return player:GetRankInGroupAsync(groupId)
			end)
			if not ok or player.Parent ~= Players then
				return
			end
			local allowed = AdminAuth.isAuthorized(Config.ADMINS, {
				userId = player.UserId,
				isStudio = RunService:IsStudio(),
				creatorType = resolveCreatorType(),
				creatorId = game.CreatorId,
				groupRank = tonumber(rank) or 0,
			})
			admins[player] = allowed
			player:SetAttribute("IsAdmin", allowed)
			if allowed then
				adminSync:FireClient(player, "Init", { logs = logs })
			end
		end)
	end

	return fast
end

local function pushLog(admin: Player, action: string, detail: string)
	local entry = {
		time = os.time(),
		admin = admin.DisplayName,
		action = action,
		detail = detail,
	}
	table.insert(logs, entry)
	if #logs > MAX_LOGS then
		table.remove(logs, 1)
	end
	for player, allowed in admins do
		if allowed and player.Parent == Players then
			adminSync:FireClient(player, "Log", entry)
		end
	end
end

local function notifyAdmin(admin: Player, ok: boolean, message: string)
	adminSync:FireClient(admin, "Feedback", { ok = ok, message = message })
end

local function resolveTargets(admin: Player, rawTarget: any): ({ Player }, string)
	if rawTarget == "all" then
		local list = {}
		for _, p in Players:GetPlayers() do
			if services.playerState.get(p) then
				table.insert(list, p)
			end
		end
		return list, "All Players"
	end
	local uid = AdminAuth.sanitizeInt(rawTarget, -1000000, 1000000000000, admin.UserId)
	for _, p in Players:GetPlayers() do
		if p.UserId == uid then
			return { p }, p.DisplayName
		end
	end
	return { admin }, admin.DisplayName
end

local function slabTop(storey: number): number
	return Config.ORIGIN.y + (storey * Config.STOREY_HEIGHT + 1) * Config.CELL
end

local function locationCFrame(location: string): CFrame?
	local ox, oy, oz = Config.ORIGIN.x, Config.ORIGIN.y, Config.ORIGIN.z
	local gx = Config.GRID.X * Config.CELL
	local gz = Config.GRID.Z * Config.CELL
	local ww = Config.WALKWAY_WIDTH
	local activeStorey = Config.STOREYS - (ReplicatedStorage:GetAttribute("FloorsUncovered") or 1)

	if location == "storey2" then
		local pos = Vector3.new(ox - ww / 2, slabTop(2) + 3.5, oz + 20)
		return CFrame.lookAt(pos, pos + Vector3.xAxis)
	elseif location == "storey1" then
		return services.mapBuilder.liftExit(1)
	elseif location == "storey0" then
		return services.mapBuilder.liftExit(0)
	elseif location == "clinic" then
		local clinicX = ox - ww + Config.CLINIC_FROM_WALL
		local pos = Vector3.new(clinicX + 6, slabTop(activeStorey) + 3.5, oz + gz / 2)
		return CFrame.lookAt(pos, Vector3.new(clinicX, pos.Y, oz + gz / 2))
	elseif location == "vault" then
		local v = Config.VAULT
		local c = Config.CELL
		local cx = ox + ((v.x0 + v.x1 + 1) / 2) * c
		local cz = oz + ((v.z0 + v.z1 + 1) / 2) * c
		local vy = oy + (v.y1 + 1) * c + 1
		local pos = Vector3.new(cx - 10, math.max(slabTop(0) + 3.5, vy), cz)
		return CFrame.lookAt(pos, Vector3.new(cx, pos.Y, cz))
	elseif location == "courtyard" then
		local pos = Vector3.new(ox - ww - 20, oy + 4, oz + gz / 2)
		return CFrame.lookAt(pos, Vector3.new(ox, pos.Y, oz + gz / 2))
	end
	return nil
end

local function pivotPlayer(player: Player, cf: CFrame): boolean
	local root, _, character = services.playerState.characterParts(player)
	if not root or not character then
		return false
	end
	character:PivotTo(cf)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return true
end

local function applyGodmode(player: Player, enabled: boolean)
	player:SetAttribute("AdminGodmode", enabled)
	local char = player.Character
	if not char then
		return
	end
	local existing = char:FindFirstChild("AdminForceField")
	if enabled then
		if not existing then
			local ff = Instance.new("ForceField")
			ff.Name = "AdminForceField"
			ff.Visible = false
			ff.Parent = char
		end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = hum.MaxHealth
		end
	elseif existing then
		existing:Destroy()
	end
end

local function handleCommand(admin: Player, action: any, payload: any)
	if not checkAdmin(admin) then
		return
	end
	if type(action) ~= "string" or #action > 48 then
		return
	end
	local data: { [string]: any } = if type(payload) == "table" then payload else {}

	-- Match & Pile controls
	if action == "addProgress" then
		local amount = AdminAuth.sanitizeInt(data.amount, 1, 100_000_000, nil)
		if not amount then
			notifyAdmin(admin, false, "Invalid progress amount")
			return
		end
		if not services.match.isPlaying() then
			notifyAdmin(admin, false, "Run is not currently Playing")
			return
		end
		services.match.progress(amount)
		pushLog(admin, "AddProgress", "+" .. tostring(amount))
		notifyAdmin(admin, true, "Added " .. tostring(amount) .. " progress")
		return
	elseif action == "clearFloor" then
		if services.match.clearActiveFloor() then
			pushLog(admin, "ClearFloor", "Cleared active floor")
			notifyAdmin(admin, true, "Active floor cleared")
		else
			notifyAdmin(admin, false, "Run is not currently Playing")
		end
		return
	elseif action == "unlockAllFloors" then
		if services.match.unlockAllFloors() then
			pushLog(admin, "UnlockAllFloors", "Unlocked all 3 floors")
			notifyAdmin(admin, true, "All floors unlocked")
		else
			notifyAdmin(admin, false, "Run is not currently Playing")
		end
		return
	elseif action == "unlockVault" then
		if services.match.unlockVault() then
			pushLog(admin, "UnlockVault", "Vault unlocked")
			notifyAdmin(admin, true, "Vault unlocked & enabled")
		else
			notifyAdmin(admin, false, "Run is not currently Playing")
		end
		return
	elseif action == "forceFinish" then
		if services.match.forceFinish(admin) then
			pushLog(admin, "ForceFinish", "Completed run")
			notifyAdmin(admin, true, "Run completed")
		else
			notifyAdmin(admin, false, "Run is not currently Playing")
		end
		return
	elseif action == "resetRun" then
		if services.match.resetRun() then
			pushLog(admin, "ResetRun", "Pile regenerated & run reset")
			notifyAdmin(admin, true, "Run reset & pile regenerated")
		else
			notifyAdmin(admin, false, "Already resetting")
		end
		return
	elseif action == "broadcast" then
		local msg = AdminAuth.sanitizeText(data.message, 140)
		if #msg == 0 then
			notifyAdmin(admin, false, "Enter a message to broadcast")
			return
		end
		announceEvent:FireAllClients("AdminBroadcast", { msg = msg })
		pushLog(admin, "Broadcast", msg)
		notifyAdmin(admin, true, "Announcement sent")
		return
	end

	-- Player-targeted commands
	local targets, targetLabel = resolveTargets(admin, data.targetUserId)

	if action == "giveRupees" then
		local amount = AdminAuth.sanitizeInt(data.amount, -1_000_000_000, 1_000_000_000, nil)
		if not amount then
			notifyAdmin(admin, false, "Invalid Rupees amount")
			return
		end
		local mode = data.mode == "set" and "set" or "add"
		for _, p in targets do
			local cur = p:GetAttribute("Rupees") or 0
			local nextVal = if mode == "set" then math.max(0, amount) else math.max(0, cur + amount)
			p:SetAttribute("Rupees", nextVal)
		end
		pushLog(admin, "Rupees", string.format("%s (%s %d)", targetLabel, mode, amount))
		notifyAdmin(admin, true, string.format("Updated Rupees for %s", targetLabel))
	elseif action == "giveThanga" then
		local amount = AdminAuth.sanitizeInt(data.amount, -1_000_000, 1_000_000, nil)
		if not amount then
			notifyAdmin(admin, false, "Invalid Thanga Kaasu amount")
			return
		end
		local mode = data.mode == "set" and "set" or "add"
		for _, p in targets do
			if mode == "set" then
				local cur = p:GetAttribute("ThangaKaasu") or 0
				services.playerState.addThanga(p, math.max(0, amount) - cur)
			else
				services.playerState.addThanga(p, amount)
			end
		end
		pushLog(admin, "ThangaKaasu", string.format("%s (%s %d)", targetLabel, mode, amount))
		notifyAdmin(admin, true, string.format("Updated Thanga Kaasu for %s", targetLabel))
	elseif action == "giveKarumbu" then
		local amount = AdminAuth.sanitizeInt(data.amount, -100_000, 100_000, nil)
		if not amount then
			notifyAdmin(admin, false, "Invalid Karumbu amount")
			return
		end
		local mode = data.mode == "set" and "set" or "add"
		for _, p in targets do
			local cur = p:GetAttribute("Karumbu") or 0
			local nextVal = if mode == "set" then math.max(0, amount) else math.max(0, cur + amount)
			p:SetAttribute("Karumbu", nextVal)
		end
		pushLog(admin, "Karumbu", string.format("%s (%s %d)", targetLabel, mode, amount))
		notifyAdmin(admin, true, string.format("Updated Karumbu for %s", targetLabel))
	elseif action == "giveCooker" then
		local amount = AdminAuth.sanitizeInt(data.amount, -1000, 1000, nil)
		if not amount then
			notifyAdmin(admin, false, "Invalid Cooker charges")
			return
		end
		local mode = data.mode == "set" and "set" or "add"
		for _, p in targets do
			local cur = p:GetAttribute("CookerCharges") or 0
			local nextVal = if mode == "set" then math.max(0, amount) else math.max(0, cur + amount)
			p:SetAttribute("CookerCharges", nextVal)
		end
		pushLog(admin, "CookerCharges", string.format("%s (%s %d)", targetLabel, mode, amount))
		notifyAdmin(admin, true, string.format("Updated Cooker Charges for %s", targetLabel))
	elseif action == "setVayiru" then
		local mode = data.mode
		for _, p in targets do
			local maxBelly = p:GetAttribute("VayiruMax") or Config.UPGRADES.Vayiru.values[1]
			if mode == "empty" then
				p:SetAttribute("Vayiru", 0)
			elseif mode == "full" then
				p:SetAttribute("Vayiru", maxBelly)
			elseif mode == "cashin" then
				local belly = p:GetAttribute("Vayiru") or 0
				if belly > 0 then
					local mult = p:GetAttribute("CashMult") or 1
					local rupees = math.floor(belly * mult)
					local sugar = Config.sugarReading(belly, maxBelly)
					p:SetAttribute("Vayiru", 0)
					p:SetAttribute("Rupees", (p:GetAttribute("Rupees") or 0) + rupees)
					announceEvent:FireClient(p, "Deposit", { rupees = rupees, pongal = belly, sugar = sugar })
				end
			end
		end
		pushLog(admin, "Vayiru", string.format("%s (%s)", targetLabel, tostring(mode)))
		notifyAdmin(admin, true, string.format("Belly %s for %s", tostring(mode), targetLabel))
	elseif action == "neiFever" then
		local seconds = AdminAuth.sanitizeNumber(data.seconds, 0, 600, 10) :: number
		local now = workspace:GetServerTimeNow()
		for _, p in targets do
			if seconds <= 0 then
				p:SetAttribute("NeiFeverUntil", 0)
			else
				p:SetAttribute("NeiFeverUntil", now + seconds)
				announceEvent:FireClient(p, "NeiFever", { seconds = math.floor(seconds + 0.5) })
			end
		end
		pushLog(admin, "NeiFever", string.format("%s (%ds)", targetLabel, math.floor(seconds + 0.5)))
		notifyAdmin(admin, true, if seconds <= 0 then "Cleared Nei Fever" else string.format("Nei Fever %ds for %s", math.floor(seconds + 0.5), targetLabel))
	elseif action == "equipTool" then
		local toolId = data.toolId
		local toolDef = type(toolId) == "string" and Config.TOOLS[toolId]
		if not toolDef then
			notifyAdmin(admin, false, "Unknown tool")
			return
		end
		for _, p in targets do
			if toolDef.unlock then
				local key = "Lvl_" .. toolDef.unlock
				if (p:GetAttribute(key) or 0) < 1 then
					p:SetAttribute(key, 1)
				end
			elseif toolDef.consumable then
				if (p:GetAttribute(toolDef.consumable) or 0) < 1 then
					p:SetAttribute(toolDef.consumable, 5)
				end
			end
			p:SetAttribute("EquippedTool", toolId)
		end
		pushLog(admin, "EquipTool", string.format("%s -> %s", targetLabel, toolId))
		notifyAdmin(admin, true, string.format("Equipped %s for %s", toolId, targetLabel))
	elseif action == "unlockAllTools" then
		for _, p in targets do
			for _, id in Config.TOOL_ORDER do
				local def = Config.TOOLS[id]
				if def.unlock then
					local key = "Lvl_" .. def.unlock
					if (p:GetAttribute(key) or 0) < 1 then
						p:SetAttribute(key, 1)
					end
				elseif def.consumable then
					if (p:GetAttribute(def.consumable) or 0) < 5 then
						p:SetAttribute(def.consumable, 5)
					end
				end
			end
		end
		pushLog(admin, "UnlockTools", targetLabel)
		notifyAdmin(admin, true, "Unlocked all tools for " .. targetLabel)
	elseif action == "maxAllUpgrades" then
		for _, p in targets do
			for _, id in Config.UPGRADE_ORDER do
				local def = Config.UPGRADES[id]
				if def then
					local maxLvl = #def.values - 1
					p:SetAttribute("Lvl_" .. id, maxLvl)
				end
			end
			local vDef = Config.UPGRADES.Vayiru
			local cDef = Config.UPGRADES.CashBonus
			p:SetAttribute("VayiruMax", vDef.values[#vDef.values])
			p:SetAttribute("CashMult", cDef.values[#cDef.values])
		end
		pushLog(admin, "MaxUpgrades", targetLabel)
		notifyAdmin(admin, true, "Maxed all upgrades for " .. targetLabel)
	elseif action == "resetPlayer" then
		for _, p in targets do
			services.playerState.reset(p)
		end
		pushLog(admin, "ResetPlayer", targetLabel)
		notifyAdmin(admin, true, "Reset stats & upgrades for " .. targetLabel)
	elseif action == "teleportLocation" then
		local loc = if type(data.location) == "string" then data.location else ""
		local cf = locationCFrame(loc)
		if not cf then
			notifyAdmin(admin, false, "Unknown teleport location")
			return
		end
		local moved = 0
		for i, p in targets do
			if pivotPlayer(p, cf * CFrame.new((i - 1) * 2.5, 0, 0)) then
				moved += 1
			end
		end
		pushLog(admin, "Teleport", string.format("%s -> %s", targetLabel, loc))
		notifyAdmin(admin, moved > 0, string.format("Teleported %d player(s) to %s", moved, loc))
	elseif action == "teleportToPlayer" then
		local single = targets[1]
		if not single or single == admin then
			notifyAdmin(admin, false, "Select another player to teleport to")
			return
		end
		local root = services.playerState.characterParts(single)
		if not root then
			notifyAdmin(admin, false, "Target player has no character")
			return
		end
		if pivotPlayer(admin, root.CFrame * TELEPORT_OFFSET) then
			pushLog(admin, "Goto", single.DisplayName)
			notifyAdmin(admin, true, "Teleported to " .. single.DisplayName)
		else
			notifyAdmin(admin, false, "Your character is not spawned")
		end
	elseif action == "bringPlayer" then
		local root = services.playerState.characterParts(admin)
		if not root then
			notifyAdmin(admin, false, "Your character is not spawned")
			return
		end
		local moved = 0
		for i, p in targets do
			if p ~= admin then
				if pivotPlayer(p, root.CFrame * CFrame.new((i - 1) * 2.5, 0, -4)) then
					moved += 1
				end
			end
		end
		pushLog(admin, "Bring", targetLabel)
		notifyAdmin(admin, true, string.format("Brought %d player(s)", moved))
	elseif action == "respawnPlayer" then
		for _, p in targets do
			task.spawn(function()
				if p.Parent == Players then
					p:LoadCharacterAsync()
				end
			end)
		end
		pushLog(admin, "Respawn", targetLabel)
		notifyAdmin(admin, true, "Respawning " .. targetLabel)
	elseif action == "setSpeed" then
		local speed = AdminAuth.sanitizeInt(data.walkSpeed, 0, 200, 0) :: number
		for _, p in targets do
			p:SetAttribute("AdminWalkSpeed", speed)
			local char = p.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and speed > 0 then
				hum.WalkSpeed = speed
			elseif hum then
				hum.WalkSpeed = Config.WALK_SPEED
			end
		end
		pushLog(admin, "WalkSpeed", string.format("%s -> %s", targetLabel, if speed > 0 then tostring(speed) else "Normal"))
		notifyAdmin(admin, true, if speed > 0 then ("Speed set to " .. tostring(speed)) else "Speed restored to normal")
	elseif action == "healPlayer" then
		for _, p in targets do
			local char = p.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Health = hum.MaxHealth
			end
		end
		pushLog(admin, "Heal", targetLabel)
		notifyAdmin(admin, true, "Healed " .. targetLabel)
	elseif action == "toggleGodmode" then
		local enable = data.enabled
		for _, p in targets do
			local nextState = if type(enable) == "boolean" then enable else not (p:GetAttribute("AdminGodmode") == true)
			applyGodmode(p, nextState)
		end
		pushLog(admin, "Godmode", targetLabel)
		notifyAdmin(admin, true, "Toggled Godmode for " .. targetLabel)
	elseif action == "requestSync" then
		adminSync:FireClient(admin, "Init", { logs = logs })
	end
end

function AdminService.start(playerState, matchService, pileService, mapBuilder)
	services = {
		playerState = playerState,
		match = matchService,
		pile = pileService,
		mapBuilder = mapBuilder,
	}
	adminSync = Net.get("AdminSync")
	announceEvent = Net.get("Announce")

	local function onPlayerAdded(player: Player)
		local isAdm = checkAdmin(player)
		if isAdm then
			adminSync:FireClient(player, "Init", { logs = logs })
		end
		player.CharacterAdded:Connect(function()
			task.defer(function()
				if player.Parent ~= Players then
					return
				end
				if player:GetAttribute("AdminGodmode") == true then
					applyGodmode(player, true)
				end
				local speed = player:GetAttribute("AdminWalkSpeed")
				if type(speed) == "number" and speed > 0 then
					local char = player.Character
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					if hum then
						hum.WalkSpeed = speed
					end
				end
			end)
		end)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		admins[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	-- Validate admin status on every command; allow 15 cmds/sec with burst 20
	Net.get("AdminCommand").OnServerEvent:Connect(function(player, action, payload)
		if not checkAdmin(player) then
			return
		end
		if not playerState.allow(player, "AdminCommand", 15, 20) then
			notifyAdmin(player, false, "Rate limited — slow down slightly")
			return
		end
		handleCommand(player, action, payload)
	end)
end

return AdminService
