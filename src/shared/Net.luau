--!strict
-- Remote names and a tiny helper. Owner: Claude.
-- Server calls Net.setup() once at startup. Clients call Net.get(name), which waits for it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

-- RemoteEvents. Arguments are listed as (direction) args.
Net.EVENTS = {
	-- S->C  (version: number, sx: number, sy: number, sz: number, rle: buffer)   full pile; sent on join / on request / on reset
	"PileSnapshot",
	-- S->C  (version: number, sets: buffer, moves: buffer)   see Grid.packSets / Grid.packMoves. Apply sets first, then moves in order.
	"PileDelta",
	-- C->S  ()   client missed a version; server replies with PileSnapshot to that player
	"RequestSnapshot",
	-- C->S  (toolId: string, originX, originY, originZ, dirX, dirY, dirZ: numbers)   aim ray in world studs; dir is a unit vector
	"UseTool",
	-- C->S  (toolId: string)
	"EquipTool",
	-- C->S  (upgradeId: string)
	"BuyUpgrade",
	-- S->C (to the eater only)  (amount: number, x: number, y: number, z: number, info: {karumbu: number?, nei: boolean?, full: boolean?})
	"EatResult",
	-- S->C  (key: string, args: {[string]: any})   keys: "FloorUncovered" {floor}, "VayiruFull" {}, "NeiFever" {seconds},
	--        "Deposit" {rupees, pongal, sugar}, "UpgradeBought" {id, level}, "UpgradeFailed" {id, reason}, "VaultReady" {}, "PongaloPongal" {name}
	"Announce",
	-- S->C  (results: {time: number, eaten: number, thanga: number, newBest: boolean})
	"RunComplete",
	-- S->C (to everyone but the eater)  (player: Player, toolId: string, x, y, z: numbers)   a successful tool use, so
	--        other clients play that player's tool animation (ToolVisuals); x, y, z is where it bit
	"ToolSwing",
	-- C->S  (action: string, payload: {[string]: any}?)   admin panel command (server-validated via AdminService)
	"AdminCommand",
	-- S->C  (kind: string, data: any)   admin sync/logs/feedback to authorized admins only
	"AdminSync",
	-- C->S  (itemKey: string)   a Shop.PASSES / Shop.PRODUCTS key; the server opens the Robux prompt
	"ShopBuy",
	-- C->S  ()   the first-time guide is finished or skipped; saved so it never shows again
	"GuideDone",
}

-- RemoteFunctions (none yet)
Net.FUNCTIONS = {}

local FOLDER_NAME = "Net"

function Net.setup()
	assert(RunService:IsServer(), "Net.setup is server-only")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for _, name in Net.EVENTS do
		if not folder:FindFirstChild(name) then
			local e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = folder
		end
	end
	for _, name in Net.FUNCTIONS do
		if not folder:FindFirstChild(name) then
			local f = Instance.new("RemoteFunction")
			f.Name = name
			f.Parent = folder
		end
	end
end

function Net.get(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.getFunction(name: string): RemoteFunction
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteFunction
end

return Net
