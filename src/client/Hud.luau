--!strict
-- Warm Tamil-festival HUD built in code: top counter & timer, Vayiru bar, currencies,
-- unlocked tool hotbar, Upgrades modal (4 tabs), Graphics menu, Language toggle,
-- Announce banners, and RunComplete "PONGALO PONGAL!" results screen.
-- Owner: agy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Strings = require(Shared:WaitForChild("Strings"))
local Fonts = require(Shared:WaitForChild("Fonts"))

local Format = require(script.Parent:WaitForChild("Format"))
local FxController = require(script.Parent:WaitForChild("FxController"))
local InputController = require(script.Parent:WaitForChild("InputController"))
local PileRenderer = require(script.Parent:WaitForChild("PileRenderer"))

local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Hud = {}

-- Other client modules (shop, guide) hook in here (Claude, Dec 29).
type ShopHooks = { toggle: () -> (), close: () -> (), isOpen: () -> boolean }
local shopHooks: ShopHooks? = nil
local languageListeners: { () -> () } = {}

-- Warm Tamil-festival palette
local PALETTE = {
	Turmeric = Color3.fromRGB(255, 197, 51),
	TurmericBright = Color3.fromRGB(255, 226, 122),
	BananaLeaf = Color3.fromRGB(18, 124, 105),
	BananaLeafDark = Color3.fromRGB(8, 88, 83),
	KolamWhite = Color3.fromRGB(255, 251, 255),
	KolamCream = Color3.fromRGB(226, 221, 255),
	Terracotta = Color3.fromRGB(119, 63, 186),
	TerracottaDark = Color3.fromRGB(59, 36, 98),
	Tamarind = Color3.fromRGB(32, 23, 53),
	FullRed = Color3.fromRGB(214, 48, 49),
	Muted = Color3.fromRGB(91, 81, 110),
	Gold = Color3.fromRGB(255, 210, 60),
}

local FONT_TITLE = Fonts.Title
local FONT_BOLD = Fonts.Strong
local FONT_MED = Fonts.Body

-- From YourUpgradesUI!.rbxm (ItsArab's Roblox Simulator Upgrade GUI).
local UPGRADE_ART = {
	Panel = "rbxassetid://86988177450085",
	Header = "rbxassetid://75065281289571",
	Row = "rbxassetid://125410393874531",
}
local UPGRADE_INK = Color3.fromRGB(26, 21, 44)
local UPGRADE_PANEL = Color3.fromRGB(41, 32, 66)
local UPGRADE_ROW = Color3.fromRGB(65, 51, 97)
local UPGRADE_ACCENT = Color3.fromRGB(104, 63, 181)
local UPGRADE_GOLD = Color3.fromRGB(255, 204, 100)

local localPlayer = Players.LocalPlayer
local currentLang: Strings.Lang = "en"
local activeUpgradeTab = "Vayiru"
local upgradesOpen = false
local graphicsOpen = false
local connections: { RBXScriptConnection } = {}

local screenGui: ScreenGui
local uiScale: UIScale

-- Top bar refs
local counterLabel: TextLabel
local progressFill: Frame
local timerLabel: TextLabel
local floorBadgeLabel: TextLabel
local langBtn: TextButton
local graphicsBtn: TextButton
local sprintBtn: TextButton
local camBtn: TextButton
local musicBtn: TextButton
local shopToggleBtn: TextButton
local syncingPill: TextLabel

-- Bottom-left refs
local vayiruBarFill: Frame
local vayiruLabel: TextLabel
local rupeesLabel: TextLabel
local multLabel: TextLabel
local thangaLabel: TextLabel
local karumbuLabel: TextLabel
local feverPill: TextLabel

-- Hotbar refs
local hotbarFrame: Frame
local hbLayout: UIListLayout
local hotbarSlots: { [string]: { button: TextButton, stroke: UIStroke, nameLbl: TextLabel, badgeLbl: TextLabel } } = {}
local controlsHintLabel: TextLabel

-- Cached dynamic HUD state to avoid redundant per-frame formatting/allocations
local lastSyncingVisible: boolean? = nil
local lastDisplayedTimerSec = -1
local lastDisplayedTimerKey = ""
local lastDisplayedFeverSec = -1
local lastDisplayedFeverVisible: boolean? = nil
local lastGraphicsFps = -1
local lastGraphicsTier = ""
local lastGraphicsMode = ""

-- Upgrades modal refs
local upgradesToggleBtn: TextButton
local upgradesDot: Frame
local upgradesModal: Frame
local upgradesTitleLabel: TextLabel
local upgradesCloseBtn: TextButton
local tabButtons: { [string]: { btn: TextButton, stroke: UIStroke } } = {}
local upgradesScroll: ScrollingFrame
local upgradeCards: { [string]: {
	frame: Frame,
	titleLbl: TextLabel,
	descLbl: TextLabel,
	lvlLbl: TextLabel,
	statLbl: TextLabel,
	buyBtn: TextButton,
} } = {}

-- Graphics modal refs
local graphicsModal: Frame
local graphicsTitleLabel: TextLabel
local graphicsCloseBtn: TextButton
local graphicsStatusLabel: TextLabel
local graphicsOptionBtns: { [string]: { btn: TextButton, stroke: UIStroke } } = {}

-- Announce banner container
local announceContainer: Frame
local activeBanners: { { frame: Frame, expiresAt: number } } = {}

-- Results modal refs
local resultsModal: Frame
local resultsTitleLbl: TextLabel
local resultsSubLbl: TextLabel
local resultsBestLbl: TextLabel
local resultsRows: { [string]: { name: TextLabel, value: TextLabel } } = {}
local resultsResetLbl: TextLabel
local resultsCloseBtn: TextButton
local lastRunResults: { time: number, eaten: number, thanga: number, newBest: boolean }? = nil

local function addCorner(parent: GuiObject, radiusPx: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx)
	c.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- Beveled edges and inset meters adapted from Kenney's CC0 UI Pack - Adventure.
-- https://kenney.nl/assets/ui-pack-adventure
local function addVerticalShade(parent: GuiObject | UIStroke, top: number, bottom: number)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(
		Color3.new(top, top, top),
		Color3.new(bottom, bottom, bottom)
	)
	gradient.Parent = parent
end

local function stylePanel(panel: Frame, radius: number, borderColor: Color3, borderWidth: number)
	addCorner(panel, radius)
	addVerticalShade(panel, 1, 0.89)
	addVerticalShade(addStroke(panel, borderColor, borderWidth), 1, 0.62)
end

local function addUpgradeArt(parent: Frame, asset: string, radius: number, transparency: number)
	local art = Instance.new("ImageLabel")
	art.Name = "KitArtwork"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.ZIndex = 0 -- behind everything else in the frame (it used to cover the shop's cards)
	art.Image = asset
	art.ImageTransparency = transparency
	addCorner(art, radius)
	art.Parent = parent
end

local function styleMeter(track: Frame, fill: Frame, radius: number, borderColor: Color3, borderWidth: number)
	addCorner(track, radius)
	addVerticalShade(track, 0.78, 1)
	addStroke(track, borderColor, borderWidth)
	addCorner(fill, radius)
	addVerticalShade(fill, 1, 0.82)
end

-- Tool silhouettes drawn in a 32-unit square scale with each inventory tile.
local cookware = {
	Spoon = {136908090789052, "DFE9EF"}, Kadai = {99076293489238, "68696F"},
	Anda = {100231306167922, "EAC16D"}, Cooker = {86365685616365, "CFD7D9"},
}
local function renderIcon(parent: GuiObject, kind: string, size: UDim2, position: UDim2)
	local view = Instance.new("ViewportFrame")
	view.Name = kind .. "Preview"
	view.BackgroundTransparency = 1
	view.Size = size
	view.Position = position
	view.Ambient = Color3.fromRGB(152, 146, 143)
	view.LightColor = Color3.fromRGB(255, 248, 225)
	view.LightDirection = Vector3.new(-1, -1.6, -1)
	view.Parent = parent
	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	camera.CFrame = CFrame.lookAt(Vector3.new(1.5, 2.4, 4.6), Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
	local function piece(shape: Enum.PartType, dimensions: Vector3, cf: CFrame, hex: string, material: Enum.Material)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Shape = shape
		part.Size = dimensions
		part.CFrame = cf
		part.Color = Color3.fromHex(hex)
		part.Material = material
		part.Parent = view
		return part
	end
	local v, cf, ball = Vector3.new, CFrame.new, Enum.PartType.Ball
	local block, metal = Enum.PartType.Block, Enum.Material.Metal
	local item = (cookware :: any)[if kind == "Pongal" then "Anda" else kind]
	if item then
		task.spawn(function()
			local ok, mesh = pcall(function()
				return game:GetService("AssetService"):CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. item[1]), {})
			end)
			if not ok then return end
			if not view.Parent then mesh:Destroy() return end
			local bounds = mesh.MeshSize
			mesh.Size = bounds * (2.65 / math.max(bounds.X, bounds.Y, bounds.Z))
			mesh.Anchored = true
			mesh.Material = metal
			mesh.Color = Color3.fromHex(item[2])
			mesh.CFrame = if kind == "Spoon" then CFrame.Angles(0, math.pi, math.rad(-32)) else CFrame.identity
			-- Load it before showing it: the picture was blank the first time a window opened.
			pcall(function()
				game:GetService("ContentProvider"):PreloadAsync({ mesh })
			end)
			if not view.Parent then mesh:Destroy() return end
			mesh.Parent = view
			if kind == "Pongal" then
				piece(ball, v(1.9,0.68,1.9), cf(0,mesh.Size.Y*0.40,0), "FFDC92", Enum.Material.Sand)
			end
		end)
	elseif kind == "Vayiru" then
		for i, pos in {v(-0.51,-0.44,0.25), v(0.58,-0.43,0.06), v(0.05,0.53,-0.16)} do
			piece(block,v(1,1,1),cf(pos)*CFrame.Angles(0,i*0.19,0),"FFF3DF",Enum.Material.Sand)
		end
	elseif kind == "Hand" then
		local skin = "E9A47C"
		piece(ball,v(1.48,1.45,0.54),cf(0,-0.22,0),skin,Enum.Material.SmoothPlastic)
		for i, height in {0.81,1.09,1.19,0.98} do
			piece(ball,v(0.36,height,0.38),cf(-0.51+(i-1)*0.34,0.34+height*0.32,0),skin,Enum.Material.SmoothPlastic)
		end
		piece(ball,v(0.46,1.03,0.48),cf(0.79,-0.02,0.1)*CFrame.Angles(0,0,-0.67),skin,Enum.Material.SmoothPlastic)
	elseif kind == "Cane" then
		for i = 0, 2 do
			local stem = CFrame.Angles(0,0,-0.42)
			piece(Enum.PartType.Cylinder,v(0.81,0.65,0.65),stem*cf(0,i*0.78-0.78,0)*CFrame.Angles(0,0,math.pi/2),"A2C85D",Enum.Material.Wood)
			piece(Enum.PartType.Cylinder,v(0.1,0.72,0.72),stem*cf(0,i*0.78-0.45,0)*CFrame.Angles(0,0,math.pi/2),"D8DB88",Enum.Material.Wood)
		end
	else
		for i = 0, 3 do
			piece(Enum.PartType.Cylinder,v(0.24,1.95,1.95),cf(i%2*0.22,i*0.26-0.42,0)*CFrame.Angles(0,0,math.pi/2),
				if kind == "Coins" then "FFD16C" else "B9DFD0",metal)
		end
	end
end

local function makeTextLabel(parent: GuiObject, props: {
	size: UDim2,
	pos: UDim2?,
	anchor: Vector2?,
	text: string?,
	color: Color3?,
	font: Font?,
	alignX: Enum.TextXAlignment?,
	textSize: number?, -- drawn at this size; shrinks only if it doesn't fit (Fonts.fit)
	zIndex: number?,
}): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = props.size
	if props.pos then l.Position = props.pos end
	if props.anchor then l.AnchorPoint = props.anchor end
	l.BackgroundTransparency = 1
	l.Text = props.text or ""
	l.TextColor3 = props.color or PALETTE.Tamarind
	l.FontFace = props.font or FONT_BOLD
	l.TextXAlignment = props.alignX or Enum.TextXAlignment.Center
	Fonts.fit(l, props.textSize or 18)
	if props.zIndex then l.ZIndex = props.zIndex end
	l.Parent = parent
	return l
end

local function makeChunkyButton(parent: GuiObject, props: {
	size: UDim2,
	pos: UDim2?,
	anchor: Vector2?,
	bg: Color3,
	strokeColor: Color3?,
	strokeWidth: number?,
	corner: number?,
	text: string?,
	textColor: Color3?,
	textSize: number?,
	zIndex: number?,
}): (TextButton, UIStroke)
	local b = Instance.new("TextButton")
	b.Size = props.size
	if props.pos then b.Position = props.pos end
	if props.anchor then b.AnchorPoint = props.anchor end
	b.BackgroundColor3 = props.bg
	b.AutoButtonColor = true
	b.FontFace = FONT_BOLD
	b.Text = props.text or ""
	b.TextColor3 = props.textColor or PALETTE.KolamWhite
	Fonts.fit(b, props.textSize or 18)
	if props.zIndex then b.ZIndex = props.zIndex end
	b.Parent = parent
	addCorner(b, props.corner or 12)
	local stroke = addStroke(b, props.strokeColor or PALETTE.TerracottaDark, props.strokeWidth or 3)
	addVerticalShade(stroke, 1, 0.55)
	local face = Instance.new("UIGradient")
	face.Rotation = 90
	face.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.48, Color3.new(0.99, 0.99, 1)),
		ColorSequenceKeypoint.new(0.5, Color3.new(0.9, 0.88, 0.96)),
		ColorSequenceKeypoint.new(1, Color3.new(0.82, 0.81, 0.9)),
	})
	face.Parent = b
	return b, stroke
end

-- Every window is built from these two, so they all match: dark panel, gold border, teal title
-- bar, red Close button. Content starts WINDOW_TOP below the panel's top edge.
local WINDOW_TOP = 66
local CLOSE_RED = Color3.fromRGB(196, 44, 58)

local function makePanel(name: string, size: UDim2, maxSize: Vector2, zIndex: number): Frame
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.Size = size
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = UPGRADE_PANEL
	panel.Visible = false
	panel.Active = true
	panel.ZIndex = zIndex
	addCorner(panel, 18)
	addStroke(panel, UPGRADE_GOLD, 3)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = maxSize
	limit.Parent = panel
	panel.Parent = screenGui
	return panel
end

local function makeWindow(name: string, size: UDim2, maxSize: Vector2, zIndex: number): (Frame, TextLabel, TextButton)
	local panel = makePanel(name, size, maxSize, zIndex)
	addUpgradeArt(panel, UPGRADE_ART.Panel, 18, 0.7)

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -20, 0, 46)
	header.Position = UDim2.fromOffset(10, 10)
	header.BackgroundColor3 = UPGRADE_ACCENT
	header.ZIndex = zIndex + 1
	header.Parent = panel
	addCorner(header, 12)
	addStroke(header, UPGRADE_INK, 2)
	addUpgradeArt(header, UPGRADE_ART.Header, 12, 0.25)

	local title = makeTextLabel(header, {
		textSize = 28,
		size = UDim2.new(1, -124, 0, 38),
		pos = UDim2.fromOffset(12, 4),
		color = Color3.new(1, 1, 1),
		font = FONT_TITLE,
		alignX = Enum.TextXAlignment.Left,
		zIndex = zIndex + 2,
	})
	title.TextStrokeColor3 = UPGRADE_INK
	title.TextStrokeTransparency = 0.2

	local close = makeChunkyButton(header, {
		size = UDim2.fromOffset(96, 34),
		pos = UDim2.new(1, -6, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		bg = CLOSE_RED,
		strokeColor = UPGRADE_INK,
		strokeWidth = 2,
		text = "Close",
		corner = 10,
		zIndex = zIndex + 2,
	})
	return panel, title, close
end

local updateBottomLayout: () -> ()

local function updateScale()
	local cam = workspace.CurrentCamera
	if not cam or not uiScale then
		return
	end
	local vy = cam.ViewportSize.Y
	if vy <= 0 then
		return
	end
	uiScale.Scale = math.clamp(vy / 860, 0.72, 1.2)
	if updateBottomLayout then
		updateBottomLayout()
	end
end

local function getUpgradeLevel(id: string): number
	return (localPlayer:GetAttribute("Lvl_" .. id) or 0) :: number
end

local function isUpgradeMaxed(id: string): boolean
	local def = (Config.UPGRADES :: any)[id]
	if not def then
		return false
	end
	return getUpgradeLevel(id) >= (#def.values - 1)
end

local function getUpgradeLockReason(id: string): string?
	local def = (Config.UPGRADES :: any)[id]
	if not def then
		return nil
	end
	if def.requires then
		if getUpgradeLevel(def.requires) < 1 then
			local reqName = Strings.get("Upg_" .. def.requires .. "_Name", currentLang)
			return Strings.get("Hud_NeedUnlock", currentLang, { req = reqName })
		end
	end
	if def.requiresMaxed then
		for _, reqId in def.requiresMaxed do
			if not isUpgradeMaxed(reqId) then
				local reqName = Strings.get("Upg_" .. reqId .. "_Name", currentLang)
				return Strings.get("Hud_NeedMax", currentLang, { req = reqName })
			end
		end
	end
	return nil
end

local function canAffordAnyUpgrade(): boolean
	local rupees = (localPlayer:GetAttribute("Rupees") or 0) :: number
	for _, id in Config.UPGRADE_ORDER do
		local def = (Config.UPGRADES :: any)[id]
		if def and not isUpgradeMaxed(id) and not getUpgradeLockReason(id) then
			local lvl = getUpgradeLevel(id)
			local cost = def.costs[lvl + 1]
			if cost and rupees >= cost then
				return true
			end
		end
	end
	return false
end

local function refreshUpgradeCards()
	local rupees = (localPlayer:GetAttribute("Rupees") or 0) :: number
	for _, id in Config.UPGRADE_ORDER do
		local card = upgradeCards[id]
		local def = (Config.UPGRADES :: any)[id]
		if card and def then
			local inTab = (def.category == activeUpgradeTab)
			card.frame.Visible = inTab
			if inTab then
				local lvl = getUpgradeLevel(id)
				local maxLvl = #def.values - 1
				card.titleLbl.Text = Strings.get("Upg_" .. id .. "_Name", currentLang)
				card.descLbl.Text = Strings.get("Upg_" .. id .. "_Desc", currentLang)
				card.lvlLbl.Text = Strings.get("Hud_Level", currentLang, { cur = lvl, max = maxLvl })

				local curVal = Format.statValue(id, def.values[lvl + 1], currentLang)
				if lvl >= maxLvl then
					card.statLbl.Text = curVal
					card.buyBtn.Text = Strings.get("Hud_Max", currentLang)
					card.buyBtn.BackgroundColor3 = PALETTE.Turmeric
					card.buyBtn.TextColor3 = PALETTE.Tamarind
					card.buyBtn.Active = false
				else
					local nextVal = Format.statValue(id, def.values[lvl + 2], currentLang)
					card.statLbl.Text = Strings.get("Hud_StatArrow", currentLang, { cur = curVal, next = nextVal })
					local lockReason = getUpgradeLockReason(id)
					if lockReason then
						card.buyBtn.Text = lockReason
						card.buyBtn.BackgroundColor3 = PALETTE.Muted
						card.buyBtn.TextColor3 = PALETTE.KolamWhite
						card.buyBtn.Active = false
					else
						local cost = def.costs[lvl + 1]
						local canBuy = rupees >= cost
						card.buyBtn.Text = Strings.get("Hud_Buy", currentLang, { cost = Format.number(cost, currentLang) })
						card.buyBtn.BackgroundColor3 = if canBuy then PALETTE.BananaLeafDark else UPGRADE_ROW
						card.buyBtn.TextColor3 = PALETTE.KolamWhite
						card.buyBtn.Active = canBuy
					end
				end
			end
		end
	end

	for tabName, tabInfo in tabButtons do
		local selected = (tabName == activeUpgradeTab)
		tabInfo.btn:SetAttribute("CategoryLabel", Strings.get("Hud_Tab_" .. tabName, currentLang))
		tabInfo.btn.BackgroundColor3 = if selected then UPGRADE_GOLD else UPGRADE_ROW
		tabInfo.btn.TextColor3 = if selected then UPGRADE_INK else PALETTE.KolamWhite
		tabInfo.stroke.Thickness = if selected then 3 else 1.5
	end

	upgradesDot.Visible = canAffordAnyUpgrade()
end

local function refreshGraphicsModal()
	local mode, activeTier, fps = FxController.getQualityState()
	graphicsTitleLabel.Text = Strings.get("Graphics_Title", currentLang)
	graphicsCloseBtn.Text = Strings.get("Hud_Close", currentLang)
	graphicsStatusLabel.Text = Strings.get("Graphics_CurrentTier", currentLang, {
		tier = Strings.get("Graphics_" .. activeTier, currentLang),
		fps = fps,
	})
	graphicsBtn.Text = Strings.get("Hud_Graphics", currentLang) .. ": " .. Strings.get("Graphics_" .. activeTier, currentLang)

	lastGraphicsFps = fps
	lastGraphicsTier = activeTier
	lastGraphicsMode = mode

	for optName, info in graphicsOptionBtns do
		info.btn.Text = Strings.get("Graphics_" .. optName, currentLang)
		local selected = (optName == mode)
		info.btn.BackgroundColor3 = if selected then PALETTE.Turmeric else UPGRADE_ROW
		info.btn.TextColor3 = if selected then PALETTE.Tamarind else PALETTE.KolamWhite
		info.stroke.Color = if selected then PALETTE.KolamWhite else UPGRADE_INK
	end
end

local function refreshGraphicsStatusIfChanged()
	local mode, activeTier, fps = FxController.getQualityState()
	if fps == lastGraphicsFps and activeTier == lastGraphicsTier and mode == lastGraphicsMode then
		return
	end
	lastGraphicsFps = fps
	lastGraphicsTier = activeTier
	lastGraphicsMode = mode
	graphicsStatusLabel.Text = Strings.get("Graphics_CurrentTier", currentLang, {
		tier = Strings.get("Graphics_" .. activeTier, currentLang),
		fps = fps,
	})
end

updateBottomLayout = function()
	local cam = workspace.CurrentCamera
	if not cam or not hotbarFrame or not upgradesToggleBtn or not uiScale or not hbLayout then
		return
	end
	local vx = cam.ViewportSize.X
	if vx <= 0 then
		return
	end
	local virtW = vx / math.max(0.5, uiScale.Scale)
	local visibleCount = 0
	for _, toolId in Config.TOOL_ORDER do
		local slot = hotbarSlots[toolId]
		if slot and slot.button.Visible then
			visibleCount += 1
		end
	end
	visibleCount = math.max(1, visibleCount)

	local availW = math.min(virtW - 32, 540)
	local centerX = virtW * 0.5

	local pad = 8
	local slotW = math.clamp(math.floor((availW - math.max(0, visibleCount - 1) * pad) / visibleCount), 40, 96)
	if slotW < 64 then
		pad = 4
		slotW = math.clamp(math.floor((availW - math.max(0, visibleCount - 1) * pad) / visibleCount), 40, 96)
	end

	hbLayout.Padding = UDim.new(0, pad)
	for _, toolId in Config.TOOL_ORDER do
		local slot = hotbarSlots[toolId]
		if slot then
			slot.button.Size = UDim2.new(0, slotW, 0, 66)
		end
	end

	local totalHotbarW = visibleCount * slotW + math.max(0, visibleCount - 1) * pad
	hotbarFrame.Size = UDim2.new(0, totalHotbarW, 0, 72)
	hotbarFrame.Position = UDim2.new(0, math.floor(centerX), 1, -14)

	if controlsHintLabel then
		local hintW = math.max(180, availW)
		controlsHintLabel.Size = UDim2.new(0, math.floor(hintW), 0, 20)
		controlsHintLabel.Position = UDim2.new(0, math.floor(centerX), 1, -90)
	end
end

local function refreshHotbar()
	local equipped = InputController.getEquippedTool()
	for i, toolId in Config.TOOL_ORDER do
		local slot = hotbarSlots[toolId]
		if slot then
			local unlocked = InputController.isToolUnlocked(toolId)
			slot.button.Visible = unlocked
			if unlocked then
				local isEquipped = (toolId == equipped)
				slot.nameLbl.Text = Strings.get("Tool_" .. toolId, currentLang)
				if toolId == "Cooker" then
					local charges = (localPlayer:GetAttribute("CookerCharges") or 0) :: number
					slot.badgeLbl.Text = string.format("%d • x%d", i, charges)
				else
					slot.badgeLbl.Text = tostring(i)
				end
				slot.button.BackgroundColor3 = if isEquipped then PALETTE.Turmeric else PALETTE.KolamWhite
				slot.stroke.Color = if isEquipped then PALETTE.BananaLeafDark else PALETTE.TerracottaDark
				slot.stroke.Thickness = if isEquipped then 3.5 else 2
			end
		end
	end
	updateBottomLayout()
end

local function refreshRunProgress()
	local eaten = (ReplicatedStorage:GetAttribute("RunEaten") or 0) :: number
	local goal = (ReplicatedStorage:GetAttribute("RunGoal") or Config.GOAL) :: number
	counterLabel.Text = Strings.get("Hud_PongalCounter", currentLang, {
		eaten = Format.number(eaten, currentLang),
		goal = Format.number(goal, currentLang),
	})
	local pct = math.clamp(eaten / math.max(1, goal), 0, 1)
	progressFill.Size = UDim2.fromScale(pct, 1)
end

local function refreshFloors()
	local floors = (ReplicatedStorage:GetAttribute("FloorsUncovered") or 1) :: number
	local pct = (ReplicatedStorage:GetAttribute("FloorProgress") or 0) :: number
	floorBadgeLabel.Text = Strings.get("Hud_FloorBadge", currentLang, { floor = floors, pct = pct })
end

local function refreshVayiru()
	local vayiru = (localPlayer:GetAttribute("Vayiru") or 0) :: number
	local vayiruMax = (localPlayer:GetAttribute("VayiruMax") or 300) :: number
	local perCell = math.max(1, (ReplicatedStorage:GetAttribute("PerCell") or 1) :: number)
	local isFull = vayiruMax > 0 and (vayiruMax - vayiru) < perCell
	local ratio = if isFull then 1 else math.clamp(vayiru / math.max(1, vayiruMax), 0, 1)
	vayiruBarFill.Size = UDim2.fromScale(ratio, 1)
	if isFull then
		vayiruBarFill.BackgroundColor3 = PALETTE.FullRed
		vayiruLabel.Text = Strings.get("Hud_Full", currentLang)
		vayiruLabel.TextColor3 = PALETTE.KolamWhite
	else
		-- Shown as a blood sugar reading; the bar warms from turmeric to orange during a sugar rush.
		local rush = ratio >= Config.SUGAR.RUSH_FRACTION
		vayiruBarFill.BackgroundColor3 = if rush then Color3.fromRGB(238, 120, 30) else PALETTE.Turmeric
		vayiruLabel.Text = Strings.get(if rush then "Hud_SugarRush" else "Hud_Vayiru", currentLang, {
			cur = Format.number(Config.sugarReading(vayiru, vayiruMax), currentLang),
		})
		vayiruLabel.TextColor3 = PALETTE.Tamarind
	end
end

local function refreshRupees()
	local rupees = (localPlayer:GetAttribute("Rupees") or 0) :: number
	rupeesLabel.Text = Strings.get("Hud_Rupees", currentLang, { amount = Format.number(rupees, currentLang) })
end

local function refreshCashMult()
	local mult = (localPlayer:GetAttribute("CashMult") or 1) :: number
	multLabel.Text = Strings.get("Hud_CashMult", currentLang, { mult = string.format("%.3g", mult) })
end

local function refreshThanga()
	local thanga = (localPlayer:GetAttribute("ThangaKaasu") or 0) :: number
	thangaLabel.Text = Strings.get("Hud_Thanga", currentLang, { amount = Format.number(thanga, currentLang) })
end

local function refreshKarumbu()
	local karumbu = (localPlayer:GetAttribute("Karumbu") or 0) :: number
	karumbuLabel.Text = Strings.get("Hud_Karumbu", currentLang, { amount = Format.number(karumbu, currentLang) })
end

local function refreshTimer(force: boolean)
	local runStart = (ReplicatedStorage:GetAttribute("RunStart") or 0) :: number
	local runState = ReplicatedStorage:GetAttribute("RunState")
	local stateKey: string
	local sec = 0
	if runStart > 0 and runState == "Playing" then
		stateKey = "Playing"
		sec = math.max(0, math.floor(workspace:GetServerTimeNow() - runStart))
	elseif (runState == "Complete" or runState == "Resetting") and lastRunResults then
		stateKey = "Complete"
		sec = math.max(0, math.floor(lastRunResults.time))
	else
		stateKey = "Idle"
		sec = 0
	end

	if not force and stateKey == lastDisplayedTimerKey and sec == lastDisplayedTimerSec then
		return
	end
	lastDisplayedTimerKey = stateKey
	lastDisplayedTimerSec = sec
	timerLabel.Text = if stateKey == "Idle" then "00:00" else Format.time(sec)
end

local function refreshFever(force: boolean)
	local feverUntil = (localPlayer:GetAttribute("NeiFeverUntil") or 0) :: number
	local feverRem = feverUntil - workspace:GetServerTimeNow()
	local isActive = feverRem > 0
	local sec = if isActive then math.ceil(feverRem) else 0

	if not force and isActive == lastDisplayedFeverVisible and (not isActive or sec == lastDisplayedFeverSec) then
		return
	end
	lastDisplayedFeverVisible = isActive
	lastDisplayedFeverSec = sec
	feverPill.Visible = isActive
	if isActive then
		feverPill.Text = Strings.get("Hud_NeiFeverActive", currentLang, { seconds = sec })
	end
end

local function refreshResultsText()
	if not lastRunResults then
		return
	end
	resultsTitleLbl.Text = Strings.get("Results_Title", currentLang)
	resultsSubLbl.Text = Strings.get("Results_Subtitle", currentLang)
	resultsBestLbl.Visible = lastRunResults.newBest
	resultsBestLbl.Text = Strings.get("Results_NewBest", currentLang)
	for key, row in resultsRows do
		row.name.Text = Strings.get(key, currentLang)
	end
	resultsRows.Results_Time.value.Text = Format.time(lastRunResults.time)
	resultsRows.Results_Eaten.value.Text = Format.number(lastRunResults.eaten, currentLang)
	resultsRows.Results_Thanga.value.Text = Strings.get("Results_ThangaValue", currentLang, { thanga = Format.number(lastRunResults.thanga, currentLang) })
	resultsResetLbl.Text = Strings.get("Results_Resetting", currentLang)
	resultsCloseBtn.Text = Strings.get("Hud_Close", currentLang)
end

local function refreshStaticLocalizedText()
	langBtn.Text = Strings.LANGUAGE_LABELS[currentLang]
	local caption = upgradesToggleBtn:FindFirstChild("Caption") :: TextLabel
	caption.Text = Strings.get("Hud_Upgrades", currentLang)
	local shopCaption = shopToggleBtn:FindFirstChild("Caption") :: TextLabel
	shopCaption.Text = Strings.get("Shop_Button", currentLang)
	musicBtn.Text = Strings.get(if Sfx.isMusicOn() then "Hud_MusicOn" else "Hud_MusicOff", currentLang)
	upgradesTitleLabel.Text = Strings.get("Hud_Upgrades", currentLang)
	upgradesCloseBtn.Text = Strings.get("Hud_Close", currentLang)
	syncingPill.Text = Strings.get("Hud_Syncing", currentLang)

	sprintBtn.Text = Strings.get(if InputController.isSprinting() then "Hud_SprintOn" else "Hud_SprintOff", currentLang)
	camBtn.Text = Strings.get(if InputController.isFirstPerson() then "Hud_Cam1P" else "Hud_Cam3P", currentLang)

	local isTouchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	controlsHintLabel.Text = Strings.get(if isTouchOnly then "Controls_Hint_Touch" else "Controls_Hint_PC", currentLang)

	refreshRunProgress()
	refreshFloors()
	refreshVayiru()
	refreshRupees()
	refreshCashMult()
	refreshThanga()
	refreshKarumbu()
	refreshTimer(true)
	refreshFever(true)
	refreshHotbar()
	refreshUpgradeCards()
	refreshGraphicsModal()
	refreshResultsText()
	for _, listener in languageListeners do
		task.spawn(listener)
	end
end

local function pushBanner(text: string, bgColor: Color3?)
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, 0, 0, 42)
	f.BackgroundColor3 = bgColor or PALETTE.Terracotta
	f.Parent = announceContainer
	addCorner(f, 10)
	addStroke(f, PALETTE.KolamWhite, 2)

	local lbl = makeTextLabel(f, {
		textSize = 19,
		size = UDim2.new(1, -16, 1, -6),
		pos = UDim2.fromOffset(8, 3),
		text = text,
		color = PALETTE.KolamWhite,
		font = FONT_BOLD,
	})
	lbl.TextWrapped = true

	table.insert(activeBanners, { frame = f, expiresAt = os.clock() + 3.8 })
	while #activeBanners > 3 do
		local oldest = table.remove(activeBanners, 1)
		if oldest then
			oldest.frame:Destroy()
		end
	end
end

-- Lift ride: the screen fades to black while the server moves you down a floor, then back.
local liftFade: Frame? = nil
local function playLiftFade(floor: number)
	if not screenGui then
		return
	end
	local fade = liftFade
	if not fade then
		local f = Instance.new("Frame")
		f.Name = "LiftFade"
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = Color3.fromRGB(20, 10, 4)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.ZIndex = 50
		f.Parent = screenGui
		liftFade = f
		fade = f
	end
	local frame = fade :: Frame
	local fadeIn = TweenService:Create(frame, TweenInfo.new(Config.LIFT_RIDE_SECONDS * 0.8), { BackgroundTransparency = 0 })
	fadeIn:Play()
	task.delay(Config.LIFT_RIDE_SECONDS + 0.35, function()
		TweenService:Create(frame, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		pushBanner(Strings.get("LiftRide", currentLang, { floor = floor }), PALETTE.Terracotta)
	end)
end

local function onAnnounce(key: string, args: { [string]: any }?)
	if key == "LiftRide" then
		playLiftFade(if args then tonumber(args.floor) or 1 else 1)
		return
	end
	local fmtArgs: { [string]: any } = {}
	if args then
		for k, v in args do
			fmtArgs[k] = v
		end
	end

	if key == "Deposit" and args then
		fmtArgs.rupees = Format.number(tonumber(args.rupees) or 0, currentLang)
		fmtArgs.pongal = Format.number(tonumber(args.pongal) or 0, currentLang)
	elseif key == "ShopThanks" and args and args.item then
		fmtArgs.item = Strings.get("Shop_" .. tostring(args.item) .. "_Name", currentLang)
	elseif key == "ShopFailed" and args and args.reason then
		fmtArgs.reason = Strings.get("ShopReason_" .. tostring(args.reason), currentLang)
	elseif (key == "UpgradeBought" or key == "UpgradeFailed") and args and args.id then
		local upgKey = "Upg_" .. tostring(args.id) .. "_Name"
		local localizedName = Strings.get(upgKey, currentLang)
		if localizedName ~= upgKey then
			fmtArgs.id = localizedName
		end
		if key == "UpgradeFailed" and args.reason then
			local reasonKey = "Reason_" .. tostring(args.reason)
			local localizedReason = Strings.get(reasonKey, currentLang)
			if localizedReason ~= reasonKey then
				fmtArgs.reason = localizedReason
			end
		end
	end

	local msg = Strings.get(key, currentLang, fmtArgs)
	local bg = PALETTE.Terracotta
	if key == "Deposit" or key == "UpgradeBought" or key == "ShopThanks" then
		bg = PALETTE.BananaLeaf
	elseif key == "NeiFever" or key == "VaultReady" or key == "PongaloPongal" or key == "AdminBroadcast" then
		bg = Color3.fromRGB(205, 130, 18)
	elseif key == "VayiruFull" or key == "UpgradeFailed" or key == "ShopFailed" then
		bg = PALETTE.FullRed
	end

	pushBanner(msg, bg)
end

local function onRunComplete(results: { time: number, eaten: number, thanga: number, newBest: boolean })
	lastRunResults = results
	refreshResultsText()
	resultsModal.Visible = true
	upgradesOpen = false
	upgradesModal.Visible = false
	graphicsOpen = false
	graphicsModal.Visible = false
	if shopHooks then
		shopHooks.close()
	end
end

local function buildUI()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("PongalHud")
	if existing then
		existing:Destroy()
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PongalHud"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	uiScale = Instance.new("UIScale")
	uiScale.Parent = screenGui
	updateScale()

	-- TOP BAR (Counter + Progress + Timer + Floor)
	local topPanel = Instance.new("Frame")
	topPanel.Size = UDim2.new(0.64, 0, 0, 62)
	local scoreLimit = Instance.new("UISizeConstraint")
	scoreLimit.MaxSize = Vector2.new(420, 62)
	scoreLimit.Parent = topPanel
	topPanel.Position = UDim2.new(0.5, 0, 0, 12)
	topPanel.AnchorPoint = Vector2.new(0.5, 0)
	topPanel.BackgroundColor3 = UPGRADE_INK
	topPanel.Active = true
	topPanel.Parent = screenGui
	stylePanel(topPanel, 16, Color3.fromRGB(255, 188, 59), 3)

	renderIcon(topPanel, "Pongal", UDim2.fromOffset(55, 55), UDim2.fromOffset(3, 3))
	counterLabel = makeTextLabel(topPanel, {
		textSize = 25,
		size = UDim2.new(0.72, -64, 0, 32),
		pos = UDim2.fromOffset(62, 3),
		text = "0 / 1,000,000",
		color = PALETTE.KolamWhite,
		alignX = Enum.TextXAlignment.Left,
	})

	timerLabel = makeTextLabel(topPanel, {
		textSize = 22,
		size = UDim2.new(0.25, 0, 0, 28),
		pos = UDim2.new(0.97, 0, 0, 6),
		anchor = Vector2.new(1, 0),
		text = "00:00",
		color = UPGRADE_GOLD,
		alignX = Enum.TextXAlignment.Right,
	})

	local progTrack = Instance.new("Frame")
	progTrack.Size = UDim2.new(0.71, -64, 0, 12)
	progTrack.Position = UDim2.fromOffset(62, 39)
	progTrack.BackgroundColor3 = PALETTE.BananaLeafDark
	progTrack.Parent = topPanel

	progressFill = Instance.new("Frame")
	progressFill.Size = UDim2.fromScale(0, 1)
	progressFill.BackgroundColor3 = PALETTE.Turmeric
	progressFill.Parent = progTrack
	styleMeter(progTrack, progressFill, 9, PALETTE.Tamarind, 1.5)

	floorBadgeLabel = makeTextLabel(topPanel, {
		textSize = 16,
		size = UDim2.new(0.25, 0, 0, 22),
		pos = UDim2.new(0.97, 0, 0, 34),
		anchor = Vector2.new(1, 0),
		text = "Floor 1/3",
		color = PALETTE.KolamCream,
		alignX = Enum.TextXAlignment.Right,
		font = FONT_MED,
	})

	-- TOP-RIGHT UTILITY BUTTONS
	local actionRail = Instance.new("Frame")
	actionRail.Name = "Actions"
	actionRail.Position = UDim2.new(0, 16, 0.5, 0)
	actionRail.AnchorPoint = Vector2.new(0, 0.5)
	actionRail.Size = UDim2.fromOffset(88, 236)
	actionRail.BackgroundTransparency = 1
	actionRail.Parent = screenGui

	local menuBtn = makeChunkyButton(actionRail, {
		size = UDim2.new(1, 0, 0, 64), pos = UDim2.fromOffset(0, 168),
		bg = Color3.fromRGB(57, 137, 222), text = "", corner = 16,
	})
	menuBtn.Name = "Controls"
	local function iconBar(parent: GuiObject, x: number, y: number, w: number, h: number, angle: number)
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(0.5, x, 0, y)
		bar.Size = UDim2.fromOffset(w, h)
		bar.Rotation = angle
		bar.BackgroundColor3 = Color3.new(1, 1, 1)
		bar.BorderSizePixel = 0
		addCorner(bar, 3)
		bar.Parent = parent
	end
	for i, offset in { -8, 8, -4 } do
		local y = 17 + (i - 1) * 14
		iconBar(menuBtn, 0, y, 39, 4, 0)
		iconBar(menuBtn, offset, y, 8, 12, 0)
	end
	local topRight = Instance.new("Frame")
	topRight.Name = "ControlsDrawer"
	topRight.Position = UDim2.new(1, 10, 0.5, 0)
	topRight.AnchorPoint = Vector2.new(0, 0.5)
	topRight.Size = UDim2.fromOffset(176, 243)
	topRight.BackgroundColor3 = UPGRADE_INK
	topRight.ZIndex = 5
	topRight.Visible = false
	topRight.Parent = actionRail
	addCorner(topRight, 12)
	local function drawerButton(y: number, color: Color3)
		local button = makeChunkyButton(topRight, {
			size = UDim2.new(1, -16, 0, 39), pos = UDim2.fromOffset(8, y),
			bg = color, corner = 6,
		})
		return button
	end
	langBtn = drawerButton(8, UPGRADE_ROW)
	graphicsBtn = drawerButton(55, UPGRADE_ACCENT)
	sprintBtn = drawerButton(102, PALETTE.BananaLeafDark)
	camBtn = drawerButton(149, UPGRADE_ROW)
	musicBtn = drawerButton(196, PALETTE.BananaLeafDark)
	table.insert(connections, menuBtn.Activated:Connect(function()
		topRight.Visible = not topRight.Visible
	end))

	-- ANNOUNCE BANNER STACK
	announceContainer = Instance.new("Frame")
	announceContainer.Size = UDim2.new(0.46, 0, 0, 150)
	announceContainer.Position = UDim2.new(0.5, 0, 0, 96)
	announceContainer.AnchorPoint = Vector2.new(0.5, 0)
	announceContainer.BackgroundTransparency = 1
	announceContainer.Parent = screenGui

	local bannerLayout = Instance.new("UIListLayout")
	bannerLayout.Padding = UDim.new(0, 6)
	bannerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bannerLayout.Parent = announceContainer

	-- SYNCING PILL
	syncingPill = makeTextLabel(screenGui, {
		textSize = 18,
		size = UDim2.new(0, 260, 0, 36),
		pos = UDim2.new(0.5, 0, 0.25, 0),
		anchor = Vector2.new(0.5, 0.5),
		text = "Serving fresh pongal...",
		color = PALETTE.KolamWhite,
	})
	syncingPill.BackgroundColor3 = PALETTE.TerracottaDark
	syncingPill.BackgroundTransparency = 0.1
	addCorner(syncingPill, 10)

	-- BOTTOM-LEFT: VAYIRU + CURRENCIES
	local leftCard = Instance.new("Frame")
	leftCard.Size = UDim2.new(0.36, -12, 0, 140)
	local walletLimit = Instance.new("UISizeConstraint")
	walletLimit.MaxSize = Vector2.new(212, 140)
	walletLimit.Parent = leftCard
	leftCard.Position = UDim2.new(1, -16, 0.5, 0)
	leftCard.AnchorPoint = Vector2.new(1, 0.5)
	leftCard.BackgroundColor3 = PALETTE.KolamWhite
	leftCard.Active = true
	leftCard.Parent = screenGui
	leftCard.BackgroundColor3 = UPGRADE_INK
	leftCard.BackgroundTransparency = 0.05
	addCorner(leftCard, 14)
	leftCard.Active = false

	local vayiruTrack = Instance.new("Frame")
	vayiruTrack.Size = UDim2.new(1, -12, 0, 29)
	vayiruTrack.Position = UDim2.fromOffset(6, 6)
	vayiruTrack.BackgroundColor3 = PALETTE.KolamCream
	vayiruTrack.Parent = leftCard

	vayiruBarFill = Instance.new("Frame")
	vayiruBarFill.Size = UDim2.fromScale(0, 1)
	vayiruBarFill.BackgroundColor3 = PALETTE.Turmeric
	vayiruBarFill.Parent = vayiruTrack
	styleMeter(vayiruTrack, vayiruBarFill, 10, PALETTE.TerracottaDark, 2)

	vayiruLabel = makeTextLabel(vayiruTrack, {
		textSize = 18,
		size = UDim2.new(1, -10, 1, -4),
		pos = UDim2.fromOffset(5, 2),
		text = "Sugar: 90 mg/dL",
		color = PALETTE.Tamarind,
		zIndex = 2,
	})

	local function walletRow(y: number, kind: string, color: Color3)
		renderIcon(leftCard, kind, UDim2.fromOffset(34, 28), UDim2.fromOffset(6, y))
		return makeTextLabel(leftCard, {
			size = UDim2.new(1, -52, 0, 24), pos = UDim2.fromOffset(43, y+2),
			color = color, alignX = Enum.TextXAlignment.Left, font = FONT_MED,
		})
	end
	rupeesLabel = walletRow(39, "Rupees", Color3.fromRGB(174, 245, 211))
	rupeesLabel.Size = UDim2.new(0.5, -36, 0, 24)
	multLabel = makeTextLabel(leftCard, {
		textSize = 15,
		size = UDim2.new(0.49, -8, 0, 20), pos = UDim2.new(0.51, 0, 0, 44),
		color = PALETTE.KolamCream, alignX = Enum.TextXAlignment.Right, font = FONT_MED,
	})
	thangaLabel = walletRow(73, "Coins", UPGRADE_GOLD)
	karumbuLabel = walletRow(105, "Cane", Color3.fromRGB(216, 237, 152))

	feverPill = makeTextLabel(leftCard, {
		textSize = 17,
		size = UDim2.new(1, -20, 0, 26),
		pos = UDim2.fromOffset(0, 144),
		text = "NEI FEVER!",
		color = PALETTE.Tamarind,
	})
	feverPill.BackgroundColor3 = PALETTE.TurmericBright
	feverPill.BackgroundTransparency = 0
	feverPill.Visible = false
	addCorner(feverPill, 8)
	addStroke(feverPill, PALETTE.Terracotta, 1.5)

	-- BOTTOM-CENTER: TOOL HOTBAR & HINT
	hotbarFrame = Instance.new("Frame")
	hotbarFrame.Size = UDim2.new(0.42, 0, 0, 72)
	hotbarFrame.Position = UDim2.new(0.5, 0, 1, -14)
	hotbarFrame.AnchorPoint = Vector2.new(0.5, 1)
	hotbarFrame.BackgroundTransparency = 1
	hotbarFrame.Parent = screenGui

	hbLayout = Instance.new("UIListLayout")
	hbLayout.FillDirection = Enum.FillDirection.Horizontal
	hbLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	hbLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	hbLayout.Padding = UDim.new(0, 8)
	hbLayout.Parent = hotbarFrame

	for i, toolId in Config.TOOL_ORDER do
		local slotBtn, slotStroke = makeChunkyButton(hotbarFrame, {
			size = UDim2.new(0, 96, 0, 66),
			bg = PALETTE.KolamWhite,
			text = "",
			textColor = PALETTE.Tamarind,
			corner = 12,
		})
		renderIcon(slotBtn, toolId, UDim2.new(1, -10, 0, 44), UDim2.fromOffset(5, 0))
		local badge = makeTextLabel(slotBtn, {
			textSize = 12,
			size = UDim2.new(0.28, 0, 0, 16),
			pos = UDim2.fromOffset(4, 4),
			text = tostring(i),
			color = PALETTE.Terracotta,
			alignX = Enum.TextXAlignment.Left,
			font = FONT_MED,
		})
		local nameLbl = makeTextLabel(slotBtn, {
			textSize = 16,
			size = UDim2.new(1, -8, 0, 20),
			pos = UDim2.fromOffset(4, 44),
			text = toolId,
			color = PALETTE.Tamarind,
		})

		table.insert(connections, slotBtn.Activated:Connect(function()
			InputController.equipTool(toolId)
		end))

		hotbarSlots[toolId] = {
			button = slotBtn,
			stroke = slotStroke,
			nameLbl = nameLbl,
			badgeLbl = badge,
		}
	end

	controlsHintLabel = makeTextLabel(screenGui, {
		textSize = 15,
		size = UDim2.new(0.48, 0, 0, 20),
		pos = UDim2.new(0.5, 0, 1, -90),
		anchor = Vector2.new(0.5, 1),
		text = "",
		color = PALETTE.KolamWhite,
		font = FONT_MED,
	})
	controlsHintLabel.BackgroundTransparency = 0.12
	controlsHintLabel.BackgroundColor3 = UPGRADE_INK
	addCorner(controlsHintLabel, 8)

	-- RIGHT-SIDE: UPGRADES TOGGLE BUTTON
	upgradesToggleBtn = makeChunkyButton(actionRail, {
		size = UDim2.new(1, 0, 0, 74),
		pos = UDim2.fromOffset(0, 84),
		bg = Color3.fromRGB(18, 157, 104),
		strokeColor = PALETTE.BananaLeafDark,
		strokeWidth = 3,
		text = "",
		corner = 14,
	})

	local upgradeCaption = makeTextLabel(upgradesToggleBtn, {
		textSize = 17,
		size = UDim2.new(1, -6, 0, 23), pos = UDim2.fromOffset(3, 47),
		color = Color3.new(1, 1, 1),
	})
	upgradeCaption.Name = "Caption"
	for _, y in { 17, 30 } do
		iconBar(upgradesToggleBtn, -8, y, 23, 8, -32)
		iconBar(upgradesToggleBtn, 8, y, 23, 8, 32)
	end

	-- SHOP BUTTON (Robux shop, above Upgrades)
	shopToggleBtn = makeChunkyButton(actionRail, {
		size = UDim2.new(1, 0, 0, 74),
		pos = UDim2.fromOffset(0, 0),
		bg = Color3.fromRGB(240, 168, 24),
		strokeColor = Color3.fromRGB(150, 84, 10),
		strokeWidth = 3,
		text = "",
		corner = 14,
	})
	shopToggleBtn.Name = "Shop"
	local shopGlyph = makeTextLabel(shopToggleBtn, {
		textSize = 34,
		size = UDim2.new(1, -20, 0, 38), pos = UDim2.fromOffset(10, 6),
		color = Color3.new(1, 1, 1), text = utf8.char(0xE002),
	})
	shopGlyph.Name = "Glyph"
	local shopCaption = makeTextLabel(shopToggleBtn, {
		textSize = 17,
		size = UDim2.new(1, -6, 0, 23), pos = UDim2.fromOffset(3, 47),
		color = Color3.new(1, 1, 1),
	})
	shopCaption.Name = "Caption"

	upgradesDot = Instance.new("Frame")
	upgradesDot.Size = UDim2.fromOffset(16, 16)
	upgradesDot.Position = UDim2.new(1, -4, 0, -4)
	upgradesDot.AnchorPoint = Vector2.new(0.5, 0.5)
	upgradesDot.BackgroundColor3 = PALETTE.TurmericBright
	upgradesDot.Visible = false
	upgradesDot.Parent = upgradesToggleBtn
	addCorner(upgradesDot, 8)
	addStroke(upgradesDot, PALETTE.TerracottaDark, 2)

	-- UPGRADES MODAL
	upgradesModal, upgradesTitleLabel, upgradesCloseBtn =
		makeWindow("Upgrades", UDim2.fromScale(0.9, 0.78), Vector2.new(720, 620), 10)

	local tabsRow = Instance.new("Frame")
	tabsRow.Size = UDim2.new(0.22, -10, 1, -74)
	tabsRow.Position = UDim2.fromOffset(10, 68)
	tabsRow.BackgroundTransparency = 1
	tabsRow.ZIndex = 11
	tabsRow.Parent = upgradesModal

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Vertical
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabsRow

	for index, tabName in { "Vayiru", "Spoon", "Kadai", "Anda" } do
		local tBtn, tStroke = makeChunkyButton(tabsRow, {
			size = UDim2.new(1, 0, 0.22, -4),
			bg = UPGRADE_ROW,
			strokeColor = UPGRADE_INK,
			text = "",
			textColor = PALETTE.Tamarind,
			corner = 10,
			zIndex = 11,
		})
		tBtn.LayoutOrder = index
		tBtn.Name = tabName
		renderIcon(tBtn, tabName, UDim2.fromScale(0.84, 0.90), UDim2.fromScale(0.08, 0.05))
		table.insert(connections, tBtn.Activated:Connect(function()
			activeUpgradeTab = tabName
			refreshUpgradeCards()
		end))
		tabButtons[tabName] = { btn = tBtn, stroke = tStroke }
	end

	upgradesScroll = Instance.new("ScrollingFrame")
	upgradesScroll.Size = UDim2.new(0.78, -22, 1, -80)
	upgradesScroll.Position = UDim2.new(0.22, 10, 0, 68)
	upgradesScroll.BackgroundTransparency = 1
	upgradesScroll.ScrollBarThickness = 8
	upgradesScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	upgradesScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	upgradesScroll.ZIndex = 11
	upgradesScroll.Parent = upgradesModal

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.Padding = UDim.new(0, 10)
	cardLayout.Parent = upgradesScroll

	for _, id in Config.UPGRADE_ORDER do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -10, 0, 86)
		card.Name = id
		card.BackgroundColor3 = UPGRADE_ROW
		card.ZIndex = 12
		card.Parent = upgradesScroll
		addCorner(card, 12)
		addStroke(card, UPGRADE_INK, 2)
		addUpgradeArt(card, UPGRADE_ART.Row, 12, 0.65)

		local titleLbl = makeTextLabel(card, {
			textSize = 20,
			size = UDim2.new(0.45, 0, 0, 26),
			pos = UDim2.fromOffset(12, 6),
			text = id,
			color = PALETTE.KolamWhite,
			alignX = Enum.TextXAlignment.Left,
			zIndex = 13,
		})
		local lvlLbl = makeTextLabel(card, {
			textSize = 16,
			size = UDim2.new(0.2, 0, 0, 22),
			pos = UDim2.new(0.46, 0, 0, 8),
			text = "Lv.0",
			color = UPGRADE_GOLD,
			alignX = Enum.TextXAlignment.Left,
			font = FONT_MED,
			zIndex = 13,
		})
		local descLbl = makeTextLabel(card, {
			textSize = 16,
			size = UDim2.new(0.7, -24, 0, 22),
			pos = UDim2.fromOffset(12, 34),
			text = "",
			color = PALETTE.KolamWhite,
			alignX = Enum.TextXAlignment.Left,
			font = FONT_MED,
			zIndex = 13,
		})
		local statLbl = makeTextLabel(card, {
			textSize = 16,
			size = UDim2.new(0.7, -24, 0, 22),
			pos = UDim2.fromOffset(12, 58),
			text = "",
			color = UPGRADE_GOLD,
			alignX = Enum.TextXAlignment.Left,
			zIndex = 13,
		})
		local buyBtn = makeChunkyButton(card, {
			size = UDim2.new(0.3, -12, 0, 58),
			pos = UDim2.new(1, -10, 0.5, 0),
			anchor = Vector2.new(1, 0.5),
			bg = PALETTE.BananaLeafDark,
			strokeColor = UPGRADE_INK,
			text = "Buy",
			corner = 10,
			zIndex = 13,
		})

		table.insert(connections, buyBtn.Activated:Connect(function()
			if buyBtn.Active then
				Net.get("BuyUpgrade"):FireServer(id)
			end
		end))

		upgradeCards[id] = {
			frame = card,
			titleLbl = titleLbl,
			descLbl = descLbl,
			lvlLbl = lvlLbl,
			statLbl = statLbl,
			buyBtn = buyBtn,
		}
	end

	-- GRAPHICS MODAL
	graphicsModal, graphicsTitleLabel, graphicsCloseBtn =
		makeWindow("Graphics", UDim2.new(0.9, 0, 0, 166), Vector2.new(580, 166), 15)

	local gList = Instance.new("Frame")
	gList.Size = UDim2.new(1, -28, 0, 46)
	gList.Position = UDim2.fromOffset(14, WINDOW_TOP + 6)
	gList.BackgroundTransparency = 1
	gList.ZIndex = 16
	gList.Parent = graphicsModal

	local gLayout = Instance.new("UIGridLayout")
	gLayout.CellSize = UDim2.new(0.2, -7, 1, 0)
	gLayout.CellPadding = UDim2.fromOffset(8, 8)
	gLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gLayout.Parent = gList

	graphicsStatusLabel = makeTextLabel(graphicsModal, {
		textSize = 17,
		size = UDim2.new(1, -28, 0, 24),
		pos = UDim2.fromOffset(14, 128),
		color = PALETTE.KolamCream,
		font = FONT_MED,
		zIndex = 16,
	})

	for index, optName in { "Auto", "Low", "Medium", "High", "Ultra" } do
		local gBtn, gStroke = makeChunkyButton(gList, {
			size = UDim2.fromScale(1, 1),
			bg = UPGRADE_ROW,
			strokeColor = UPGRADE_INK,
			strokeWidth = 2,
			text = optName,
			corner = 10,
			zIndex = 16,
		})
		gBtn.LayoutOrder = index
		table.insert(connections, gBtn.Activated:Connect(function()
			FxController.setQualityMode(optName)
			refreshGraphicsModal()
		end))
		graphicsOptionBtns[optName] = { btn = gBtn, stroke = gStroke }
	end

	-- RESULTS MODAL ("PONGALO PONGAL!")
	-- The panel grows with its rows, so there is no hole when "NEW BEST TIME!" is hidden.
	resultsModal = makePanel("Results", UDim2.new(0.9, 0, 0, 0), Vector2.new(560, 620), 20)
	resultsModal.AutomaticSize = Enum.AutomaticSize.Y
	resultsModal.Position = UDim2.new(0.5, 0, 0.5, 18) -- clear of the announcement banners above it
	local resultsPad = Instance.new("UIPadding")
	resultsPad.PaddingTop = UDim.new(0, 18)
	resultsPad.PaddingBottom = UDim.new(0, 20)
	resultsPad.PaddingLeft = UDim.new(0, 28)
	resultsPad.PaddingRight = UDim.new(0, 28)
	resultsPad.Parent = resultsModal
	local resultsLayout = Instance.new("UIListLayout")
	resultsLayout.Padding = UDim.new(0, 10)
	resultsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	resultsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	resultsLayout.Parent = resultsModal

	resultsTitleLbl = makeTextLabel(resultsModal, {
		font = FONT_TITLE,
		textSize = 40,
		size = UDim2.new(1, 0, 0, 48),
		color = UPGRADE_GOLD,
		zIndex = 21,
	})
	resultsTitleLbl.LayoutOrder = 1
	resultsSubLbl = makeTextLabel(resultsModal, {
		textSize = 20,
		size = UDim2.new(1, 0, 0, 26),
		color = PALETTE.KolamWhite,
		font = FONT_MED,
		zIndex = 21,
	})
	resultsSubLbl.LayoutOrder = 2
	resultsBestLbl = makeTextLabel(resultsModal, {
		textSize = 20,
		size = UDim2.fromOffset(240, 36),
		color = PALETTE.Tamarind,
		zIndex = 21,
	})
	resultsBestLbl.LayoutOrder = 3
	resultsBestLbl.BackgroundColor3 = PALETTE.Turmeric
	resultsBestLbl.BackgroundTransparency = 0
	addCorner(resultsBestLbl, 10)
	addStroke(resultsBestLbl, UPGRADE_INK, 2)

	for index, key in { "Results_Time", "Results_Eaten", "Results_Thanga" } do
		local row = Instance.new("Frame")
		row.Name = key
		row.Size = UDim2.new(1, 0, 0, 44)
		row.BackgroundColor3 = UPGRADE_ROW
		row.LayoutOrder = 3 + index
		row.ZIndex = 21
		row.Parent = resultsModal
		addCorner(row, 10)
		addStroke(row, UPGRADE_INK, 2)
		resultsRows[key] = {
			name = makeTextLabel(row, {
				textSize = 20,
				size = UDim2.new(0.45, -14, 1, 0),
				pos = UDim2.fromOffset(14, 0),
				color = PALETTE.KolamWhite,
				font = FONT_MED,
				alignX = Enum.TextXAlignment.Left,
				zIndex = 22,
			}),
			value = makeTextLabel(row, {
				textSize = 22,
				size = UDim2.new(0.55, -14, 1, 0),
				pos = UDim2.fromScale(0.45, 0),
				color = UPGRADE_GOLD,
				alignX = Enum.TextXAlignment.Right,
				zIndex = 22,
			}),
		}
	end

	resultsResetLbl = makeTextLabel(resultsModal, {
		textSize = 17,
		size = UDim2.new(1, 0, 0, 24),
		color = PALETTE.KolamCream,
		font = FONT_MED,
		zIndex = 21,
	})
	resultsResetLbl.LayoutOrder = 7
	resultsCloseBtn = makeChunkyButton(resultsModal, {
		size = UDim2.fromOffset(140, 40),
		bg = CLOSE_RED,
		strokeColor = UPGRADE_INK,
		strokeWidth = 2,
		text = "Close",
		corner = 10,
		zIndex = 21,
	})
	resultsCloseBtn.LayoutOrder = 8

	-- BUTTON WIRING
	table.insert(connections, langBtn.Activated:Connect(function()
		currentLang = Strings.nextLanguage(currentLang)
		FxController.setLanguage(currentLang)
		refreshStaticLocalizedText()
	end))

	table.insert(connections, graphicsBtn.Activated:Connect(function()
		topRight.Visible = false
		graphicsOpen = not graphicsOpen
		graphicsModal.Visible = graphicsOpen
		if graphicsOpen then
			upgradesOpen = false
			upgradesModal.Visible = false
			if shopHooks then
				shopHooks.close()
			end
			refreshGraphicsModal()
		end
	end))

	table.insert(connections, graphicsCloseBtn.Activated:Connect(function()
		graphicsOpen = false
		graphicsModal.Visible = false
	end))

	table.insert(connections, upgradesToggleBtn.Activated:Connect(function()
		topRight.Visible = false
		upgradesOpen = not upgradesOpen
		upgradesModal.Visible = upgradesOpen
		if upgradesOpen then
			graphicsOpen = false
			graphicsModal.Visible = false
			if shopHooks then
				shopHooks.close()
			end
			refreshUpgradeCards()
		end
	end))

	table.insert(connections, upgradesCloseBtn.Activated:Connect(function()
		upgradesOpen = false
		upgradesModal.Visible = false
	end))

	table.insert(connections, sprintBtn.Activated:Connect(function()
		InputController.toggleSprint()
	end))

	table.insert(connections, camBtn.Activated:Connect(function()
		InputController.toggleFirstPerson()
	end))

	table.insert(connections, musicBtn.Activated:Connect(function()
		Sfx.setMusic(not Sfx.isMusicOn())
		musicBtn.Text = Strings.get(if Sfx.isMusicOn() then "Hud_MusicOn" else "Hud_MusicOff", currentLang)
		musicBtn.BackgroundColor3 = if Sfx.isMusicOn() then PALETTE.BananaLeafDark else UPGRADE_ROW
	end))

	table.insert(connections, shopToggleBtn.Activated:Connect(function()
		topRight.Visible = false
		if upgradesOpen then
			upgradesOpen = false
			upgradesModal.Visible = false
		end
		graphicsOpen = false
		graphicsModal.Visible = false
		if shopHooks then
			shopHooks.toggle()
		end
	end))

	table.insert(connections, resultsCloseBtn.Activated:Connect(function()
		resultsModal.Visible = false
	end))
end

local function bindAttributes()
	local function onPlayerAttrChanged(attrName: string)
		if attrName == "Vayiru" or attrName == "VayiruMax" then
			refreshVayiru()
		elseif attrName == "Rupees" then
			refreshRupees()
			if upgradesOpen then
				refreshUpgradeCards()
			else
				upgradesDot.Visible = canAffordAnyUpgrade()
			end
		elseif attrName == "CashMult" then
			refreshCashMult()
		elseif attrName == "ThangaKaasu" then
			refreshThanga()
		elseif attrName == "Karumbu" then
			refreshKarumbu()
		elseif attrName == "EquippedTool" or attrName == "CookerCharges" then
			refreshHotbar()
		elseif attrName == "NeiFeverUntil" then
			refreshFever(true)
		elseif string.sub(attrName, 1, 4) == "Lvl_" then
			if upgradesOpen then
				refreshUpgradeCards()
			else
				upgradesDot.Visible = canAffordAnyUpgrade()
			end
			if string.sub(attrName, 1, 11) == "Lvl_Unlock_" then
				refreshHotbar()
			end
		end
	end
	table.insert(connections, localPlayer.AttributeChanged:Connect(onPlayerAttrChanged))
	table.insert(connections, ReplicatedStorage.AttributeChanged:Connect(function(attrName: string)
		if attrName == "RunState" then
			local st = ReplicatedStorage:GetAttribute("RunState")
			if st == "Playing" then
				resultsModal.Visible = false
			end
			refreshTimer(true)
		elseif attrName == "RunEaten" or attrName == "RunGoal" then
			refreshRunProgress()
		elseif attrName == "FloorsUncovered" or attrName == "FloorProgress" then
			refreshFloors()
		elseif attrName == "RunStart" then
			refreshTimer(true)
		elseif attrName == "PerCell" then
			refreshVayiru()
		end
	end))
end

function Hud.init()
	buildUI()
	bindAttributes()

	InputController.setCallbacks({
		onToolChanged = function()
			refreshHotbar()
		end,
		onSprintChanged = function(sprinting: boolean)
			sprintBtn.Text = Strings.get(if sprinting then "Hud_SprintOn" else "Hud_SprintOff", currentLang)
			sprintBtn.BackgroundColor3 = if sprinting then PALETTE.BananaLeaf else PALETTE.BananaLeafDark
		end,
		onCameraModeChanged = function(is1P: boolean)
			camBtn.Text = Strings.get(if is1P then "Hud_Cam1P" else "Hud_Cam3P", currentLang)
		end,
	})

	table.insert(connections, Net.get("Announce").OnClientEvent:Connect(onAnnounce))
	table.insert(connections, Net.get("RunComplete").OnClientEvent:Connect(onRunComplete))

	local cam = workspace.CurrentCamera
	if cam then
		table.insert(connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale))
	end

	refreshStaticLocalizedText()
end

function Hud.step()
	-- Syncing status
	local isSyncing = not PileRenderer.isReady()
	if isSyncing ~= lastSyncingVisible then
		lastSyncingVisible = isSyncing
		syncingPill.Visible = isSyncing
	end

	-- Timer, fever countdown, and FPS readout only reformat when the displayed value changes
	refreshTimer(false)
	refreshFever(false)

	if graphicsOpen then
		refreshGraphicsStatusIfChanged()
	end

	-- Expire old announce banners
	local now = os.clock()
	for i = #activeBanners, 1, -1 do
		if now >= activeBanners[i].expiresAt then
			activeBanners[i].frame:Destroy()
			table.remove(activeBanners, i)
		end
	end
end

-- True while a menu that needs a free cursor is open (used by MouseLock).
function Hud.isModalOpen(): boolean
	return (upgradesModal ~= nil and upgradesModal.Visible)
		or (shopHooks ~= nil and shopHooks.isOpen())
		or (graphicsModal ~= nil and graphicsModal.Visible)
		or (resultsModal ~= nil and resultsModal.Visible)
end

function Hud.getLanguage(): string
	return currentLang
end

function Hud.onLanguageChanged(fn: () -> ())
	table.insert(languageListeners, fn)
end

-- Shared with ShopUI, so the shop is the same window with the same icons.
Hud.makeWindow = makeWindow
Hud.renderIcon = renderIcon
Hud.WINDOW_TOP = WINDOW_TOP

function Hud.getScreenGui(): ScreenGui
	return screenGui
end

function Hud.getUpgradesButton(): GuiObject
	return upgradesToggleBtn
end

function Hud.setShop(hooks: ShopHooks)
	shopHooks = hooks
end

function Hud.onTierChanged()
	-- FxController.init() reports the first tier before Hud.init() has built the UI.
	if not graphicsTitleLabel then
		return
	end
	refreshGraphicsModal()
end

function Hud.destroy()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	if screenGui then
		screenGui:Destroy()
	end
end

return Hud
