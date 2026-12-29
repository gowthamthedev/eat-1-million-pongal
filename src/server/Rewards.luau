-- Badges and the all-time pongal leaderboard. Owner: Claude.
-- Rewards.award(player, key) gives a badge from Shop.BADGES (skips ids that are still 0).
-- Rewards.start() keeps a leaderstats "Pongal" value (all-time eaten, the player list's Here
-- tab), adds what each player eats to an OrderedDataStore, and draws a Top 10 board on the
-- clinic wall of every floor.
local BadgeService = game:GetService("BadgeService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Shop = require(Shared.Shop)
local Fonts = require(Shared.Fonts)

local Rewards = {}

local awarded = setmetatable({}, {__mode = "k"}) -- player -> {[key] = true}, so a badge is asked for once per session
local tracked = {} -- player -> {base, session, pending, last, loaded, stat}
local ordered
local boards = {}
local nameCache = {}

local function key(userId)
	return "u" .. tostring(userId)
end

function Rewards.award(player, badgeKey)
	local id = Shop.BADGES[badgeKey]
	if not id or id == 0 or not player or player.Parent ~= Players then
		return
	end
	awarded[player] = awarded[player] or {}
	if awarded[player][badgeKey] then
		return
	end
	awarded[player][badgeKey] = true
	task.spawn(function()
		local ok, has = pcall(BadgeService.UserHasBadgeAsync, BadgeService, player.UserId, id)
		if ok and not has then
			local awardedOk, err = pcall(BadgeService.AwardBadgeAsync, BadgeService, player.UserId, id)
			if not awardedOk then
				warn("Pongal badge award failed", badgeKey, err)
				awarded[player][badgeKey] = nil
			end
		elseif not ok then
			awarded[player][badgeKey] = nil
		end
	end)
end

function Rewards.awardAll(badgeKey)
	for _, player in Players:GetPlayers() do
		Rewards.award(player, badgeKey)
	end
end

local function total(entry)
	return entry.base + entry.session
end

local function flush(player, entry)
	if not ordered or entry.pending <= 0 or entry.flushing then
		return
	end
	entry.flushing = true
	local sending = entry.pending
	local ok, err = pcall(ordered.IncrementAsync, ordered, key(player.UserId), sending)
	if ok then
		entry.pending -= sending
	else
		warn("Pongal leaderboard save failed", player.UserId, err)
	end
	entry.flushing = false
end

local function track(player)
	if tracked[player] then
		return
	end
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local stat = Instance.new("IntValue")
	stat.Name = "Pongal"
	stat.Value = 0
	stat.Parent = stats
	stats.Parent = player
	local entry = {base = 0, session = 0, pending = 0, last = player:GetAttribute("Eaten") or 0, stat = stat}
	tracked[player] = entry
	Rewards.award(player, "Welcome")

	player:GetAttributeChangedSignal("Eaten"):Connect(function()
		local eaten = player:GetAttribute("Eaten") or 0
		if eaten > entry.last then
			local delta = math.floor(eaten - entry.last)
			entry.session += delta
			entry.pending += delta
		end
		entry.last = eaten -- a new run sets it back to 0
		stat.Value = total(entry)
		if total(entry) >= Shop.LAKH then
			Rewards.award(player, "Lakh")
		end
	end)

	if ordered then
		task.spawn(function()
			local ok, value = pcall(ordered.GetAsync, ordered, key(player.UserId))
			if ok and type(value) == "number" and tracked[player] == entry then
				entry.base = math.max(0, math.floor(value))
				stat.Value = total(entry)
				if total(entry) >= Shop.LAKH then
					Rewards.award(player, "Lakh")
				end
			end
		end)
	end
end

local function displayName(userId)
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		nameCache[userId] = player.DisplayName
		return player.DisplayName
	end
	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	name = if ok and name then name else "Player"
	nameCache[userId] = name
	return name
end

-- A wooden notice board with a SurfaceGui, on the clinic wall of each floor.
local function buildBoard(storey)
	local map = workspace:FindFirstChild("Map")
	if not map then
		return nil
	end
	local floorY = storey * Config.STOREY_HEIGHT * Config.CELL + Config.CELL
	local model = Instance.new("Model")
	model.Name = "TopEatersBoard"
	local wallX = -Config.WALKWAY_WIDTH
	-- Free wall beside the clinic (z 53..65 has no window, pillar or lamp on any floor).
	local center = Vector3.new(wallX + 0.6, floorY + 8, 59)
	local facing = CFrame.lookAt(center, center + Vector3.new(1, 0, 0))

	local frame = Instance.new("Part")
	frame.Name = "Frame"
	frame.Anchored = true
	frame.CanCollide = false
	frame.Material = Enum.Material.Wood
	frame.Color = Color3.fromRGB(122, 72, 38)
	frame.Size = Vector3.new(11, 8, 0.6)
	frame.CFrame = facing
	frame.Parent = model

	local face = Instance.new("Part")
	face.Name = "Face"
	face.Anchored = true
	face.CanCollide = false
	face.CanQuery = false
	face.Material = Enum.Material.SmoothPlastic
	face.Color = Color3.fromRGB(36, 26, 58)
	face.Size = Vector3.new(10.2, 7.2, 0.1)
	face.CFrame = facing * CFrame.new(0, 0, -0.33)
	face.Parent = model

	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Brightness = 1.6 -- 1.2, times 1.3 for the room's lower exposure
	gui.Parent = face

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, -40, 0, 60)
	title.Position = UDim2.fromOffset(20, 10)
	title.BackgroundTransparency = 1
	title.FontFace = Fonts.Title
	Fonts.fit(title, 36)
	title.TextColor3 = Color3.fromRGB(255, 210, 60)
	title.Text = "TOP PONGAL EATERS"
	title.Parent = gui

	local list = Instance.new("Frame")
	list.Name = "Rows"
	list.Size = UDim2.new(1, -60, 1, -90)
	list.Position = UDim2.fromOffset(30, 80)
	list.BackgroundTransparency = 1
	list.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 2)
	layout.Parent = list

	for i = 1, Shop.LEADERBOARD_SIZE do
		local row = Instance.new("TextLabel")
		row.Name = "Row" .. i
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 1 / Shop.LEADERBOARD_SIZE, -2)
		row.BackgroundTransparency = if i % 2 == 0 then 1 else 0.85
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.FontFace = Fonts.Strong
		Fonts.fit(row, 20)
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = if i == 1 then Color3.fromRGB(255, 210, 60) else Color3.fromRGB(240, 236, 255)
		row.Text = ""
		row.Parent = list
	end
	model.Parent = map
	return model
end

local function setRows(rows)
	for _, board in boards do
		local gui = board.Face.Board
		for i = 1, Shop.LEADERBOARD_SIZE do
			local row = gui.Rows["Row" .. i]
			local data = rows[i]
			row.Text = if data then ("  %d.  %s  -  %s"):format(i, data.name, data.score) else ""
		end
		if #rows == 0 then
			gui.Rows.Row1.Text = "  Opens when the game goes live!"
		end
	end
end

local function formatScore(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function refreshBoards()
	if not ordered then
		setRows({})
		return
	end
	local ok, pages = pcall(ordered.GetSortedAsync, ordered, false, Shop.LEADERBOARD_SIZE)
	if not ok then
		setRows({})
		return
	end
	local rows = {}
	for _, item in pages:GetCurrentPage() do
		local userId = tonumber(string.sub(item.key, 2))
		if userId then
			table.insert(rows, {name = displayName(userId), score = formatScore(item.value)})
		end
	end
	setRows(rows)
end

function Rewards.onMapReset()
	-- MapBuilder.onReset rebuilds parts of the map; put the boards back if they went.
	for i, board in boards do
		if not board.Parent then
			boards[i] = buildBoard(i - 1)
		end
	end
end

function Rewards.start()
	local ok, store = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, Shop.LEADERBOARD_STORE)
	if ok then
		ordered = store
	end
	for storey = 0, Config.STOREYS - 1 do
		boards[storey + 1] = buildBoard(storey)
	end
	setRows({})

	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local entry = tracked[player]
		tracked[player] = nil
		if entry then
			flush(player, entry)
		end
	end)
	game:BindToClose(function()
		local waiting = 0
		for player, entry in tracked do
			waiting += 1
			task.spawn(function()
				flush(player, entry)
				waiting -= 1
			end)
		end
		local deadline = os.clock() + 20
		while waiting > 0 and os.clock() < deadline do
			task.wait()
		end
	end)

	task.spawn(function()
		task.wait(5)
		while true do
			for player, entry in tracked do
				task.spawn(flush, player, entry)
			end
			task.wait(3)
			refreshBoards()
			task.wait(117)
		end
	end)
end

return Rewards
