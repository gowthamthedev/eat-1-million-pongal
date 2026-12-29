--!strict
-- Eat 1 Million Pongal: every tunable number lives here.
-- Owner: Claude. Pure Luau (no Roblox types), so the luau CLI tests can load it too.

local Config = {}

----------------------------------------------------------------------
-- World / grid
----------------------------------------------------------------------
Config.CELL = 2 -- studs per grid cell
Config.ORIGIN = { x = 0, y = 0, z = 0 } -- world position of the MIN corner of cell (0,0,0)
Config.GRID = { X = 48, Y = 48, Z = 48 } -- cells. Coordinates are 0-based.

-- Building: 3 storeys stacked inside the grid. Storey k (0 = bottom, 2 = top)
-- has a SOLID slab at y = k*STOREY_HEIGHT, and pongal filled on top of it
-- up to FILL_HEIGHT cells.
Config.STOREYS = 3
Config.STOREY_HEIGHT = 16
Config.FILL_HEIGHT = 12
-- The pile is a heap, not a box: it slopes down toward the walkway (x = 0) over HEAP_SLOPE_CELLS
-- at one cell down per HEAP_SLOPE_RUN cells (gentle enough that settling leaves it alone), and
-- the top has soft dips.
Config.HEAP_FRONT_HEIGHT = 6
Config.HEAP_SLOPE_RUN = 2
Config.HEAP_DIP_SCALE = 7 -- cells across one dip
Config.HEAP_SURFACE_PITS = 0.35 -- chance each top cell is left out, so the surface is lumpy, not rows

-- Floors are locked (Dec 8): every slab is solid. A storey's floor below opens only when the
-- storey is finished (FLOOR_CLEAR_FRACTION of its pongal eaten). Then the leftover crumbs are
-- swept away (they still count toward GOAL) and the lift door in the -Z end wall opens.
-- LIFT is the door opening in that wall, in world studs along X (the walkway runs x = -48..0).
Config.LIFT = { x0 = -30, x1 = -18, height = 13, depth = 10 }

-- Vault on the bottom storey: a SOLID block the pile sits on. MapBuilder puts the model there.
Config.VAULT = { x0 = 21, x1 = 26, y0 = 1, y1 = 2, z0 = 21, z1 = 26 }

-- The -X side of the grid is open air (the walkways are there), so faces on that side are visible.
-- Every other out-of-bounds neighbour counts as SOLID (building walls).
Config.OPEN_NEG_X = true

-- Walkway strip outside the grid on the -X side, one per storey (world studs). Wide enough to
-- breathe, and so the doctor's clinic can sit out of tool range of the pile (see CLINIC_*).
Config.WALKWAY_WIDTH = 48
-- The doctor's clinic sits against the back wall. Its prompt reach plus the longest tool range
-- (26 studs) must stay short of the pile face at x = 0, so you can't eat and cash in from one spot.
Config.CLINIC_FROM_WALL = 10 -- studs from the back wall to the doctor's desk
Config.CLINIC_PROMPT_DISTANCE = 10

----------------------------------------------------------------------
-- Cell types (1 byte each in the grid buffer)
----------------------------------------------------------------------
Config.CellType = {
	EMPTY = 0,
	VEN = 1, -- ven pongal: no longer generated (the pile is all sakkarai since Dec 8); kept so ids stay stable
	SAKKARAI = 2, -- sakkarai pongal (jaggery sweet pongal): the whole pile
	PAANAI = 3, -- clay pot: +3 Karumbu
	NEI = 4, -- ghee: starts Nei Fever
	SOLID = 255, -- slabs, vault, walls. Never eaten, never moves, never rendered as pongal.
}

-- Chance per filled cell at generation time.
-- Every other filled cell is sakkarai pongal.
Config.SPAWN_CHANCE = { PAANAI = 0.006, NEI = 0.001 }
Config.KARUMBU_REWARD = { [3] = 3 }

----------------------------------------------------------------------
-- Blood sugar. The player attribute "Vayiru" holds the pongal eaten since the last doctor visit
-- and "VayiruMax" the limit. The HUD shows it as a blood sugar reading from BASE (empty) to MAX
-- (full: you must see the doctor before eating more). Above RUSH_FRACTION you get a sugar rush.
----------------------------------------------------------------------
Config.SUGAR = { BASE = 90, MAX = 500, RUSH_FRACTION = 0.6, RUSH_SPEED_BONUS = 6 }

function Config.sugarReading(eaten: number, limit: number): number
	local s = Config.SUGAR
	local ratio = if limit > 0 then math.clamp(eaten / limit, 0, 1) else 0
	return math.floor(s.BASE + (s.MAX - s.BASE) * ratio + 0.5)
end

----------------------------------------------------------------------
-- Run
----------------------------------------------------------------------
Config.GOAL = 1_000_000 -- server sets PerCell = ceil(GOAL / pongalCellCount) at generation
Config.RESET_DELAY = 30 -- seconds after the vault opens before the pile regenerates
Config.VAULT_THANGA_BONUS = 100
Config.FLOOR_CLEAR_FRACTION = 0.97 -- a storey is finished when this share of its pongal is eaten
Config.LIFT_RIDE_SECONDS = 0.45 -- the screen fades while the lift takes you down

----------------------------------------------------------------------
-- Player
----------------------------------------------------------------------
Config.WALK_SPEED = 16
Config.SPRINT_SPEED = 26
Config.NEI_FEVER_SECONDS = 10
Config.NEI_FEVER_COOLDOWN_MULT = 0.5 -- tool cooldowns are multiplied by this during Nei Fever
Config.MAX_CELLS_PER_ACTION = 400 -- hard server cap per tool use
Config.AIM_ORIGIN_TOLERANCE = 12 -- studs: client aim origin must be this close to the server's head position

----------------------------------------------------------------------
-- Admin Panel access control (pure Luau; enforced server-side in AdminService)
----------------------------------------------------------------------
Config.ADMINS = {
	allowInStudio = true, -- anyone in Roblox Studio playtest can use the admin panel
	userIds = {} :: { number }, -- explicit Roblox UserIds allowed in live servers
	groupId = 0, -- optional group ID for rank-based admin access (0 = disabled)
	minGroupRank = 255, -- minimum group rank if groupId > 0
}

----------------------------------------------------------------------
-- Tools. Shapes are measured in CELLS, cooldowns in seconds, range in studs.
-- Stats marked by an upgrade id get their value from that upgrade's current level.
----------------------------------------------------------------------
Config.TOOL_ORDER = { "Hand", "Spoon", "Kadai", "Anda", "Cooker" }

Config.TOOLS = {
	Hand = { shape = "sphere", radius = 0.6, cooldown = 0.18, range = 22, unlock = nil },
	Spoon = { shape = "sphere", radius = "Spoon_Size", cooldown = "Spoon_Speed", range = 26, unlock = "Unlock_Spoon" },
	Kadai = { shape = "cone", length = "Kadai_Reach", halfAngle = "Kadai_Width", cooldown = "Kadai_Speed", range = 6, unlock = "Unlock_Kadai" },
	Anda = { shape = "cylinderDown", radius = "Anda_Radius", depth = "Anda_Depth", cooldown = "Anda_Speed", range = 26, unlock = "Unlock_Anda" },
	-- Consumable blast. Uses the player's CookerCharges attribute instead of an unlock.
	Cooker = { shape = "sphere", radius = 5, cooldown = 1.5, range = 40, consumable = "CookerCharges" },
}

----------------------------------------------------------------------
-- Upgrades. Level 0 = base value (values[1]). Buying moves to the next level.
-- costs[i] is the price to go from level i-1 to level i. #costs == #values - 1.
-- requires: another upgrade id that must be at its max level first.
----------------------------------------------------------------------
Config.UPGRADE_ORDER = {
	"Vayiru", "CashBonus",
	"Unlock_Spoon", "Spoon_Size", "Spoon_Speed",
	"Unlock_Kadai", "Kadai_Reach", "Kadai_Width", "Kadai_Speed",
	"Unlock_Anda", "Anda_Radius", "Anda_Depth", "Anda_Speed",
}

Config.UPGRADES = {
	Vayiru = {
		name = "Sweet Tooth", desc = "Eat more sakkarai pongal before you need the doctor.", category = "Vayiru",
		-- Pacing (Dec 29, tools/pace model): a smaller top belly means more clinic trips, so a solo
		-- run lasts ~25-35 min (2 players ~15-19, 4 players ~10-12). Was 300..25000 (solo ~8-11 min).
		values = { 300, 480, 720, 1050, 1450, 1950, 2600, 3400, 4300, 5300, 6500 },
		costs = { 100, 300, 700, 1400, 2600, 4400, 7000, 10500, 15000, 21000 },
	},
	CashBonus = {
		name = "Doctor Bonus", desc = "The doctor pays more for every sugar check.", category = "Vayiru",
		values = { 1, 1.25, 1.5, 1.75, 2, 2.5 },
		costs = { 500, 4000, 15000, 40000, 90000 },
	},

	Unlock_Spoon = { name = "Unlock Spoon", desc = "Scoops every pongal around where you aim.", category = "Spoon", values = { 0, 1 }, costs = { 600 } },
	Spoon_Size = { name = "Size", desc = "Bigger scoops.", category = "Spoon", requires = "Unlock_Spoon",
		values = { 1.6, 2.0, 2.4, 2.8, 3.2 }, costs = { 250, 400, 600, 900 } },
	Spoon_Speed = { name = "Speed", desc = "Scoop more often.", category = "Spoon", requires = "Unlock_Spoon",
		values = { 0.35, 0.30, 0.26, 0.22, 0.18 }, costs = { 300, 450, 700, 1000 } },

	Unlock_Kadai = { name = "Unlock Kadai", desc = "Swing it to scoop everything in front of you.", category = "Kadai",
		requiresMaxed = { "Spoon_Size", "Spoon_Speed" }, values = { 0, 1 }, costs = { 3500 } },
	Kadai_Reach = { name = "Reach", desc = "Scoops farther ahead.", category = "Kadai", requires = "Unlock_Kadai",
		values = { 5, 6, 7, 8, 9 }, costs = { 2200, 3500, 5500, 8500 } },
	Kadai_Width = { name = "Width", desc = "Wider swing (degrees).", category = "Kadai", requires = "Unlock_Kadai",
		values = { 30, 35, 40, 45, 50 }, costs = { 2700, 4000, 6000, 9000 } },
	Kadai_Speed = { name = "Speed", desc = "Swing more often.", category = "Kadai", requires = "Unlock_Kadai",
		values = { 0.40, 0.35, 0.30, 0.26, 0.22 }, costs = { 3000, 4500, 7000, 11000 } },

	Unlock_Anda = { name = "Unlock Anda", desc = "Slam it down to dig straight through the pile.", category = "Anda",
		requiresMaxed = { "Kadai_Reach", "Kadai_Width", "Kadai_Speed" }, values = { 0, 1 }, costs = { 35000 } },
	Anda_Radius = { name = "Size", desc = "Wider hole.", category = "Anda", requires = "Unlock_Anda",
		values = { 2, 2.5, 3, 3.5, 4 }, costs = { 36000, 45000, 55000, 65000 } },
	Anda_Depth = { name = "Depth", desc = "Digs deeper per slam.", category = "Anda", requires = "Unlock_Anda",
		values = { 6, 8, 10, 12, 14 }, costs = { 36000, 46000, 58000, 70000 } },
	Anda_Speed = { name = "Speed", desc = "Slam more often.", category = "Anda", requires = "Unlock_Anda",
		values = { 0.60, 0.50, 0.42, 0.36, 0.30 }, costs = { 40000, 52000, 64000, 78000 } },
}

----------------------------------------------------------------------
-- Rendering / FX tiers (client)
----------------------------------------------------------------------
Config.CHUNK = 16 -- cells per chunk edge
-- How the client draws the pile: "terrain" = one soft continuous mass of smooth terrain
-- (PileTerrain), "lumps" = one part per exposed cell (PileRenderer + PongalLook, the old look).
Config.PILE_STYLE = "terrain"
Config.GRAPHICS = {
	Low = { viewChunks = 2, debris = 3, shadows = false, effects = "minimal" },
	Medium = { viewChunks = 3, debris = 8, shadows = false, effects = "steam" },
	High = { viewChunks = 4, debris = 14, shadows = true, effects = "full" },
	Ultra = { viewChunks = 6, debris = 22, shadows = true, effects = "ultra" },
}
Config.GRAPHICS_ORDER = { "Low", "Medium", "High", "Ultra" }
Config.DEBRIS_LIFETIME = 3
Config.REBUILD_BUDGET_MS = 4 -- client chunk rebuild time budget per frame

----------------------------------------------------------------------
-- Colours (RGB 0-255) so pure-Luau code can carry them.
----------------------------------------------------------------------
Config.COLORS = {
	VEN = { 244, 228, 184 }, -- cream rice + moong dal (client lumps vary toward dal yellow)
	SAKKARAI = { 200, 128, 62 }, -- jaggery gold-brown
	PAANAI = { 168, 84, 50 },
	NEI = { 255, 226, 120 },
}

return Config
