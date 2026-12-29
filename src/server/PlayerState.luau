local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local PlayerState = {}
local profiles = {}
local store
local closing = false
local pendingSaves = 0
local resetHooks = {}

-- fn(player) runs after every PlayerState.reset (a new run): shop perks re-apply here.
function PlayerState.addResetHook(fn)
	table.insert(resetHooks, fn)
end

-- Belly size = the Sweet Tooth upgrade's value times BellyMult (the VIP pass sets 1.5).
function PlayerState.refreshCapacity(player)
	local level = player:GetAttribute("Lvl_Vayiru") or 0
	local base = Config.UPGRADES.Vayiru.values[level + 1] or Config.UPGRADES.Vayiru.values[1]
	player:SetAttribute("VayiruMax", math.floor(base * (player:GetAttribute("BellyMult") or 1)))
end

function PlayerState.reset(player)
	player:SetAttribute("Vayiru", 0)
	player:SetAttribute("VayiruMax", Config.UPGRADES.Vayiru.values[1])
	player:SetAttribute("Rupees", 0)
	player:SetAttribute("Karumbu", 0)
	player:SetAttribute("CashMult", Config.UPGRADES.CashBonus.values[1])
	player:SetAttribute("EquippedTool", "Hand")
	player:SetAttribute("CookerCharges", 0)
	player:SetAttribute("NeiFeverUntil", 0)
	player:SetAttribute("Eaten", 0)
	for _, id in Config.UPGRADE_ORDER do
		player:SetAttribute("Lvl_" .. id, 0)
	end
	local profile = profiles[player]
	if profile then
		profile.nextUse = nil
	end
	for _, hook in resetHooks do
		hook(player)
	end
end

function PlayerState.get(player)
	return profiles[player]
end

function PlayerState.getLevel(player, id)
	return player:GetAttribute("Lvl_" .. id) or 0
end

function PlayerState.toolAvailable(player, id, tool)
	if tool.consumable then
		return player:GetAttribute(tool.consumable) > 0
	end
	return id == "Hand" or (tool.unlock ~= nil and PlayerState.getLevel(player, tool.unlock) >= 1)
end

function PlayerState.characterParts(player)
	local character = player.Character
	if not character or not character:IsDescendantOf(workspace) then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local head = character:FindFirstChild("Head")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart")
		or not head or not head:IsA("BasePart")
	then
		return nil
	end
	return root, head, character
end

function PlayerState.allow(player, key, rate, burst)
	local profile = profiles[player]
	if closing or not profile then
		return false
	end
	local now = workspace:GetServerTimeNow()
	local bucket = profile.buckets[key]
	if not bucket then
		bucket = {tokens = burst, time = now}
		profile.buckets[key] = bucket
	end
	bucket.tokens = math.min(burst, bucket.tokens + math.max(0, now - bucket.time) * rate)
	bucket.time = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

function PlayerState.bindRemote(remote, arity, rate, burst, handler)
	remote.OnServerEvent:Connect(function(player, ...)
		if PlayerState.allow(player, remote.Name, rate, burst) and select("#", ...) == arity then
			handler(player, ...)
		end
	end)
end

local function finite(value)
	return type(value) == "number" and value > -math.huge and value < math.huge
end

PlayerState.finite = finite

local function balance(record)
	if type(record) == "table" and finite(record.thanga) then
		return math.max(0, math.floor(record.thanga))
	end
	return 0
end

local function best(record)
	if type(record) == "table" and finite(record.best) and record.best >= 0 then
		return record.best
	end
	return nil
end

local function key(player)
	return "p:" .. tostring(player.UserId)
end

function PlayerState.rewardRun(player, elapsed, thanga)
	local profile = profiles[player]
	if closing or not profile then
		return false
	end
	profile.earned += thanga
	player:SetAttribute("ThangaKaasu", player:GetAttribute("ThangaKaasu") + thanga)
	local isBest = profile.loaded and (not profile.best or elapsed < profile.best)
	if isBest then
		profile.best = elapsed
	end
	profile.sessionBest = math.min(profile.sessionBest or elapsed, elapsed)
	return isBest
end

function PlayerState.addThanga(player, delta)
	local profile = profiles[player]
	if closing or not profile or not finite(delta) then
		return false
	end
	local current = player:GetAttribute("ThangaKaasu") or 0
	local nextAmount = math.max(0, math.floor(current + delta))
	local applied = nextAmount - current
	profile.earned += applied
	player:SetAttribute("ThangaKaasu", nextAmount)
	return true
end

local function save(player, profile)
	if profile.saving or not store or (profile.earned == 0 and not profile.sessionBest and not profile.guideChanged) then
		return
	end
	profile.saving = true
	pendingSaves += 1
	local ok, err = pcall(function()
		store:UpdateAsync(key(player), function(old)
			local previousBest = best(old)
			local newBest = profile.sessionBest
			if previousBest then
				newBest = math.min(previousBest, newBest or previousBest)
			end
			local guide = profile.guideChanged or (type(old) == "table" and old.guide == true)
			return {thanga = balance(old) + profile.earned, best = newBest, guide = guide or nil}
		end)
	end)
	pendingSaves -= 1
	if not ok then
		warn("Pongal player save failed", player.UserId, err)
	end
end

-- The first-time guide is finished (or skipped): remember it so it never shows again.
function PlayerState.markGuideDone(player)
	local profile = profiles[player]
	if profile and not player:GetAttribute("GuideDone") then
		profile.guideChanged = true
		player:SetAttribute("GuideDone", true)
	end
end

function PlayerState.start(onJoin)
	local ok, dataStore = pcall(function()
		return DataStoreService:GetDataStore("PongalPlayer_v1")
	end)
	if ok then
		store = dataStore
	end

	local function add(player)
		if closing or profiles[player] or player.Parent ~= Players then
			return
		end
		local profile = {buckets = {}, earned = 0, loaded = false}
		profiles[player] = profile
		PlayerState.reset(player)
		player:SetAttribute("ThangaKaasu", 0)
		onJoin(player)
		task.spawn(function()
			if not store then
				return
			end
			local loaded, record = pcall(function()
				return store:GetAsync(key(player))
			end)
			if profiles[player] ~= profile or player.Parent ~= Players then
				return
			end
			if loaded then
				profile.loaded = true
				profile.best = best(record)
				if profile.sessionBest then
					profile.best = math.min(profile.best or profile.sessionBest, profile.sessionBest)
				end
				player:SetAttribute("ThangaKaasu", balance(record) + profile.earned)
				if type(record) == "table" and record.guide == true then
					player:SetAttribute("GuideDone", true)
				end
			else
				warn("Pongal player load failed", player.UserId, record)
			end
		end)
	end

	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		profiles[player] = nil
		if profile then
			save(player, profile)
		end
	end)
	game:BindToClose(function()
		closing = true
		for player, profile in profiles do
			task.spawn(save, player, profile)
		end
		local deadline = workspace:GetServerTimeNow() + 25
		while pendingSaves > 0 and workspace:GetServerTimeNow() < deadline do
			task.wait()
		end
	end)
	for _, player in Players:GetPlayers() do
		add(player)
	end
end

return PlayerState
