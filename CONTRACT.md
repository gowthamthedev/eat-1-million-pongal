# Build contract: Eat 1 Million Pongal (week-1+ prototype)

Three builders work in parallel: **Claude**, **Codex** and **agy**. Read `GAME_PLAN.md` for the design. This file is the technical contract everyone codes against. **Only edit the files you own.** If you need a contract change, write it under "Requests" in your notes file and work around it for now.

## Project layout (Rojo 7, `default.project.json`)
| Disk | In Roblox | Owner |
|---|---|---|
| `src/shared/Config.luau` | `ReplicatedStorage.Shared.Config` | Claude |
| `src/shared/Net.luau` | `ReplicatedStorage.Shared.Net` | Claude |
| `src/shared/Grid.luau` | `ReplicatedStorage.Shared.Grid` | **Codex** |
| `src/shared/Strings.luau` | `ReplicatedStorage.Shared.Strings` | **agy** |
| `src/server/init.server.luau` + all other `src/server/*.luau` | `ServerScriptService.Server` (a Script; the modules are its children) | **Codex** |
| `src/server/MapBuilder.luau` | `ServerScriptService.Server.MapBuilder` | Claude |
| `src/client/init.client.luau` + all other `src/client/*.luau` | `StarterPlayerScripts.Client` (a LocalScript; the modules are its children) | **agy** |
| `tests/*.luau` | not in game; run with `luau tests/<file>.luau` | each owner prefixes: `tests/grid_*.luau`, `tests/server_*.luau` (Codex), `tests/client_*.luau` (agy) |
| `NOTES_codex.md`, `NOTES_agy.md` | report | each agent |

Tools on this Mac: `luau` (run), `luau-analyze` (type-check), `rojo build default.project.json -o build/pongal.rbxl`. Roblox Studio is **not** available tonight, so test pure logic with `luau`. Roblox API code must be correct by reading the docs and being careful.

In Roblox, `require(script.Parent.X)` / `require(ReplicatedStorage.Shared.X)`. In tests, `require("../src/shared/X")`. **`Grid.luau` and `Config.luau` must stay pure Luau** (no `game`, `Vector3`, `Instance`), so the CLI can test them.

## Coordinates
- Cell coords are **0-based ints** `(x, y, z)`, with `0 <= x < GRID.X` and so on.
- Index: `idx = x + X * (y + Y * z)` (fits in u32).
- The world position of the cell's min corner is `ORIGIN + (x, y, z) * CELL`. The center adds `0.5 * CELL`.
- Out of bounds counts as **SOLID**, except the open side: `x < 0` is **EMPTY air** when `Config.OPEN_NEG_X` (the walkways).
- Storey `k` (0 bottom … 2 top): slab layer `y = 16k` is SOLID everywhere (no shaft, Dec 8). A storey counts as cleared at `Config.FLOOR_CLEAR_FRACTION` (97%) eaten; its leftover cells are then swept (and still count toward the goal). The next storey is reached only by that storey's lift: `Map.Storey{k}.Lift` (doors in the -Z end wall, `RideTrigger` for k ≥ 1) opens via `MapBuilder.setFloorsOpen`, and touching the trigger teleports to `MapBuilder.liftExit(k-1)` after `Config.LIFT_RIDE_SECONDS`. Pongal is filled at `y = 16k+1 … 16k+FILL_HEIGHT`. The vault box is SOLID.
- The slab top world Y for storey k is `(16k + 1) * CELL` = 2, 34, 66 studs. Walkways sit there at world `x ∈ [-48, 0]` (`WALKWAY_WIDTH` 48). Doctor Mama's clinic (the cash-in station) sits against the back wall, out of tool range of the pile (`CLINIC_*` in Config; MapBuilder warns if that breaks). Spawn is on the top walkway.

## Grid module API (Codex implements; agy's client uses it)
```lua
local Grid = require(...Grid)
Grid.EMPTY, Grid.SOLID                        -- 0, 255
Grid.new(sx, sy, sz) -> grid                  -- all EMPTY; grid.sx, grid.sy, grid.sz, grid.buf (buffer)
grid:index(x, y, z) -> number
grid:coords(idx) -> x, y, z
grid:inBounds(x, y, z) -> boolean
grid:get(x, y, z) -> number                   -- OOB -> SOLID, or EMPTY when x<0 and openNegX
grid:set(x, y, z, t)   grid:getIdx(idx)   grid:setIdx(idx, t)
grid.openNegX: boolean                        -- set after new()
Grid.isEatable(t) -> boolean                  -- 1..4
grid:isExposed(x, y, z) -> boolean            -- non-empty, non-solid, with at least one EMPTY 6-neighbour
grid:encodeRLE() -> buffer
Grid.decodeRLE(sx, sy, sz, buf) -> grid
-- Shapes: return an array of indices of EATABLE cells, nearest-first, capped at maxCells
grid:cellsInSphere(cx, cy, cz, r, maxCells) -> {number}            -- center/radius in cell units (floats ok)
grid:cellsInCone(ox, oy, oz, dx, dy, dz, length, halfAngleDeg, maxCells) -> {number}
grid:cellsInCylinderDown(cx, cy, cz, r, depth, maxCells) -> {number}
-- Ray in CELL space (origin in cell units, dir unit). Returns the first non-EMPTY cell (eatable or SOLID) or nil
grid:raycast(ox, oy, oz, dx, dy, dz, maxDist) -> (x, y, z, t)?
-- World <-> cell (pure numbers)
Grid.worldToCell(cfg, wx, wy, wz) -> (cx, cy, cz)  -- floats in cell units (floor them for the cell)
Grid.cellCenter(cfg, x, y, z) -> (wx, wy, wz)
-- Network packing
Grid.packSets({ {idx, t}, ... }) -> buffer      -- 5 bytes each: u32 idx, u8 t
Grid.unpackSets(buf) -> { {idx, t}, ... }
Grid.packMoves({ {from, to}, ... }) -> buffer   -- 8 bytes each: u32 from, u32 to
Grid.unpackMoves(buf) -> { {from, to}, ... }
-- Falling-sand settling (pure; server runs it, the client only animates the resulting moves)
grid:settle(dirty: {[number]: true}, maxMoves) -> (moves: { {from, to} }, stillDirty: {[number]: true})
--   rule 1: an eatable cell with EMPTY directly below falls 1 cell.
--   rule 2 (avalanche): else if one of the 4 diagonal-below cells is EMPTY and the side cell next to it is EMPTY too, slide there.
--   A move puts the type at `to` and makes `from` EMPTY. It marks the neighbours of `from` dirty. Never move SOLID. Deterministic order.
```
`cfg` is the `Config` table.

## Networking (see `src/shared/Net.luau` for exact args)
- Server is authoritative. On join it sends `PileSnapshot(version, sx, sy, sz, rle)`.
- Every change goes out as `PileDelta(version, sets, moves)`, with version incrementing by exactly 1 per delta. If the client sees a gap, it fires `RequestSnapshot`.
- Removals are `sets` with t = 0. Settling is `moves`. The server batches settling about 10 times a second.
- The client sends `UseTool(toolId, ox, oy, oz, dx, dy, dz)` while the button is held, at most at the tool's rate. The server re-checks everything (cooldown, origin within `AIM_ORIGIN_TOLERANCE` of the head, unlock, consumable charges, capacity, range, `MAX_CELLS_PER_ACTION`). It does its own DDA raycast, computes the shape, removes cells up to the belly space left, credits the belly, then fires `PileDelta` to all players and `EatResult(amount, x, y, z, info)` to the eater with `info.tool = toolId`.
- Shapes: Hand/Spoon/Cooker = sphere at the hit cell. Kadai = cone from the player's head along the aim. Anda = cylinder downward from the hit cell.

## State: attributes (the client reads these, the server writes them)
**Player:** `Vayiru`, `VayiruMax`, `Rupees`, `ThangaKaasu`, `Karumbu`, `CashMult`, `EquippedTool` (string), `Lvl_<upgradeId>` (number, 0 = base), `CookerCharges`, `NeiFeverUntil` (`workspace:GetServerTimeNow()` seconds), `Eaten` (this run).
**ReplicatedStorage:** `RunState` ("Playing" | "Complete" | "Resetting"), `RunStart` (server time), `RunEaten`, `RunGoal`, `PerCell`, `FloorsUncovered` (1 = only the top storey; 3 = all), `FloorProgress` (0-100: how finished the current floor is, 100 = cleared), `PileVersion`. Announce `LiftRide {floor}` plays the client's fade.

Tool unlocked = `Lvl_Unlock_<Tool> >= 1` (Hand is always unlocked). The stat value is `Config.UPGRADES[id].values[level + 1]`.

## Map hooks (Claude's MapBuilder creates; Codex's server binds)
- `workspace.Map.Storey<k>.Clinic`: a Model (Doctor Mama's desk; its `Glucometer` part is used by the client sugar-check effect) with a `ProximityPrompt` named `DepositPrompt` (k = 0,1,2) → server: Rupees += floor(Vayiru * CashMult); Vayiru = 0; `Announce("Deposit", {rupees, pongal, sugar})`. `Vayiru`/`VayiruMax` are shown as blood sugar (`Config.sugarReading`, 90-500 mg/dL). The pile is all sakkarai pongal; it is drawn client-side as terrain (`Config.PILE_STYLE`).
- `workspace.Map.Vault`: a Model with a `ProximityPrompt` named `VaultPrompt`, enabled by the server when `RunEaten >= RunGoal` → server completes the run.
- `workspace.Map.SpawnLocation` on the top walkway.
- `MapBuilder.build()` is called by the server's `init.server.luau` **before** players spawn. `MapBuilder.onReset()` is called when the pile regenerates.

## Client (agy) must deliver
1. **PileRenderer**: keeps a client grid in sync (snapshot + deltas). It draws only the **exposed** cells of chunks within `viewChunks` of the camera, using **pooled Parts** (Ball shape ~2.4 studs, Anchored, **CanCollide = true** so your own character walks on the pile, CanQuery false, CanTouch false, CastShadow per tier). Colour by type, with a small random tint. Rebuild dirty chunks within `REBUILD_BUDGET_MS` per frame. Animate `moves` (tween from the old to the new position).
2. **Input**: PC: hold left mouse to use the equipped tool (aim = camera ray through the mouse), keys 1–5 equip, Shift sprint, scroll to cycle tools. Touch: hold anywhere not on a UI element, plus on-screen tool buttons. Fire `UseTool` at the tool's (client-side) cooldown.
3. **FxController**: debris (unanchored small balls, count = tier `debris`, lifetime `DEBRIS_LIFETIME`, they fly toward the player then fade), +N popups (BillboardGui) from `EatResult`, a Cooker blast with lots of debris and camera shake, steam/ghee sparkles, and Lighting effects per tier (Bloom, SunRays, DepthOfField, Atmosphere on High/Ultra). **Auto quality**: start from `UserGameSettings.SavedQualityLevel`, measure FPS for 10 s, step down if under 40.
4. **HUD**: top counter `RunEaten / RunGoal` with a progress bar, run timer, Vayiru bar (turns red with "FULL!"), Rupees, Thanga Kaasu, Karumbu, tool hotbar (unlocked tools only), Upgrades menu (tabs Vayiru / Spoon / Kadai / Anda, each card shows current → next value, cost, and Buy / MAX / locked, firing `BuyUpgrade`), Announce banners, a RunComplete results screen ("PONGALO PONGAL!"), a Graphics menu (Auto / Low / Medium / High / Ultra), and a language toggle (EN / தமிழ் / Tanglish) via `Strings.luau`. Mobile-friendly sizes (use Scale and UIScale). Warm Tamil-festival look: turmeric yellow, banana-leaf green, kolam white, terracotta.

## Server (Codex) must deliver
`init.server.luau` (boot: `Net.setup()`, `MapBuilder.build()`, generate the pile, services), `PileService` (generation per the Config layout, PerCell, version, snapshot/delta broadcast, settle loop), `PlayerState` (attributes, belly, rupees, Thanga Kaasu persistence via DataStore wrapped in pcall, so it works without API access), `ToolService` (validation + shapes + Nei Fever + Karumbu rewards), `UpgradeService` (BuyUpgrade with requires/requiresMaxed, attribute updates, VayiruMax/CashMult refresh), `MatchService` (timer, floors uncovered, vault prompt, RunComplete, reset after `RESET_DELAY`: regenerate, reset per-run attributes, keep ThangaKaasu), and Grid with **luau CLI tests** (`tests/grid_*.luau`, which exit non-zero on failure).

## Definition of done tonight
`rojo build default.project.json -o build/pongal.rbxl` succeeds. `luau-analyze` shows no errors in Grid/Config. All tests pass. Each notes file lists what's done, what's untested in Studio, and any requests.

- Dec 8: RemoteEvent `ToolSwing` S->C (player, toolId, x, y, z), sent to everyone but the eater after a successful UseTool, so other clients play that player's tool animation (client/ToolVisuals).
