--!strict
-- Studio-only test hooks. Owner: Claude. Does nothing in live servers.
-- Usage from Studio's command bar / MCP (server side):
--   game.ServerStorage.PongalDebug:Invoke("progress", 50000)        -- add run progress
--   game.ServerStorage.PongalDebug:Invoke("finish")                 -- jump to the goal (enables the vault)
--   game.ServerStorage.PongalDebug:Invoke("eatfloor", 0.97)         -- eat 97% of the current floor (tests the lift)
--   game.ServerStorage.PongalDebug:Invoke("state")                  -- run summary string
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local DebugHooks = {}

function DebugHooks.start(matchService: any)
	if not RunService:IsStudio() then
		return
	end
	local fn = Instance.new("BindableFunction")
	fn.Name = "PongalDebug"
	fn.OnInvoke = function(cmd: string, arg: any)
		if cmd == "progress" then
			matchService.progress(tonumber(arg) or 0)
		elseif cmd == "eatfloor" then
			local pile = require(script.Parent.PileService) :: any
			local storey = Config.STOREYS - (ReplicatedStorage:GetAttribute("FloorsUncovered") or 1)
			local eaten = pile.debugEatStorey(storey, tonumber(arg) or Config.FLOOR_CLEAR_FRACTION)
			matchService.progress(eaten * pile.perCell)
		elseif cmd == "finish" then
			local left = (ReplicatedStorage:GetAttribute("RunGoal") or 0) - (ReplicatedStorage:GetAttribute("RunEaten") or 0)
			if left > 0 then
				matchService.progress(left)
			end
		end
		return string.format(
			"RunState=%s RunEaten=%s/%s Floors=%s FloorProgress=%s Version=%s",
			tostring(ReplicatedStorage:GetAttribute("RunState")),
			tostring(ReplicatedStorage:GetAttribute("RunEaten")),
			tostring(ReplicatedStorage:GetAttribute("RunGoal")),
			tostring(ReplicatedStorage:GetAttribute("FloorsUncovered")),
			tostring(ReplicatedStorage:GetAttribute("FloorProgress")),
			tostring(ReplicatedStorage:GetAttribute("PileVersion"))
		)
	end
	fn.Parent = ServerStorage
end

return DebugHooks
