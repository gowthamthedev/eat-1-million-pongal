local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Net)

Players.CharacterAutoLoads = false
ReplicatedStorage:SetAttribute("RunState", "Resetting")
Net.setup()

local MapBuilder = require(script.MapBuilder)
local PileService = require(script.PileService)
local PlayerState = require(script.PlayerState)
local MatchService = require(script.MatchService)
local ToolService = require(script.ToolService)
local UpgradeService = require(script.UpgradeService)
local AdminService = require(script.AdminService)

MapBuilder.build()
PileService.generate()
PileService.start(PlayerState, MatchService.progress)
MatchService.start(PlayerState, PileService, MapBuilder)
require(script.DebugHooks).start(MatchService) -- Studio-only test hooks (Claude)
ToolService.start(PlayerState, PileService, MatchService)
UpgradeService.start(PlayerState, MatchService)
AdminService.start(PlayerState, MatchService, PileService, MapBuilder)
PlayerState.start(function(player)
	player.RespawnLocation = workspace.Map.SpawnLocation
	PileService.sendSnapshot(player)
end)

Players.CharacterAutoLoads = true
for _, player in Players:GetPlayers() do
	task.spawn(function()
		if player.Parent == Players and not player.Character then
			player:LoadCharacterAsync()
		end
	end)
end
