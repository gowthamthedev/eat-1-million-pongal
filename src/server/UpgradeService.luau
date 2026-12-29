local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local UpgradeService = {}

function UpgradeService.start(playerState, match)
	local announce = Net.get("Announce")
	local function buy(player, id)
		if not match.isPlaying() or type(id) ~= "string" then
			return
		end
		local upgrade = Config.UPGRADES[id]
		if not upgrade then
			return
		end
		local function fail(reason)
			announce:FireClient(player, "UpgradeFailed", {id = id, reason = reason})
		end
		local level = playerState.getLevel(player, id)
		local cost = upgrade.costs[level + 1]
		if cost == nil then
			fail("Maxed")
			return
		end
		if upgrade.requires and playerState.getLevel(player, upgrade.requires) < 1 then
			fail("Locked")
			return
		end
		for _, requiredId in upgrade.requiresMaxed or {} do
			if playerState.getLevel(player, requiredId) < #Config.UPGRADES[requiredId].costs then
				fail("Locked")
				return
			end
		end

		local cash = player:GetAttribute("Rupees")
		if cash < cost then
			fail("InsufficientRupees")
			return
		end
		player:SetAttribute("Rupees", cash - cost)
		level += 1
		player:SetAttribute("Lvl_" .. id, level)
		if id == "Vayiru" then
			playerState.refreshCapacity(player) -- includes the VIP pass's bigger belly
		elseif id == "CashBonus" then
			player:SetAttribute("CashMult", upgrade.values[level + 1])
		end
		announce:FireClient(player, "UpgradeBought", {id = id, level = level})
	end
	playerState.bindRemote(Net.get("BuyUpgrade"), 1, 10, 10, buy) -- purchases are fully validated; allow fast clicking
end

return UpgradeService
