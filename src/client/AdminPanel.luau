--!strict
-- Admin Panel client UI for Eat 1 Million Pongal.
-- Clean dark-tamarind console layout, uniform typography (no TextScaled buttons),
-- visible & interactive only when the server sets IsAdmin = true on LocalPlayer.
-- Toggle via top-left "Admin · F2" pill or F2 key.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Fonts = require(Shared:WaitForChild("Fonts"))

local Format = require(script.Parent:WaitForChild("Format"))

local AdminPanel = {}

-- Cohesive dark-console palette with subtle warm-tamarind undertones
local THEME = {
	Bg = Color3.fromRGB(24, 20, 18),
	Sidebar = Color3.fromRGB(18, 15, 13),
	Surface = Color3.fromRGB(34, 28, 24),
	Control = Color3.fromRGB(48, 40, 34),
	ControlHover = Color3.fromRGB(62, 52, 44),
	InputBg = Color3.fromRGB(16, 13, 11),
	Border = Color3.fromRGB(68, 56, 48),
	Text = Color3.fromRGB(245, 239, 228),
	Muted = Color3.fromRGB(166, 154, 142),
	Accent = Color3.fromRGB(244, 180, 26), -- Turmeric
	AccentText = Color3.fromRGB(28, 20, 14),
	Success = Color3.fromRGB(46, 125, 50), -- Banana leaf
	Danger = Color3.fromRGB(178, 52, 48),
}

local FONT_BOLD = Fonts.Strong
local FONT_MED = Fonts.Body
local FONT_MONO = Fonts.Mono

local localPlayer = Players.LocalPlayer
local connections: { RBXScriptConnection } = {}
local targetAttrConns: { RBXScriptConnection } = {}

local screenGui: ScreenGui
local uiScale: UIScale
local toggleBtn: TextButton
local modal: Frame
local sidebarStatusLbl: TextLabel
local toastBar: TextLabel
local toastExpiresAt = 0

local activeTab = "Match"
local selectedTarget: number | "all" = localPlayer.UserId
local selectedCurrency = "Rupees"

local tabPages: { [string]: ScrollingFrame } = {}
local tabNavBtns: { [string]: { btn: TextButton, bar: Frame } } = {}

-- Dynamic refs
local statCards: { state: TextLabel, pongal: TextLabel, floor: TextLabel, perCell: TextLabel }
local progressBox: TextBox
local broadcastBox: TextBox

local targetBar: ScrollingFrame
local targetChips: { [string]: { btn: TextButton, stroke: UIStroke } } = {}
local inspectorValues: { [string]: TextLabel } = {}
local currencyChips: { [string]: { btn: TextButton, stroke: UIStroke } } = {}
local currencyAmountBox: TextBox
local toolBtns: { [string]: { btn: TextButton, stroke: UIStroke } } = {}

local speedBox: TextBox
local godmodeBtn: TextButton
local diagLbl: TextLabel
local logList: ScrollingFrame
local logEntries: { { time: number, admin: string, action: string, detail: string } } = {}

local function corner(parent: GuiObject, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
end

local function stroke(parent: GuiObject, color: Color3, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function makeLabel(parent: GuiObject, props: {
	size: UDim2,
	pos: UDim2?,
	anchor: Vector2?,
	text: string?,
	color: Color3?,
	font: Font?,
	textSize: number?,
	alignX: Enum.TextXAlignment?,
	zIndex: number?,
}): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = props.size
	if props.pos then l.Position = props.pos end
	if props.anchor then l.AnchorPoint = props.anchor end
	l.BackgroundTransparency = 1
	l.Text = props.text or ""
	l.TextColor3 = props.color or THEME.Text
	l.FontFace = props.font or FONT_MED
	l.TextSize = props.textSize or 14
	l.TextXAlignment = props.alignX or Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	if props.zIndex then l.ZIndex = props.zIndex end
	l.Parent = parent
	return l
end

local function makeButton(parent: GuiObject, props: {
	size: UDim2,
	pos: UDim2?,
	anchor: Vector2?,
	bg: Color3?,
	strokeColor: Color3?,
	text: string?,
	textColor: Color3?,
	textSize: number?,
	font: Font?,
	cornerPx: number?,
	zIndex: number?,
}): (TextButton, UIStroke)
	local b = Instance.new("TextButton")
	b.Size = props.size
	if props.pos then b.Position = props.pos end
	if props.anchor then b.AnchorPoint = props.anchor end
	b.BackgroundColor3 = props.bg or THEME.Control
	b.AutoButtonColor = true
	b.FontFace = props.font or FONT_BOLD
	b.TextSize = props.textSize or 13
	b.Text = props.text or ""
	b.TextColor3 = props.textColor or THEME.Text
	b.TextTruncate = Enum.TextTruncate.AtEnd
	if props.zIndex then b.ZIndex = props.zIndex end
	b.Parent = parent
	corner(b, props.cornerPx or 6)
	local s = stroke(b, props.strokeColor or THEME.Border, 1)
	return b, s
end

local function makeInput(parent: GuiObject, props: {
	size: UDim2,
	pos: UDim2?,
	anchor: Vector2?,
	placeholder: string,
	text: string?,
	zIndex: number?,
}): TextBox
	local tb = Instance.new("TextBox")
	tb.Size = props.size
	if props.pos then tb.Position = props.pos end
	if props.anchor then tb.AnchorPoint = props.anchor end
	tb.BackgroundColor3 = THEME.InputBg
	tb.TextColor3 = THEME.Text
	tb.PlaceholderColor3 = THEME.Muted
	tb.PlaceholderText = props.placeholder
	tb.Text = props.text or ""
	tb.ClearTextOnFocus = false
	tb.FontFace = FONT_MED
	tb.TextSize = 14
	tb.TextXAlignment = Enum.TextXAlignment.Left
	tb.ClipsDescendants = true
	if props.zIndex then tb.ZIndex = props.zIndex end
	tb.Parent = parent
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = tb
	corner(tb, 6)
	stroke(tb, THEME.Border, 1)
	return tb
end

local function makeSection(parent: GuiObject, title: string, height: number, order: number, zIndex: number): Frame
	local wrap = Instance.new("Frame")
	wrap.Size = UDim2.new(1, -8, 0, height + 24)
	wrap.BackgroundTransparency = 1
	wrap.LayoutOrder = order
	wrap.ZIndex = zIndex
	wrap.Parent = parent

	makeLabel(wrap, {
		size = UDim2.new(1, 0, 0, 18),
		pos = UDim2.fromOffset(2, 0),
		text = string.upper(title),
		color = THEME.Muted,
		font = FONT_BOLD,
		textSize = 11,
		zIndex = zIndex,
	})

	local box = Instance.new("Frame")
	box.Size = UDim2.new(1, 0, 0, height)
	box.Position = UDim2.fromOffset(0, 22)
	box.BackgroundColor3 = THEME.Surface
	box.ZIndex = zIndex
	box.Parent = wrap
	corner(box, 8)
	stroke(box, THEME.Border, 1)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = box

	return box
end

local function makeRow(parent: GuiObject, height: number, order: number, zIndex: number): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, height)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.ZIndex = zIndex
	row.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	return row
end

local function addVerticalLayout(parent: GuiObject, gap: number)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, gap)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
end

local function sendCommand(action: string, payload: { [string]: any }?)
	if localPlayer:GetAttribute("IsAdmin") ~= true then
		return
	end
	Net.get("AdminCommand"):FireServer(action, payload or {})
end

local function showToast(ok: boolean, message: string)
	if not toastBar then
		return
	end
	toastBar.Text = message
	toastBar.BackgroundColor3 = if ok then THEME.Success else THEME.Danger
	toastBar.Visible = true
	toastExpiresAt = os.clock() + 3.0
end

local function updateScale()
	local cam = workspace.CurrentCamera
	if not cam or not uiScale then
		return
	end
	local vy = cam.ViewportSize.Y
	if vy <= 0 then
		return
	end
	uiScale.Scale = math.clamp(vy / 880, 0.78, 1.15)
end

local function resolveTargetPlayer(): Player?
	if selectedTarget == "all" then
		return nil
	end
	for _, p in Players:GetPlayers() do
		if p.UserId == selectedTarget then
			return p
		end
	end
	selectedTarget = localPlayer.UserId
	return localPlayer
end

local function refreshMatchReadout()
	local runState = tostring(ReplicatedStorage:GetAttribute("RunState") or "Playing")
	local eaten = (ReplicatedStorage:GetAttribute("RunEaten") or 0) :: number
	local goal = (ReplicatedStorage:GetAttribute("RunGoal") or Config.GOAL) :: number
	local floors = (ReplicatedStorage:GetAttribute("FloorsUncovered") or 1) :: number
	local floorPct = (ReplicatedStorage:GetAttribute("FloorProgress") or 0) :: number
	local perCell = (ReplicatedStorage:GetAttribute("PerCell") or 0) :: number
	local version = (ReplicatedStorage:GetAttribute("PileVersion") or 0) :: number

	if sidebarStatusLbl then
		sidebarStatusLbl.Text = string.format("%s\nFloor %d/%d (%d%%)", runState, floors, Config.STOREYS, floorPct)
	end
	if statCards then
		statCards.state.Text = runState
		statCards.pongal.Text = Format.compact(eaten, "en") .. " / " .. Format.compact(goal, "en")
		statCards.floor.Text = string.format("%d/%d (%d%%)", floors, Config.STOREYS, floorPct)
		statCards.perCell.Text = string.format("%d  (v%d)", perCell, version)
	end
	if diagLbl then
		diagLbl.Text = string.format(
			"Players: %d   •   State: %s   •   Goal: %s   •   PerCell: %d   •   Pile: v%d",
			#Players:GetPlayers(),
			runState,
			Format.number(goal, "en"),
			perCell,
			version
		)
	end
end

local function refreshInspector()
	if not inspectorValues.Rupees then
		return
	end
	local target = resolveTargetPlayer()
	if not target then
		inspectorValues.Rupees.Text = "All"
		inspectorValues.Thanga.Text = "All"
		inspectorValues.Karumbu.Text = "All"
		inspectorValues.Sugar.Text = "All"
		inspectorValues.Cooker.Text = "All"
		inspectorValues.Eaten.Text = tostring(#Players:GetPlayers()) .. " players"
		for _, pair in toolBtns do
			pair.btn.BackgroundColor3 = THEME.Control
			pair.btn.TextColor3 = THEME.Text
			pair.stroke.Color = THEME.Border
		end
		if godmodeBtn then
			godmodeBtn.Text = "Toggle Godmode"
			godmodeBtn.BackgroundColor3 = THEME.Control
		end
		return
	end

	local vayiru = (target:GetAttribute("Vayiru") or 0) :: number
	local vayiruMax = (target:GetAttribute("VayiruMax") or Config.UPGRADES.Vayiru.values[1]) :: number
	local sugar = Config.sugarReading(vayiru, vayiruMax)
	local rupees = (target:GetAttribute("Rupees") or 0) :: number
	local thanga = (target:GetAttribute("ThangaKaasu") or 0) :: number
	local karumbu = (target:GetAttribute("Karumbu") or 0) :: number
	local cooker = (target:GetAttribute("CookerCharges") or 0) :: number
	local eaten = (target:GetAttribute("Eaten") or 0) :: number
	local equipped = tostring(target:GetAttribute("EquippedTool") or "Hand")
	local godmode = target:GetAttribute("AdminGodmode") == true

	inspectorValues.Rupees.Text = "₹" .. Format.compact(rupees, "en")
	inspectorValues.Thanga.Text = Format.number(thanga, "en")
	inspectorValues.Karumbu.Text = Format.number(karumbu, "en")
	inspectorValues.Sugar.Text = string.format("%d mg/dL", sugar)
	inspectorValues.Cooker.Text = tostring(cooker)
	inspectorValues.Eaten.Text = Format.compact(eaten, "en")

	for toolId, pair in toolBtns do
		local isEq = (toolId == equipped)
		pair.btn.BackgroundColor3 = if isEq then THEME.Accent else THEME.Control
		pair.btn.TextColor3 = if isEq then THEME.AccentText else THEME.Text
		pair.stroke.Color = if isEq then THEME.Accent else THEME.Border
	end
	if godmodeBtn then
		godmodeBtn.Text = if godmode then "Godmode: ON" else "Godmode: OFF"
		godmodeBtn.BackgroundColor3 = if godmode then THEME.Success else THEME.Control
	end
end

local function refreshCurrencyChips()
	for id, pair in currencyChips do
		local active = (id == selectedCurrency)
		pair.btn.BackgroundColor3 = if active then THEME.Accent else THEME.Control
		pair.btn.TextColor3 = if active then THEME.AccentText else THEME.Text
		pair.stroke.Color = if active then THEME.Accent else THEME.Border
	end
end

local function bindTargetAttributes()
	for _, conn in targetAttrConns do
		conn:Disconnect()
	end
	table.clear(targetAttrConns)
	local target = resolveTargetPlayer()
	if target then
		table.insert(targetAttrConns, target.AttributeChanged:Connect(function()
			refreshInspector()
		end))
	end
end

local function refreshTargetBar()
	if not targetBar then
		return
	end
	for key, pair in targetChips do
		pair.btn:Destroy()
		targetChips[key] = nil
	end

	local function addChip(key: string, labelText: string, value: number | "all", order: number)
		local isSelected = (selectedTarget == value)
		local btn, s = makeButton(targetBar, {
			size = UDim2.fromOffset(118, 28),
			bg = if isSelected then THEME.Accent else THEME.Control,
			strokeColor = if isSelected then THEME.Accent else THEME.Border,
			text = labelText,
			textColor = if isSelected then THEME.AccentText else THEME.Text,
			textSize = 13,
			cornerPx = 6,
			zIndex = 23,
		})
		btn.LayoutOrder = order
		table.insert(connections, btn.Activated:Connect(function()
			selectedTarget = value
			bindTargetAttributes()
			refreshTargetBar()
			refreshInspector()
		end))
		targetChips[key] = { btn = btn, stroke = s }
	end

	addChip("all", "All Players", "all", 1)
	local order = 2
	for _, p in Players:GetPlayers() do
		local tag = if p == localPlayer then (p.DisplayName .. " (You)") else p.DisplayName
		addChip("p_" .. tostring(p.UserId), tag, p.UserId, order)
		order += 1
	end
	bindTargetAttributes()
	refreshInspector()
end

local function refreshLogs()
	if not logList then
		return
	end
	for _, child in logList:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for idx = #logEntries, 1, -1 do
		local entry = logEntries[idx]
		local order = #logEntries - idx + 1
		local t = tostring(os.date("%H:%M:%S", entry.time))
		local lbl = makeLabel(logList, {
			size = UDim2.new(1, -8, 0, 20),
			text = string.format("[%s] %s  |  %s: %s", t, entry.admin, entry.action, entry.detail),
			color = THEME.Text,
			font = FONT_MONO,
			textSize = 13,
			zIndex = 24,
		})
		lbl.LayoutOrder = order
	end
end

local function switchTab(tabName: string)
	activeTab = tabName
	for name, page in tabPages do
		page.Visible = (name == tabName)
	end
	for name, pair in tabNavBtns do
		local active = (name == tabName)
		pair.btn.BackgroundColor3 = if active then THEME.Surface else THEME.Sidebar
		pair.btn.TextColor3 = if active then THEME.Accent else THEME.Muted
		pair.bar.Visible = active
	end
end

local function setOpen(open: boolean)
	if not modal then
		return
	end
	if open and localPlayer:GetAttribute("IsAdmin") ~= true then
		return
	end
	modal.Visible = open
	if open then
		refreshMatchReadout()
		refreshTargetBar()
		refreshLogs()
		sendCommand("requestSync")
	end
end

local function buildMatchTab(page: ScrollingFrame)
	-- Overview metrics strip
	local statsBox = makeSection(page, "Live Run Status", 62, 1, 22)
	local statsRow = makeRow(statsBox, 42, 1, 23)
	statsRow.Position = UDim2.fromOffset(0, 0)

	local function makeStatCell(label: string, order: number): TextLabel
		local cell = Instance.new("Frame")
		cell.Size = UDim2.new(0.25, -6, 1, 0)
		cell.BackgroundColor3 = THEME.InputBg
		cell.LayoutOrder = order
		cell.ZIndex = 23
		cell.Parent = statsRow
		corner(cell, 6)
		stroke(cell, THEME.Border, 1)

		makeLabel(cell, {
			size = UDim2.new(1, -12, 0, 14),
			pos = UDim2.fromOffset(8, 4),
			text = label,
			color = THEME.Muted,
			font = FONT_BOLD,
			textSize = 10,
			zIndex = 24,
		})
		return makeLabel(cell, {
			size = UDim2.new(1, -12, 0, 20),
			pos = UDim2.fromOffset(8, 18),
			text = "—",
			color = THEME.Text,
			font = FONT_MONO,
			textSize = 13,
			zIndex = 24,
		})
	end

	statCards = {
		state = makeStatCell("STATE", 1),
		pongal = makeStatCell("EATEN / GOAL", 2),
		floor = makeStatCell("FLOOR", 3),
		perCell = makeStatCell("PER CELL", 4),
	}

	-- Progress & Floors
	local progBox = makeSection(page, "Progress & Match Control", 136, 2, 22)
	addVerticalLayout(progBox, 8)

	local row1 = makeRow(progBox, 32, 1, 23)
	makeLabel(row1, { size = UDim2.fromOffset(110, 32), text = "Add Progress", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local p10 = makeButton(row1, { size = UDim2.fromOffset(72, 30), text = "+10K", zIndex = 23 })
	local p100 = makeButton(row1, { size = UDim2.fromOffset(78, 30), text = "+100K", zIndex = 23 })
	progressBox = makeInput(row1, { size = UDim2.new(1, -376, 0, 30), placeholder = "Custom amount", zIndex = 23 })
	local pAdd = makeButton(row1, { size = UDim2.fromOffset(74, 30), bg = THEME.Accent, strokeColor = THEME.Accent, text = "Add", textColor = THEME.AccentText, zIndex = 23 })
	p10.LayoutOrder = 1
	p100.LayoutOrder = 2
	progressBox.LayoutOrder = 3
	pAdd.LayoutOrder = 4
	table.insert(connections, p10.Activated:Connect(function() sendCommand("addProgress", { amount = 10_000 }) end))
	table.insert(connections, p100.Activated:Connect(function() sendCommand("addProgress", { amount = 100_000 }) end))
	table.insert(connections, pAdd.Activated:Connect(function() sendCommand("addProgress", { amount = tonumber(progressBox.Text) }) end))

	local row2 = makeRow(progBox, 32, 2, 23)
	makeLabel(row2, { size = UDim2.fromOffset(110, 32), text = "Floors & Vault", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local clearFloorBtn = makeButton(row2, { size = UDim2.fromOffset(106, 30), text = "Clear Floor", zIndex = 23 })
	local allFloorsBtn = makeButton(row2, { size = UDim2.fromOffset(124, 30), text = "Unlock All Floors", zIndex = 23 })
	local vaultBtn = makeButton(row2, { size = UDim2.fromOffset(106, 30), text = "Unlock Vault", zIndex = 23 })
	clearFloorBtn.LayoutOrder = 1
	allFloorsBtn.LayoutOrder = 2
	vaultBtn.LayoutOrder = 3
	table.insert(connections, clearFloorBtn.Activated:Connect(function() sendCommand("clearFloor") end))
	table.insert(connections, allFloorsBtn.Activated:Connect(function() sendCommand("unlockAllFloors") end))
	table.insert(connections, vaultBtn.Activated:Connect(function() sendCommand("unlockVault") end))

	local row3 = makeRow(progBox, 32, 3, 23)
	makeLabel(row3, { size = UDim2.fromOffset(110, 32), text = "Run Lifecycle", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local finishBtn = makeButton(row3, { size = UDim2.fromOffset(126, 30), bg = THEME.Success, strokeColor = THEME.Success, text = "Complete Run", zIndex = 23 })
	local resetBtn = makeButton(row3, { size = UDim2.fromOffset(146, 30), bg = THEME.Danger, strokeColor = THEME.Danger, text = "Reset & Regen Pile", zIndex = 23 })
	finishBtn.LayoutOrder = 1
	resetBtn.LayoutOrder = 2
	table.insert(connections, finishBtn.Activated:Connect(function() sendCommand("forceFinish") end))
	table.insert(connections, resetBtn.Activated:Connect(function() sendCommand("resetRun") end))

	-- Server Broadcast
	local castBox = makeSection(page, "Server Broadcast", 94, 3, 22)
	addVerticalLayout(castBox, 8)

	local castRow1 = makeRow(castBox, 32, 1, 23)
	broadcastBox = makeInput(castRow1, { size = UDim2.new(1, -104, 0, 30), placeholder = "Announcement banner for all players...", zIndex = 23 })
	local sendCastBtn = makeButton(castRow1, { size = UDim2.fromOffset(96, 30), bg = THEME.Accent, strokeColor = THEME.Accent, text = "Send", textColor = THEME.AccentText, zIndex = 23 })
	broadcastBox.LayoutOrder = 1
	sendCastBtn.LayoutOrder = 2
	table.insert(connections, sendCastBtn.Activated:Connect(function()
		sendCommand("broadcast", { message = broadcastBox.Text })
	end))

	local castRow2 = makeRow(castBox, 30, 2, 23)
	makeLabel(castRow2, { size = UDim2.fromOffset(110, 30), text = "Server Buffs", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local feverAllBtn = makeButton(castRow2, { size = UDim2.fromOffset(148, 30), text = "Nei Fever (All 20s)", zIndex = 23 })
	local fillAllBtn = makeButton(castRow2, { size = UDim2.fromOffset(124, 30), text = "Fill Belly (All)", zIndex = 23 })
	feverAllBtn.LayoutOrder = 1
	fillAllBtn.LayoutOrder = 2
	table.insert(connections, feverAllBtn.Activated:Connect(function() sendCommand("neiFever", { targetUserId = "all", seconds = 20 }) end))
	table.insert(connections, fillAllBtn.Activated:Connect(function() sendCommand("setVayiru", { targetUserId = "all", mode = "full" }) end))
end

local function buildPlayersTab(page: ScrollingFrame)
	-- Target selector + live inspector
	local targetBox = makeSection(page, "Target & Live Stats", 112, 1, 22)
	addVerticalLayout(targetBox, 8)

	targetBar = Instance.new("ScrollingFrame")
	targetBar.Size = UDim2.new(1, 0, 0, 32)
	targetBar.BackgroundTransparency = 1
	targetBar.ScrollBarThickness = 4
	targetBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	targetBar.CanvasSize = UDim2.new(0, 0, 0, 0)
	targetBar.LayoutOrder = 1
	targetBar.ZIndex = 23
	targetBar.Parent = targetBox
	local tLayout = Instance.new("UIListLayout")
	tLayout.FillDirection = Enum.FillDirection.Horizontal
	tLayout.Padding = UDim.new(0, 6)
	tLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tLayout.Parent = targetBar

	local inspRow = makeRow(targetBox, 50, 2, 23)
	local statDefs = {
		{ key = "Rupees", label = "RUPEES" },
		{ key = "Thanga", label = "THANGA" },
		{ key = "Karumbu", label = "KARUMBU" },
		{ key = "Sugar", label = "SUGAR" },
		{ key = "Cooker", label = "COOKER" },
		{ key = "Eaten", label = "RUN EATEN" },
	}
	for i, def in statDefs do
		local cell = Instance.new("Frame")
		cell.Size = UDim2.new(1 / 6, -7, 1, 0)
		cell.BackgroundColor3 = THEME.InputBg
		cell.LayoutOrder = i
		cell.ZIndex = 23
		cell.Parent = inspRow
		corner(cell, 6)
		stroke(cell, THEME.Border, 1)

		makeLabel(cell, { size = UDim2.new(1, -10, 0, 14), pos = UDim2.fromOffset(6, 4), text = def.label, color = THEME.Muted, font = FONT_BOLD, textSize = 10, zIndex = 24 })
		inspectorValues[def.key] = makeLabel(cell, { size = UDim2.new(1, -10, 0, 22), pos = UDim2.fromOffset(6, 20), text = "—", color = THEME.Text, font = FONT_MONO, textSize = 12, zIndex = 24 })
	end

	-- Unified Currency / Stat Editor
	local econBox = makeSection(page, "Currencies & Belly", 136, 2, 22)
	addVerticalLayout(econBox, 8)

	local curRow = makeRow(econBox, 30, 1, 23)
	makeLabel(curRow, { size = UDim2.fromOffset(88, 30), text = "Currency", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local currencies = {
		{ id = "Rupees", label = "Rupees", action = "giveRupees", quick = 10_000 },
		{ id = "Thanga", label = "Thanga", action = "giveThanga", quick = 100 },
		{ id = "Karumbu", label = "Karumbu", action = "giveKarumbu", quick = 25 },
		{ id = "Cooker", label = "Cooker", action = "giveCooker", quick = 5 },
	}
	local actionByCurrency: { [string]: string } = {}
	for i, c in currencies do
		actionByCurrency[c.id] = c.action
		local btn, s = makeButton(curRow, { size = UDim2.fromOffset(82, 28), text = c.label, zIndex = 23 })
		btn.LayoutOrder = i
		table.insert(connections, btn.Activated:Connect(function()
			selectedCurrency = c.id
			refreshCurrencyChips()
		end))
		currencyChips[c.id] = { btn = btn, stroke = s }
	end
	refreshCurrencyChips()

	local amtRow = makeRow(econBox, 32, 2, 23)
	makeLabel(amtRow, { size = UDim2.fromOffset(88, 32), text = "Amount", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	currencyAmountBox = makeInput(amtRow, { size = UDim2.new(1, -330, 0, 30), placeholder = "Enter amount (e.g. 50000)", zIndex = 23 })
	local addBtn = makeButton(amtRow, { size = UDim2.fromOffset(72, 30), bg = THEME.Accent, strokeColor = THEME.Accent, text = "+ Add", textColor = THEME.AccentText, zIndex = 23 })
	local setBtn = makeButton(amtRow, { size = UDim2.fromOffset(68, 30), text = "Set", zIndex = 23 })
	local zeroBtn = makeButton(amtRow, { size = UDim2.fromOffset(68, 30), text = "Zero", zIndex = 23 })
	currencyAmountBox.LayoutOrder = 1
	addBtn.LayoutOrder = 2
	setBtn.LayoutOrder = 3
	zeroBtn.LayoutOrder = 4
	table.insert(connections, addBtn.Activated:Connect(function()
		local act = actionByCurrency[selectedCurrency]
		sendCommand(act, { targetUserId = selectedTarget, amount = tonumber(currencyAmountBox.Text), mode = "add" })
	end))
	table.insert(connections, setBtn.Activated:Connect(function()
		local act = actionByCurrency[selectedCurrency]
		sendCommand(act, { targetUserId = selectedTarget, amount = tonumber(currencyAmountBox.Text), mode = "set" })
	end))
	table.insert(connections, zeroBtn.Activated:Connect(function()
		local act = actionByCurrency[selectedCurrency]
		sendCommand(act, { targetUserId = selectedTarget, amount = 0, mode = "set" })
	end))

	local bellyRow = makeRow(econBox, 32, 3, 23)
	makeLabel(bellyRow, { size = UDim2.fromOffset(88, 32), text = "Belly / Fever", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local emptyB = makeButton(bellyRow, { size = UDim2.fromOffset(78, 30), text = "Empty", zIndex = 23 })
	local fillB = makeButton(bellyRow, { size = UDim2.fromOffset(70, 30), text = "Fill Max", zIndex = 23 })
	local cashB = makeButton(bellyRow, { size = UDim2.fromOffset(82, 30), bg = THEME.Success, strokeColor = THEME.Success, text = "Cash In", zIndex = 23 })
	local feverB = makeButton(bellyRow, { size = UDim2.fromOffset(102, 30), text = "Nei Fever 30s", zIndex = 23 })
	local clearFeverB = makeButton(bellyRow, { size = UDim2.fromOffset(78, 30), text = "No Fever", zIndex = 23 })
	emptyB.LayoutOrder = 1
	fillB.LayoutOrder = 2
	cashB.LayoutOrder = 3
	feverB.LayoutOrder = 4
	clearFeverB.LayoutOrder = 5
	table.insert(connections, emptyB.Activated:Connect(function() sendCommand("setVayiru", { targetUserId = selectedTarget, mode = "empty" }) end))
	table.insert(connections, fillB.Activated:Connect(function() sendCommand("setVayiru", { targetUserId = selectedTarget, mode = "full" }) end))
	table.insert(connections, cashB.Activated:Connect(function() sendCommand("setVayiru", { targetUserId = selectedTarget, mode = "cashin" }) end))
	table.insert(connections, feverB.Activated:Connect(function() sendCommand("neiFever", { targetUserId = selectedTarget, seconds = 30 }) end))
	table.insert(connections, clearFeverB.Activated:Connect(function() sendCommand("neiFever", { targetUserId = selectedTarget, seconds = 0 }) end))

	-- Tools & Upgrades
	local toolsBox = makeSection(page, "Tools & Upgrades", 94, 3, 22)
	addVerticalLayout(toolsBox, 8)

	local toolRow = makeRow(toolsBox, 32, 1, 23)
	makeLabel(toolRow, { size = UDim2.fromOffset(88, 32), text = "Give & Equip", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	for i, toolId in Config.TOOL_ORDER do
		local btn, s = makeButton(toolRow, { size = UDim2.fromOffset(74, 30), text = toolId, zIndex = 23 })
		btn.LayoutOrder = i
		table.insert(connections, btn.Activated:Connect(function()
			sendCommand("equipTool", { targetUserId = selectedTarget, toolId = toolId })
		end))
		toolBtns[toolId] = { btn = btn, stroke = s }
	end

	local upgRow = makeRow(toolsBox, 32, 2, 23)
	makeLabel(upgRow, { size = UDim2.fromOffset(88, 32), text = "Progression", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local unlockBtn = makeButton(upgRow, { size = UDim2.fromOffset(124, 30), text = "Unlock All Tools", zIndex = 23 })
	local maxBtn = makeButton(upgRow, { size = UDim2.fromOffset(132, 30), bg = THEME.Accent, strokeColor = THEME.Accent, text = "Max All Upgrades", textColor = THEME.AccentText, zIndex = 23 })
	local resetPBtn = makeButton(upgRow, { size = UDim2.fromOffset(112, 30), bg = THEME.Danger, strokeColor = THEME.Danger, text = "Reset Player", zIndex = 23 })
	unlockBtn.LayoutOrder = 1
	maxBtn.LayoutOrder = 2
	resetPBtn.LayoutOrder = 3
	table.insert(connections, unlockBtn.Activated:Connect(function() sendCommand("unlockAllTools", { targetUserId = selectedTarget }) end))
	table.insert(connections, maxBtn.Activated:Connect(function() sendCommand("maxAllUpgrades", { targetUserId = selectedTarget }) end))
	table.insert(connections, resetPBtn.Activated:Connect(function() sendCommand("resetPlayer", { targetUserId = selectedTarget }) end))
end

local function buildWorldTab(page: ScrollingFrame)
	local tpBox = makeSection(page, "Teleport Locations (Target)", 94, 1, 22)
	addVerticalLayout(tpBox, 8)

	local row1 = makeRow(tpBox, 32, 1, 23)
	makeLabel(row1, { size = UDim2.fromOffset(88, 32), text = "Storeys", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local storeyLocs = {
		{ label = "Floor 3 · Bhogi", id = "storey2" },
		{ label = "Floor 2 · Thai", id = "storey1" },
		{ label = "Floor 1 · Maattu", id = "storey0" },
	}
	for i, loc in storeyLocs do
		local b = makeButton(row1, { size = UDim2.fromOffset(124, 30), text = loc.label, zIndex = 23 })
		b.LayoutOrder = i
		table.insert(connections, b.Activated:Connect(function()
			sendCommand("teleportLocation", { targetUserId = selectedTarget, location = loc.id })
		end))
	end

	local row2 = makeRow(tpBox, 32, 2, 23)
	makeLabel(row2, { size = UDim2.fromOffset(88, 32), text = "Landmarks", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local landLocs = {
		{ label = "Dr. Mama Clinic", id = "clinic" },
		{ label = "Giant Paanai Vault", id = "vault" },
		{ label = "Village Courtyard", id = "courtyard" },
	}
	for i, loc in landLocs do
		local b = makeButton(row2, { size = UDim2.fromOffset(124, 30), text = loc.label, zIndex = 23 })
		b.LayoutOrder = i
		table.insert(connections, b.Activated:Connect(function()
			sendCommand("teleportLocation", { targetUserId = selectedTarget, location = loc.id })
		end))
	end

	local charBox = makeSection(page, "Character & Movement", 94, 2, 22)
	addVerticalLayout(charBox, 8)

	local actRow = makeRow(charBox, 32, 1, 23)
	makeLabel(actRow, { size = UDim2.fromOffset(88, 32), text = "Actions", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local gotoBtn = makeButton(actRow, { size = UDim2.fromOffset(74, 30), text = "Goto", zIndex = 23 })
	local bringBtn = makeButton(actRow, { size = UDim2.fromOffset(74, 30), text = "Bring", zIndex = 23 })
	local healBtn = makeButton(actRow, { size = UDim2.fromOffset(74, 30), text = "Heal", zIndex = 23 })
	local respawnBtn = makeButton(actRow, { size = UDim2.fromOffset(82, 30), text = "Respawn", zIndex = 23 })
	godmodeBtn = makeButton(actRow, { size = UDim2.fromOffset(108, 30), text = "Godmode: OFF", zIndex = 23 })
	gotoBtn.LayoutOrder = 1
	bringBtn.LayoutOrder = 2
	healBtn.LayoutOrder = 3
	respawnBtn.LayoutOrder = 4
	godmodeBtn.LayoutOrder = 5
	table.insert(connections, gotoBtn.Activated:Connect(function() sendCommand("teleportToPlayer", { targetUserId = selectedTarget }) end))
	table.insert(connections, bringBtn.Activated:Connect(function() sendCommand("bringPlayer", { targetUserId = selectedTarget }) end))
	table.insert(connections, healBtn.Activated:Connect(function() sendCommand("healPlayer", { targetUserId = selectedTarget }) end))
	table.insert(connections, respawnBtn.Activated:Connect(function() sendCommand("respawnPlayer", { targetUserId = selectedTarget }) end))
	table.insert(connections, godmodeBtn.Activated:Connect(function() sendCommand("toggleGodmode", { targetUserId = selectedTarget }) end))

	local spdRow = makeRow(charBox, 32, 2, 23)
	makeLabel(spdRow, { size = UDim2.fromOffset(88, 32), text = "WalkSpeed", color = THEME.Muted, font = FONT_BOLD, textSize = 13, zIndex = 23 })
	local nSpd = makeButton(spdRow, { size = UDim2.fromOffset(72, 30), text = "Normal", zIndex = 23 })
	local fSpd = makeButton(spdRow, { size = UDim2.fromOffset(52, 30), text = "45", zIndex = 23 })
	local tSpd = makeButton(spdRow, { size = UDim2.fromOffset(52, 30), text = "80", zIndex = 23 })
	speedBox = makeInput(spdRow, { size = UDim2.new(1, -380, 0, 30), placeholder = "Custom (0 = normal)", zIndex = 23 })
	local applySpd = makeButton(spdRow, { size = UDim2.fromOffset(74, 30), bg = THEME.Accent, strokeColor = THEME.Accent, text = "Apply", textColor = THEME.AccentText, zIndex = 23 })
	nSpd.LayoutOrder = 1
	fSpd.LayoutOrder = 2
	tSpd.LayoutOrder = 3
	speedBox.LayoutOrder = 4
	applySpd.LayoutOrder = 5
	table.insert(connections, nSpd.Activated:Connect(function() sendCommand("setSpeed", { targetUserId = selectedTarget, walkSpeed = 0 }) end))
	table.insert(connections, fSpd.Activated:Connect(function() sendCommand("setSpeed", { targetUserId = selectedTarget, walkSpeed = 45 }) end))
	table.insert(connections, tSpd.Activated:Connect(function() sendCommand("setSpeed", { targetUserId = selectedTarget, walkSpeed = 80 }) end))
	table.insert(connections, applySpd.Activated:Connect(function() sendCommand("setSpeed", { targetUserId = selectedTarget, walkSpeed = tonumber(speedBox.Text) or 0 }) end))
end

local function buildLogsTab(page: ScrollingFrame)
	local diagBox = makeSection(page, "Diagnostics", 42, 1, 22)
	diagLbl = makeLabel(diagBox, {
		size = UDim2.new(1, 0, 1, 0),
		text = "",
		color = THEME.Text,
		font = FONT_MONO,
		textSize = 13,
		zIndex = 23,
	})

	local logsBox = makeSection(page, "Audit Log (Recent 50)", 320, 2, 22)
	local refreshBtn = makeButton(logsBox, {
		size = UDim2.fromOffset(78, 24),
		pos = UDim2.new(1, 0, 0, 0),
		anchor = Vector2.new(1, 0),
		text = "Refresh",
		textSize = 12,
		zIndex = 24,
	})
	table.insert(connections, refreshBtn.Activated:Connect(function() sendCommand("requestSync") end))

	logList = Instance.new("ScrollingFrame")
	logList.Size = UDim2.new(1, 0, 1, -32)
	logList.Position = UDim2.fromOffset(0, 32)
	logList.BackgroundColor3 = THEME.InputBg
	logList.ScrollBarThickness = 5
	logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	logList.CanvasSize = UDim2.new(0, 0, 0, 0)
	logList.ZIndex = 23
	logList.Parent = logsBox
	corner(logList, 6)
	stroke(logList, THEME.Border, 1)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 6)
	pad.Parent = logList
	addVerticalLayout(logList, 4)
end

local function buildUI()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("PongalAdmin")
	if existing then
		existing:Destroy()
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PongalAdmin"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 10
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	uiScale = Instance.new("UIScale")
	uiScale.Parent = screenGui
	updateScale()

	local topInset = GuiService:GetGuiInset().Y
	toggleBtn = makeButton(screenGui, {
		size = UDim2.fromOffset(108, 30),
		pos = UDim2.fromOffset(14, math.max(58, topInset + 12)),
		bg = THEME.Sidebar,
		strokeColor = THEME.Accent,
		text = "Admin  •  F2",
		textColor = THEME.Accent,
		textSize = 13,
		cornerPx = 8,
		zIndex = 20,
	})
	toggleBtn.Visible = localPlayer:GetAttribute("IsAdmin") == true

	modal = Instance.new("Frame")
	modal.Size = UDim2.fromOffset(760, 490)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.BackgroundColor3 = THEME.Bg
	modal.Visible = false
	modal.Active = true
	modal.ZIndex = 20
	modal.Parent = screenGui
	corner(modal, 12)
	stroke(modal, THEME.Border, 1.5)

	-- Sidebar
	local sidebar = Instance.new("Frame")
	sidebar.Size = UDim2.new(0, 156, 1, 0)
	sidebar.BackgroundColor3 = THEME.Sidebar
	sidebar.ZIndex = 21
	sidebar.Parent = modal
	corner(sidebar, 12)

	-- Square off sidebar's right corners cleanly
	local sidebarCover = Instance.new("Frame")
	sidebarCover.Size = UDim2.new(0, 12, 1, 0)
	sidebarCover.Position = UDim2.new(1, -12, 0, 0)
	sidebarCover.BackgroundColor3 = THEME.Sidebar
	sidebarCover.BorderSizePixel = 0
	sidebarCover.ZIndex = 21
	sidebarCover.Parent = sidebar

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(0, 1, 1, 0)
	divider.Position = UDim2.new(1, 0, 0, 0)
	divider.BackgroundColor3 = THEME.Border
	divider.BorderSizePixel = 0
	divider.ZIndex = 22
	divider.Parent = sidebar

	makeLabel(sidebar, {
		size = UDim2.new(1, -24, 0, 22),
		pos = UDim2.fromOffset(14, 14),
		text = "ADMIN CONSOLE",
		color = THEME.Accent,
		font = FONT_BOLD,
		textSize = 13,
		zIndex = 22,
	})
	makeLabel(sidebar, {
		size = UDim2.new(1, -24, 0, 16),
		pos = UDim2.fromOffset(14, 34),
		text = "Eat 1 Million Pongal",
		color = THEME.Muted,
		font = FONT_MED,
		textSize = 11,
		zIndex = 22,
	})

	local navHost = Instance.new("Frame")
	navHost.Size = UDim2.new(1, -16, 0, 180)
	navHost.Position = UDim2.fromOffset(8, 66)
	navHost.BackgroundTransparency = 1
	navHost.ZIndex = 22
	navHost.Parent = sidebar
	addVerticalLayout(navHost, 4)

	sidebarStatusLbl = makeLabel(sidebar, {
		size = UDim2.new(1, -28, 0, 36),
		pos = UDim2.new(0, 14, 1, -48),
		text = "",
		color = THEME.Muted,
		font = FONT_MONO,
		textSize = 11,
		zIndex = 22,
	})

	-- Main content area
	local main = Instance.new("Frame")
	main.Size = UDim2.new(1, -156, 1, 0)
	main.Position = UDim2.fromOffset(156, 0)
	main.BackgroundTransparency = 1
	main.ZIndex = 21
	main.Parent = modal

	local topHeader = Instance.new("Frame")
	topHeader.Size = UDim2.new(1, 0, 0, 46)
	topHeader.BackgroundTransparency = 1
	topHeader.ZIndex = 22
	topHeader.Parent = main

	local headerTitle = makeLabel(topHeader, {
		size = UDim2.new(0.6, 0, 1, 0),
		pos = UDim2.fromOffset(18, 0),
		text = "Match & Pile",
		color = THEME.Text,
		font = FONT_BOLD,
		textSize = 16,
		zIndex = 22,
	})

	local closeBtn = makeButton(topHeader, {
		size = UDim2.fromOffset(68, 26),
		pos = UDim2.new(1, -14, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		bg = THEME.Control,
		text = "Close",
		textSize = 12,
		zIndex = 22,
	})

	local hLine = Instance.new("Frame")
	hLine.Size = UDim2.new(1, 0, 0, 1)
	hLine.Position = UDim2.fromOffset(0, 46)
	hLine.BackgroundColor3 = THEME.Border
	hLine.BorderSizePixel = 0
	hLine.ZIndex = 22
	hLine.Parent = main

	local contentHost = Instance.new("Frame")
	contentHost.Size = UDim2.new(1, -24, 1, -60)
	contentHost.Position = UDim2.fromOffset(14, 54)
	contentHost.BackgroundTransparency = 1
	contentHost.ZIndex = 21
	contentHost.Parent = main

	local tabs = {
		{ id = "Match", label = "Match & Pile" },
		{ id = "Players", label = "Players & Stats" },
		{ id = "World", label = "World & Char" },
		{ id = "Logs", label = "Logs & Info" },
	}

	for i, tabInfo in tabs do
		local navBtn = Instance.new("TextButton")
		navBtn.Size = UDim2.new(1, 0, 0, 34)
		navBtn.BackgroundColor3 = THEME.Sidebar
		navBtn.AutoButtonColor = true
		navBtn.FontFace = FONT_BOLD
		navBtn.Text = tabInfo.label
		navBtn.TextSize = 13
		navBtn.TextXAlignment = Enum.TextXAlignment.Left
		navBtn.TextColor3 = THEME.Muted
		navBtn.BorderSizePixel = 0
		navBtn.LayoutOrder = i
		navBtn.ZIndex = 22
		navBtn.Parent = navHost
		corner(navBtn, 6)

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 14)
		pad.Parent = navBtn

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(0, 3, 0, 18)
		bar.Position = UDim2.new(0, -10, 0.5, 0)
		bar.AnchorPoint = Vector2.new(0, 0.5)
		bar.BackgroundColor3 = THEME.Accent
		bar.BorderSizePixel = 0
		bar.Visible = false
		bar.ZIndex = 23
		bar.Parent = navBtn
		corner(bar, 2)

		table.insert(connections, navBtn.Activated:Connect(function()
			headerTitle.Text = tabInfo.label
			switchTab(tabInfo.id)
		end))
		tabNavBtns[tabInfo.id] = { btn = navBtn, bar = bar }

		local page = Instance.new("ScrollingFrame")
		page.Size = UDim2.fromScale(1, 1)
		page.BackgroundTransparency = 1
		page.ScrollBarThickness = 5
		page.AutomaticCanvasSize = Enum.AutomaticSize.Y
		page.CanvasSize = UDim2.new(0, 0, 0, 0)
		page.Visible = false
		page.ZIndex = 21
		page.Parent = contentHost
		addVerticalLayout(page, 12)

		tabPages[tabInfo.id] = page
	end

	buildMatchTab(tabPages.Match)
	buildPlayersTab(tabPages.Players)
	buildWorldTab(tabPages.World)
	buildLogsTab(tabPages.Logs)

	toastBar = makeLabel(main, {
		size = UDim2.new(1, -28, 0, 26),
		pos = UDim2.new(0.5, 0, 1, -10),
		anchor = Vector2.new(0.5, 1),
		text = "",
		color = THEME.Text,
		font = FONT_BOLD,
		textSize = 12,
		alignX = Enum.TextXAlignment.Center,
		zIndex = 30,
	})
	toastBar.BackgroundColor3 = THEME.Success
	toastBar.BackgroundTransparency = 0
	toastBar.Visible = false
	corner(toastBar, 6)

	table.insert(connections, toggleBtn.Activated:Connect(function()
		setOpen(not modal.Visible)
	end))
	table.insert(connections, closeBtn.Activated:Connect(function()
		setOpen(false)
	end))

	switchTab("Match")
end

function AdminPanel.init()
	buildUI()

	table.insert(connections, localPlayer:GetAttributeChangedSignal("IsAdmin"):Connect(function()
		local allowed = localPlayer:GetAttribute("IsAdmin") == true
		toggleBtn.Visible = allowed
		if not allowed then
			setOpen(false)
		else
			sendCommand("requestSync")
		end
	end))

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.F2 and localPlayer:GetAttribute("IsAdmin") == true then
			setOpen(not modal.Visible)
		elseif input.KeyCode == Enum.KeyCode.Escape and not gameProcessed and modal.Visible then
			setOpen(false)
		end
	end))

	table.insert(connections, ReplicatedStorage.AttributeChanged:Connect(function(attrName: string)
		if attrName == "RunState" or attrName == "RunEaten" or attrName == "RunGoal"
			or attrName == "FloorsUncovered" or attrName == "FloorProgress"
			or attrName == "PerCell" or attrName == "PileVersion"
		then
			refreshMatchReadout()
		end
	end))

	table.insert(connections, Players.PlayerAdded:Connect(function()
		if modal and modal.Visible then
			refreshTargetBar()
			refreshMatchReadout()
		end
	end))
	table.insert(connections, Players.PlayerRemoving:Connect(function(p)
		if selectedTarget == p.UserId then
			selectedTarget = localPlayer.UserId
		end
		if modal and modal.Visible then
			refreshTargetBar()
			refreshMatchReadout()
		end
	end))

	table.insert(connections, Net.get("AdminSync").OnClientEvent:Connect(function(kind: string, data: any)
		if kind == "Init" and type(data) == "table" and type(data.logs) == "table" then
			logEntries = data.logs
			if modal and modal.Visible then
				refreshLogs()
			end
		elseif kind == "Log" and type(data) == "table" then
			table.insert(logEntries, data)
			while #logEntries > 50 do
				table.remove(logEntries, 1)
			end
			if modal and modal.Visible then
				refreshLogs()
			end
		elseif kind == "Feedback" and type(data) == "table" then
			showToast(data.ok == true, tostring(data.message or ""))
		end
	end))

	local cam = workspace.CurrentCamera
	if cam then
		table.insert(connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale))
	end

	if localPlayer:GetAttribute("IsAdmin") == true then
		sendCommand("requestSync")
	end
end

function AdminPanel.step()
	if toastBar and toastBar.Visible and os.clock() >= toastExpiresAt then
		toastBar.Visible = false
	end
end

function AdminPanel.isOpen(): boolean
	return modal ~= nil and modal.Visible
end

function AdminPanel.destroy()
	for _, conn in targetAttrConns do
		conn:Disconnect()
	end
	table.clear(targetAttrConns)
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	if screenGui then
		screenGui:Destroy()
	end
end

return AdminPanel
