local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Net = require(Shared.Net)

local ToolService = {}

local function stat(playerState, player, value)
	if type(value) == "string" then
		return Config.UPGRADES[value].values[playerState.getLevel(player, value) + 1]
	end
	return value
end

local function blocked(params, origin, target)
	local segment = target - origin
	return segment.Magnitude > 0 and workspace:Raycast(origin, segment, params) ~= nil
end

-- A scoop can pass through food, but never through a slab: floors are locked until the one
-- above is finished (see Config.FLOOR_CLEAR_FRACTION).
local function crossesSlab(ox, oy, oz, tx, ty, tz)
	if oy == ty then
		return false
	end
	local dx, dy = tx - ox, ty - oy
	for storey = 1, Config.STOREYS - 1 do
		local slab = storey * Config.STOREY_HEIGHT
		local a, b = (slab - oy) / dy, (slab + 1 - oy) / dy
		local enter, exit = math.max(0, math.min(a, b)), math.min(1, math.max(a, b))
		-- The slab has no cells on the walkway side.
		if dx > 0 then
			enter = math.max(enter, -ox / dx)
		elseif dx < 0 then
			exit = math.min(exit, -ox / dx)
		elseif ox < 0 then
			return false
		end
		if enter < exit then
			return true
		end
	end
	return false
end

function ToolService.start(playerState, pile, match)
	local announce = Net.get("Announce")
	local eatResult = Net.get("EatResult")
	local toolSwing = Net.get("ToolSwing")
	local Players = game:GetService("Players")
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.RespectCanCollide = true

	local function equip(player, id)
		local tool = type(id) == "string" and Config.TOOLS[id]
		if match.isPlaying() and tool and playerState.toolAvailable(player, id, tool) then
			player:SetAttribute("EquippedTool", id)
		end
	end

	local function use(player, id, ox, oy, oz, dx, dy, dz)
		if type(id) ~= "string" or player:GetAttribute("EquippedTool") ~= id or not match.isPlaying() then
			return
		end
		local tool = Config.TOOLS[id]
		if not tool or not playerState.toolAvailable(player, id, tool) then
			return
		end
		local finite = playerState.finite
		if not (finite(ox) and finite(oy) and finite(oz) and finite(dx) and finite(dy) and finite(dz)) then
			return
		end
		local lengthSquared = dx * dx + dy * dy + dz * dz
		if lengthSquared < 0.98 or lengthSquared > 1.02 then
			return
		end
		local _, head = playerState.characterParts(player)
		if not head then
			return
		end
		local headPosition = head.Position
		if not (finite(headPosition.X) and finite(headPosition.Y) and finite(headPosition.Z)) then
			return
		end
		local tolerance = Config.AIM_ORIGIN_TOLERANCE
		if math.abs(ox - headPosition.X) > tolerance or math.abs(oy - headPosition.Y) > tolerance
			or math.abs(oz - headPosition.Z) > tolerance
		then
			return
		end
		if (Vector3.new(ox, oy, oz) - headPosition).Magnitude > tolerance then
			return
		end
		local profile = playerState.get(player)
		local now = workspace:GetServerTimeNow()
		local cooldown = stat(playerState, player, tool.cooldown)
		if now < player:GetAttribute("NeiFeverUntil") then
			cooldown *= Config.NEI_FEVER_COOLDOWN_MULT
		end
		local nextUse = profile.nextUse or now
		local jitter = math.min(0.03, cooldown * 0.15)
		if now + jitter < nextUse then
			return
		end

		local belly, capacity = player:GetAttribute("Vayiru"), player:GetAttribute("VayiruMax")
		local maxCells = math.min(Config.MAX_CELLS_PER_ACTION, math.floor((capacity - belly) / pile.perCell))
		if maxCells <= 0 then
			return
		end

		local grid = pile.grid
		local map = workspace:FindFirstChild("Map")
		if not map then
			return
		end
		params.FilterDescendantsInstances = {map}
		local direction = Vector3.new(dx, dy, dz).Unit
		local hx, hy, hz = Grid.worldToCell(Config, headPosition.X, headPosition.Y, headPosition.Z)
		local limit = Config.MAX_CELLS_PER_ACTION
		local cone = tool.shape == "cone"
		local ax, ay, az = hx, hy, hz
		local obstructionOrigin = headPosition
		local indices, effectPosition
		if cone then
			indices = grid:cellsInCone(hx, hy, hz, direction.X, direction.Y, direction.Z,
				stat(playerState, player, tool.length), stat(playerState, player, tool.halfAngle), limit)
		else
			local x, y, z, t, distance = grid:raycast(hx, hy, hz, direction.X, direction.Y, direction.Z,
				tool.range / Config.CELL, true)
			if not t or not Grid.isEatable(t) then
				return
			end
			obstructionOrigin = headPosition + direction * (distance * Config.CELL)
			ax, ay, az = x + 0.5, y + 0.5, z + 0.5
			if crossesSlab(hx, hy, hz, ax, ay, az) or blocked(params, headPosition, obstructionOrigin) then
				return
			end
			effectPosition = Vector3.new(Grid.cellCenter(Config, x, y, z))
			if tool.shape == "sphere" then
				indices = grid:cellsInSphere(ax, ay, az, stat(playerState, player, tool.radius), limit)
			else
				indices = grid:cellsInCylinderDown(ax, ay, az,
					stat(playerState, player, tool.radius), stat(playerState, player, tool.depth), limit)
			end
		end
		local sets, karumbu, nei = pile.remove(indices, maxCells, function(idx)
			local tx, ty, tz = grid:coords(idx)
			if crossesSlab(ax, ay, az, tx + 0.5, ty + 0.5, tz + 0.5) then
				return false
			end
			local center = Vector3.new(Grid.cellCenter(Config, tx, ty, tz))
			return not blocked(params, obstructionOrigin, center)
		end)
		if #sets == 0 then
			return
		end
		profile.nextUse = math.max(now, nextUse) + cooldown
		if cone then
			local sum = Vector3.zero
			for _, change in sets do
				sum += Vector3.new(Grid.cellCenter(Config, grid:coords(change[1])))
			end
			effectPosition = sum / #sets
		end

		local amount = #sets * pile.perCell
		belly += amount
		local full = capacity - belly < pile.perCell
		player:SetAttribute("Vayiru", belly)
		player:SetAttribute("Eaten", player:GetAttribute("Eaten") + amount)
		if tool.consumable then
			local remaining = player:GetAttribute(tool.consumable) - 1
			player:SetAttribute(tool.consumable, remaining)
			if remaining == 0 then
				player:SetAttribute("EquippedTool", "Hand")
			end
		end
		if karumbu > 0 then
			player:SetAttribute("Karumbu", player:GetAttribute("Karumbu") + karumbu)
		end
		if nei then
			player:SetAttribute("NeiFeverUntil", now + Config.NEI_FEVER_SECONDS)
			announce:FireClient(player, "NeiFever", {seconds = Config.NEI_FEVER_SECONDS})
		end
		pile.publishRemovals(sets)
		match.progress(amount)
		eatResult:FireClient(player, amount, effectPosition.X, effectPosition.Y, effectPosition.Z, {
			tool = id, karumbu = karumbu, nei = nei, full = full,
		})
		-- Everyone else animates this player's swing (the eater already did, on click).
		for _, other in Players:GetPlayers() do
			if other ~= player then
				toolSwing:FireClient(other, player, id, effectPosition.X, effectPosition.Y, effectPosition.Z)
			end
		end
		if full and not player:GetAttribute("Pass_AutoSell") then -- Auto-Sell pass sells it instead
			announce:FireClient(player, "VayiruFull", {})
		end
	end

	playerState.bindRemote(Net.get("EquipTool"), 1, 6, 4, equip)
	playerState.bindRemote(Net.get("UseTool"), 7, 14, 5, use)
end

return ToolService
