# Eat 1 Million Pongal

A multiplayer Roblox game where players eat their way through three floors of sweet pongal to reach a hidden vault.

![Eat 1 Million Pongal cover](docs/media/cover-art.jpg)

*Cover art* (AI-generated)

## Gameplay

Players share a million-pongal goal, but each player manages their own blood sugar and rupees. Every trip to the clinic is a chance to choose between eating more per trip, earning more per sale, or cutting through the pile faster.

1. **Eat** sakkarai pongal, a sweet rice dish made with jaggery. Hold to scoop by hand. Each bite raises the blood sugar meter.
2. **Sell** what you’ve eaten at Dr. Mama’s Clinic for rupees. The visit resets the meter. Once it fills, you need a checkup before you can eat again.
3. **Upgrade** Sweet Tooth to eat more between visits or Doctor Bonus to increase your payout. Spend rupees on tools and improve their speed and reach.
4. **Clear the house** together. Eating 97% of a floor clears the remaining crumbs. Take the lift down and open the vault after clearing the bottom floor.

## Key features

- **Distinct tools.** The Spoon scoops around the aim point, the Kadai sweeps a cone in front of the player, and the Anda digs a vertical shaft. Maxing out Spoon size and speed unlocks the option to buy the Kadai.
- **A shifting pile.** Dig into the base and the pongal above slides into the gap, changing where the next scoop will land.
- **Temporary boosts.** A sugar rush increases movement speed. Finding ghee triggers Nei Fever, halving tool cooldowns for ten seconds.
- **Desktop and touch controls** with interface text in English, Tamil, and Tanglish.

## In-game screenshots

| Top floor | Sakkarai pongal close-up |
| --- | --- |
| ![Top floor of the house](docs/media/top-floor.jpg) | ![Surface of the pongal pile](docs/media/pile-closeup.jpg) |
| **Kadai tool** | **Gameplay HUD** |
| ![Kadai equipped in game](docs/media/kadai-tool.jpg) | ![Gameplay with the heads-up display](docs/media/gameplay-hud.jpg) |

## How it works

**Stack** — Luau, Roblox Studio, Roblox Terrain, and Rojo 7. Python scripts in [tools/](tools/) generate textures, sprites, and meshes.

### Simulating the pile

[Grid.luau](src/shared/Grid.luau) stores a 48 × 48 × 48 grid in a buffer, using one byte per cell. [PileService.luau](src/server/PileService.luau) assigns each edible cell a share of the million-pongal goal. This lets the server track the entire house without creating a separate physics object for every serving.

After a scoop, the server runs a falling-sand simulation around the changed cells. Unsupported cells fall straight down or slide diagonally into an opening. Solid floors stay fixed. Each update has a move limit, and unfinished work carries over to the next update.

### Rendering the surface

[PileRenderer.luau](src/client/PileRenderer.luau) reconstructs the grid from a server snapshot and applies incremental changes. [PileTerrain.luau](src/client/PileTerrain.luau) groups eight cells into each 4-stud Terrain voxel. The fraction still filled determines the voxel’s occupancy, so scoops leave smooth dents. The renderer places cashews, raisins, and cardamom on the resulting surface.

### Server authority and anti-cheat

[ToolService.luau](src/server/ToolService.luau) checks the equipped tool, unlocks, aim origin, direction, cooldown, and obstructions. The server determines which cells a scoop removes and caps each action at 400 cells. [PlayerState.luau](src/server/PlayerState.luau) also rate-limits remote requests.

[MatchService.luau](src/server/MatchService.luau) calculates clinic payouts from the amount eaten and the player’s cash multiplier. [UpgradeService.luau](src/server/UpgradeService.luau) checks prerequisites, level limits, and available rupees against [Config.luau](src/shared/Config.luau) before charging the player.

## Run locally

Install Rojo 7 and Roblox Studio. From the repository root, build the place using [default.project.json](default.project.json).

```sh
mkdir -p build
rojo build default.project.json -o build/pongal.rbxl
```

Open `build/pongal.rbxl` in Roblox Studio and press **Play**. Aim at the pile and hold the mouse button or touch the screen to scoop.

If Rojo reports invalid UTF-8 in a file beginning with `._` on macOS, build from a clean checkout without AppleDouble metadata files.

## Tests

With the Luau CLI on your path, run all seven test files from the repository root.

```sh
for test in tests/*.luau; do
  luau "$test" || exit 1
done
```

The [tests](tests/) cover grid storage, geometry, settling and move replay, admin authorization, number formatting, graphics quality selection, and localized strings. Use Studio to check multiplayer interactions and Terrain rendering.

## Project status

Playable prototype with a three-floor run, clinic economy, tool upgrades, and a vault finish. [GAME_PLAN.md](GAME_PLAN.md) includes future ideas beyond the current build.
