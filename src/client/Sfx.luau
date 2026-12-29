--!strict
-- Sound effects and festive music. Owner: Claude.
-- Uses the Audio API: each sound is a small pool of AudioPlayers wired to one AudioFader (the
-- effects bus) and on to an AudioDeviceOutput; the music has its own fader so it can be muted.
-- All sounds are free Creator Store audio (ids below). Swap an id here to change a sound.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local Sfx = {}

local SOUNDS = {
	crunch = { id = 78138340192174, volume = 0.55, pool = 4 }, -- "eat/crunch sound"
	cash = { id = 90531793028786, volume = 0.7, pool = 2 }, -- "Cash Register (Kaching)"
	upgrade = { id = 112485797063762, volume = 0.6, pool = 2 }, -- "UI - Level Up"
	fanfare = { id = 9067124098, volume = 0.7, pool = 1 }, -- "victory fanfare sfx+" (zapsplat)
	pop = { id = 109359226723492, volume = 0.6, pool = 2 }, -- "cartoon bubble pop"
	whistle = { id = 114523156816369, volume = 0.5, pool = 1 }, -- cooker whistle
}
local MUSIC = { id = 110211180645066, volume = 0.28 } -- "Indian Festival Vibes" (DistroKid)

type Pool = { players: { AudioPlayer }, nextIndex: number, lastPlay: number }

local pools: { [string]: Pool } = {}
local music: AudioPlayer? = nil
local musicFader: AudioFader? = nil
local musicOn = true
local folder: Folder? = nil
local connections: { RBXScriptConnection } = {}

local function wire(source: Instance, target: Instance, parent: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = parent
end

function Sfx.play(name: string, speed: number?)
	local pool = pools[name]
	if not pool then
		return
	end
	local now = os.clock()
	if now - pool.lastPlay < 0.05 then
		return -- don't stack the same sound in one frame
	end
	pool.lastPlay = now
	local player = pool.players[pool.nextIndex]
	pool.nextIndex = pool.nextIndex % #pool.players + 1
	player.PlaybackSpeed = speed or 1
	player.TimePosition = 0
	player:Play()
end

function Sfx.setMusic(on: boolean)
	musicOn = on
	if musicFader then
		musicFader.Volume = if on then 1 else 0
	end
end

function Sfx.isMusicOn(): boolean
	return musicOn
end

local function onAnnounce(key: string, args: { [string]: any }?)
	if key == "Deposit" then
		Sfx.play("cash")
	elseif key == "UpgradeBought" or key == "ShopThanks" then
		Sfx.play("upgrade")
	elseif key == "FloorUncovered" or key == "VaultReady" or key == "PongaloPongal" then
		Sfx.play("fanfare")
	elseif key == "NeiFever" then
		Sfx.play("pop", 0.8)
	end
end

function Sfx.init()
	local f = Instance.new("Folder")
	f.Name = "PongalAudio"
	f.Parent = SoundService
	folder = f

	local output = Instance.new("AudioDeviceOutput")
	output.Name = "Speakers"
	output.Parent = f
	local effectsBus = Instance.new("AudioFader")
	effectsBus.Name = "EffectsBus"
	effectsBus.Volume = 1
	effectsBus.Parent = f
	wire(effectsBus, output, effectsBus)

	for name, def in SOUNDS do
		local pool: Pool = { players = {}, nextIndex = 1, lastPlay = 0 }
		for i = 1, def.pool do
			local p = Instance.new("AudioPlayer")
			p.Name = name .. i
			p.Asset = "rbxassetid://" .. def.id
			p.Volume = def.volume
			p.Parent = f
			wire(p, effectsBus, p)
			table.insert(pool.players, p)
		end
		pools[name] = pool
	end

	local fader = Instance.new("AudioFader")
	fader.Name = "MusicBus"
	fader.Parent = f
	wire(fader, output, fader)
	musicFader = fader
	local m = Instance.new("AudioPlayer")
	m.Name = "Music"
	m.Asset = "rbxassetid://" .. MUSIC.id
	m.Volume = MUSIC.volume
	m.Looping = true
	m.Parent = f
	wire(m, fader, m)
	music = m
	task.spawn(function()
		-- Wait for the asset so Play() isn't lost.
		local deadline = os.clock() + 15
		while not m.IsReady and os.clock() < deadline do
			task.wait(0.25)
		end
		m:Play()
	end)

	table.insert(connections, Net.get("EatResult").OnClientEvent:Connect(function(amount: number, _x, _y, _z, info: any)
		if type(info) == "table" and info.tool == "Cooker" then
			Sfx.play("whistle")
		end
		if type(info) == "table" and (info.karumbu or 0) > 0 then
			Sfx.play("pop", 1.1)
		end
		-- Bigger bites crunch lower.
		local cells = math.max(1, amount / math.max(1, ReplicatedStorage:GetAttribute("PerCell") or 1))
		local speed = math.clamp(1.15 - math.log10(cells) * 0.12, 0.75, 1.2) + (math.random() - 0.5) * 0.12
		Sfx.play("crunch", speed)
	end))
	table.insert(connections, Net.get("Announce").OnClientEvent:Connect(onAnnounce))
	table.insert(connections, Net.get("RunComplete").OnClientEvent:Connect(function()
		Sfx.play("fanfare", 1.05)
	end))
end

function Sfx.destroy()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	if folder then
		folder:Destroy()
	end
	music = nil
end

return Sfx
