--!strict
-- Robux shop window. Owner: Claude.
-- ShopUI.init(getLang) builds the (hidden) window with Hud.makeWindow, so it matches the other
-- windows and shares the HUD's UIScale. ShopUI.toggle() opens / closes it. Buying only asks the server
-- ("ShopBuy"); the server checks everything and opens Roblox's purchase prompt.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Shop = require(Shared:WaitForChild("Shop"))
local Strings = require(Shared:WaitForChild("Strings"))
local Fonts = require(Shared:WaitForChild("Fonts"))
local Hud = require(script.Parent:WaitForChild("Hud"))

local ShopUI = {}

local INK = Color3.fromRGB(26, 21, 44)
local ROW = Color3.fromRGB(65, 51, 97)
local GOLD = Color3.fromRGB(255, 204, 100)
local GREEN = Color3.fromRGB(18, 157, 104)
local WHITE = Color3.fromRGB(255, 251, 255)
local ROBUX = utf8.char(0xE002) -- Roblox fonts draw this private-use glyph as the Robux icon

-- Hud.renderIcon kinds: the game's own 3D models, the same ones as on the tool bar and wallet.
local ICONS: { [string]: { string } } = {
	DoubleRupees = { "Rupees" }, AutoSell = { "Pongal" }, VIP = { "Vayiru" },
	StarterPack = { "Rupees", "Cooker" }, SpoonNow = { "Spoon" }, KadaiNow = { "Kadai" }, CookerBlast = { "Cooker" },
}

type Card = { key: string, kind: string, title: TextLabel, desc: TextLabel, buy: TextButton }

local localPlayer = Players.LocalPlayer
local modal: Frame? = nil
local cards: { Card } = {}
local getLang: () -> string = function()
	return "en"
end
local titleLabel: TextLabel
local passHeader: TextLabel
local productHeader: TextLabel
local closeBtn: TextButton
local livePrices: { [string]: number } = {}

local function corner(parent: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function stroke(parent: GuiObject, color: Color3, t: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = t
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function label(parent: GuiObject, size: UDim2, pos: UDim2, font: Font, textSize: number, color: Color3, alignX: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.FontFace = font
	l.TextColor3 = color
	Fonts.fit(l, textSize)
	l.TextWrapped = true
	l.TextXAlignment = alignX or Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

local function refresh()
	if not modal then
		return
	end
	local lang = getLang()
	titleLabel.Text = Strings.get("Shop_Title", lang)
	passHeader.Text = Strings.get("Shop_Passes", lang)
	productHeader.Text = Strings.get("Shop_Products", lang)
	closeBtn.Text = Strings.get("Hud_Close", lang)
	local studioFree = ReplicatedStorage:GetAttribute("ShopStudioFree") == true
	local playing = ReplicatedStorage:GetAttribute("RunState") == "Playing"
	for _, card in cards do
		card.title.Text = Strings.get("Shop_" .. card.key .. "_Name", lang)
		card.desc.Text = Strings.get("Shop_" .. card.key .. "_Desc", lang)
		local item = Shop.find(card.key)
		local owned = false
		if card.kind == "pass" then
			owned = localPlayer:GetAttribute("Pass_" .. card.key) == true
		elseif card.key == "SpoonNow" then
			owned = (localPlayer:GetAttribute("Lvl_Unlock_Spoon") or 0) >= 1
		elseif card.key == "KadaiNow" then
			owned = (localPlayer:GetAttribute("Lvl_Unlock_Kadai") or 0) >= 1
		end
		local buy = card.buy
		if owned then
			buy.Text = Strings.get("Shop_Owned", lang)
			buy.BackgroundColor3 = ROW
			buy.AutoButtonColor = false
		elseif item and item.id == 0 then
			buy.Text = if studioFree then Strings.get("Shop_FreeTest", lang) else Strings.get("Shop_Soon", lang)
			buy.BackgroundColor3 = if studioFree then GREEN else ROW
			buy.AutoButtonColor = studioFree
		else
			local price = livePrices[card.key] or (item and item.price) or 0
			buy.Text = ROBUX .. " " .. tostring(price)
			buy.BackgroundColor3 = if card.kind == "product" and not playing then ROW else GREEN
			buy.AutoButtonColor = true
		end
	end
end

local function makeCard(parent: Frame, key: string, kind: string, order: number)
	local f = Instance.new("Frame")
	f.Name = key
	f.LayoutOrder = order
	f.BackgroundColor3 = ROW
	f.Parent = parent
	corner(f, 12)
	stroke(f, INK, 2)

	local kinds = ICONS[key]
	if #kinds == 1 then
		Hud.renderIcon(f, kinds[1], UDim2.fromOffset(44, 44), UDim2.fromOffset(6, 9))
	else -- a pack: its two items, one in front of the other
		Hud.renderIcon(f, kinds[1], UDim2.fromOffset(32, 32), UDim2.fromOffset(4, 6))
		Hud.renderIcon(f, kinds[2], UDim2.fromOffset(32, 32), UDim2.fromOffset(22, 22))
	end
	local title = label(f, UDim2.new(1, -58, 0, 26), UDim2.fromOffset(54, 18), Fonts.Strong, 16, GOLD)
	local desc = label(f, UDim2.new(1, -20, 0, 40), UDim2.fromOffset(10, 60), Fonts.Body, 15, WHITE)
	desc.TextYAlignment = Enum.TextYAlignment.Top
	local buy = Instance.new("TextButton")
	buy.Size = UDim2.new(1, -20, 0, 34)
	buy.Position = UDim2.new(0, 10, 1, -42)
	buy.FontFace = Fonts.Strong
	Fonts.fit(buy, 18)
	buy.TextColor3 = WHITE
	buy.BackgroundColor3 = GREEN
	buy.Parent = f
	corner(buy, 8)
	stroke(buy, INK, 2)
	buy.Activated:Connect(function()
		Net.get("ShopBuy"):FireServer(key)
	end)
	table.insert(cards, { key = key, kind = kind, title = title, desc = desc, buy = buy })
end

local function section(parent: Frame, y: number, height: number): (TextLabel, Frame)
	local header = label(parent, UDim2.new(1, -40, 0, 26), UDim2.fromOffset(20, y), Fonts.Strong, 19, WHITE)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -40, 0, height)
	row.Position = UDim2.fromOffset(20, y + 30)
	row.Parent = parent
	local grid = Instance.new("UIGridLayout")
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.CellSize = UDim2.new(0.25, -8, 0, height)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.Parent = row
	return header, row
end

local function fetchPrices()
	for key, product in Shop.PRODUCTS do
		if product.id ~= 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, product.id, Enum.InfoType.Product)
			if ok and info and info.PriceInRobux then
				livePrices[key] = info.PriceInRobux
			end
		end
	end
	for key, pass in Shop.PASSES do
		if pass.id ~= 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, pass.id, Enum.InfoType.GamePass)
			if ok and info and info.PriceInRobux then
				livePrices[key] = info.PriceInRobux
			end
		end
	end
	refresh()
end

function ShopUI.init(langGetter: () -> string)
	getLang = langGetter
	local m
	m, titleLabel, closeBtn = Hud.makeWindow("Shop", UDim2.fromOffset(800, 474), Vector2.new(800, 474), 20)
	modal = m
	closeBtn.Activated:Connect(function()
		m.Visible = false
	end)

	local passRow, productRow
	passHeader, passRow = section(m, Hud.WINDOW_TOP, 160)
	productHeader, productRow = section(m, Hud.WINDOW_TOP + 200, 160)
	for i, key in Shop.PASS_ORDER do
		makeCard(passRow, key, "pass", i)
	end
	for i, key in Shop.PRODUCT_ORDER do
		makeCard(productRow, key, "product", i)
	end
	-- Three passes in a four-wide grid: centre them.
	(passRow:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout).CellSize = UDim2.new(1 / 3, -8, 0, 160)

	localPlayer.AttributeChanged:Connect(function(name: string)
		if m.Visible and (string.sub(name, 1, 5) == "Pass_" or string.sub(name, 1, 11) == "Lvl_Unlock_") then
			refresh()
		end
	end)
	ReplicatedStorage:GetAttributeChangedSignal("RunState"):Connect(refresh)
	m:GetPropertyChangedSignal("Visible"):Connect(function()
		if m.Visible then
			refresh()
		end
	end)
	task.spawn(fetchPrices)
	refresh()
end

function ShopUI.toggle()
	if modal then
		modal.Visible = not modal.Visible
		if modal.Visible then
			refresh()
		end
	end
end

function ShopUI.close()
	if modal then
		modal.Visible = false
	end
end

function ShopUI.isOpen(): boolean
	return modal ~= nil and modal.Visible
end

ShopUI.refresh = refresh

return ShopUI
