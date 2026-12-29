-- Robux shop: game passes and developer products. Owner: Claude.
-- The client asks with the "ShopBuy" remote; the server checks it and opens Roblox's purchase
-- prompt. Passes are checked on join and granted on purchase; products are granted in
-- ProcessReceipt, once per PurchaseId (remembered in a data store so a retry never pays twice).
-- In a Studio playtest anything whose id is still 0 is granted for free, so it can be tested.
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Shop = require(Shared.Shop)

local ShopService = {}

local announce
local playerState
local match
local receipts
local pending = setmetatable({}, {__mode = "k"}) -- products bought between runs, given at the next reset

local function setPass(player, passKey)
	if player:GetAttribute("Pass_" .. passKey) then
		return
	end
	player:SetAttribute("Pass_" .. passKey, true)
	if passKey == "VIP" then
		player:SetAttribute("BellyMult", Shop.VIP_BELLY_MULT)
		playerState.refreshCapacity(player)
	end
end

-- Is this product still useful to this player right now? (Server-side check before prompting.)
local function productBlocked(player, productKey)
	if not match.isPlaying() then
		return "NotNow"
	end
	if productKey == "SpoonNow" and playerState.getLevel(player, "Unlock_Spoon") >= 1 then
		return "Owned"
	elseif productKey == "KadaiNow" and playerState.getLevel(player, "Unlock_Kadai") >= 1 then
		return "Owned"
	end
	return nil
end

local function applyProduct(player, productKey)
	if productKey == "SpoonNow" then
		player:SetAttribute("Lvl_Unlock_Spoon", 1)
		player:SetAttribute("EquippedTool", "Spoon")
	elseif productKey == "KadaiNow" then
		player:SetAttribute("Lvl_Unlock_Spoon", 1)
		player:SetAttribute("Lvl_Unlock_Kadai", 1)
		player:SetAttribute("EquippedTool", "Kadai")
	elseif productKey == "CookerBlast" then
		player:SetAttribute("CookerCharges", player:GetAttribute("CookerCharges") + Shop.COOKER_BLAST_CHARGES)
	elseif productKey == "StarterPack" then
		player:SetAttribute("Rupees", player:GetAttribute("Rupees") + Shop.STARTER_RUPEES)
		player:SetAttribute("CookerCharges", player:GetAttribute("CookerCharges") + Shop.STARTER_CHARGES)
	else
		return
	end
	announce:FireClient(player, "ShopThanks", {item = productKey})
end

local function grantProduct(player, productKey)
	if match.isPlaying() then
		applyProduct(player, productKey)
	else
		-- Bought during the 30 s between runs: the reset would wipe it, so hold it until then.
		pending[player] = pending[player] or {}
		table.insert(pending[player], productKey)
	end
end

local function processReceipt(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local productKey = Shop.keyForProductId(info.ProductId)
	if not player or not productKey or not playerState.get(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if receipts then
		local ok, done = pcall(receipts.GetAsync, receipts, info.PurchaseId)
		if not ok then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if done then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	grantProduct(player, productKey)
	if receipts then
		local ok, err = pcall(receipts.SetAsync, receipts, info.PurchaseId, {u = info.PlayerId, p = info.ProductId, t = os.time()})
		if not ok then
			warn("Pongal receipt save failed", info.PurchaseId, err)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function checkPasses(player)
	for _, passKey in Shop.PASS_ORDER do
		local id = Shop.PASSES[passKey].id
		if id ~= 0 then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, id)
			if ok and owns and player.Parent == Players then
				setPass(player, passKey)
			end
		end
	end
end

local function buy(player, itemKey)
	if type(itemKey) ~= "string" then
		return
	end
	local item, kind = Shop.find(itemKey)
	if not item then
		return
	end
	if kind == "pass" and player:GetAttribute("Pass_" .. itemKey) then
		announce:FireClient(player, "ShopFailed", {reason = "Owned"})
		return
	end
	if kind == "product" then
		local blocked = productBlocked(player, itemKey)
		if blocked then
			announce:FireClient(player, "ShopFailed", {reason = blocked})
			return
		end
	end
	if item.id == 0 then
		if RunService:IsStudio() then
			if kind == "pass" then
				setPass(player, itemKey)
				announce:FireClient(player, "ShopThanks", {item = itemKey})
			else
				grantProduct(player, itemKey)
			end
		else
			announce:FireClient(player, "ShopFailed", {reason = "Soon"})
		end
		return
	end
	if kind == "pass" then
		MarketplaceService:PromptGamePassPurchase(player, item.id)
	else
		MarketplaceService:PromptProductPurchase(player, item.id)
	end
end

-- Auto-Sell pass: a full belly sells itself.
local function watchAutoSell(player)
	player:GetAttributeChangedSignal("Vayiru"):Connect(function()
		if not player:GetAttribute("Pass_AutoSell") or not match.isPlaying() then
			return
		end
		local belly, capacity = player:GetAttribute("Vayiru"), player:GetAttribute("VayiruMax")
		local perCell = ReplicatedStorage:GetAttribute("PerCell") or 1
		if belly > 0 and capacity - belly < perCell then
			match.deposit(player, true)
		end
	end)
end

function ShopService.start(state, matchService)
	playerState, match = state, matchService
	announce = Net.get("Announce")
	local ok, store = pcall(DataStoreService.GetDataStore, DataStoreService, "PongalReceipts_v1")
	if ok then
		receipts = store
	end

	-- A run reset puts every run attribute back to base: re-apply pass perks and give held products.
	playerState.addResetHook(function(player)
		if player:GetAttribute("BellyMult") then
			playerState.refreshCapacity(player)
		end
		local held = pending[player]
		if held then
			pending[player] = nil
			task.defer(function()
				for _, productKey in held do
					applyProduct(player, productKey)
				end
			end)
		end
	end)

	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		local passKey = purchased and Shop.keyForPassId(passId)
		if passKey then
			setPass(player, passKey)
			announce:FireClient(player, "ShopThanks", {item = passKey})
		end
	end)

	local function onJoin(player)
		watchAutoSell(player)
		task.spawn(checkPasses, player)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end

	playerState.bindRemote(Net.get("ShopBuy"), 1, 2, 3, buy)
	ReplicatedStorage:SetAttribute("ShopStudioFree", RunService:IsStudio())
end

return ShopService
