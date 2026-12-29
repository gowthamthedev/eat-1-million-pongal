# Launch checklist (Thai Pongal, 14–15 Jan 2027)

Built on 29 Dec: Robux shop, sound and music, first-time guide, all-time leaderboard, badges and the new run length. In Studio everything works, but the shop, badges and leaderboard only go fully live once the game is published and the ids below are pasted in.

## 1. Publish the place (you)
1. In Studio: **File → Publish to Roblox**, then name the game and set Genre.
2. **Game Settings → Security**: turn on **Enable Studio Access to API Services**. Saving, the leaderboard and the shop's receipt log all need it.

## 2. Make the passes, products and badges (you, in the Creator Dashboard)
Open create.roblox.com → your game → **Monetization**. Create each item, copy its id, and paste it into `src/shared/Shop.luau` in place of the `0`. Prices are a suggestion: change them on the dashboard and the shop shows the real price by itself.

| In Shop.luau | Type | What it does | Suggested price |
|---|---|---|---|
| `DoubleRupees` | Game Pass | Doctor Mama pays 2x every visit | 99 |
| `AutoSell` | Game Pass | A full belly sells itself, no walk to the clinic | 149 |
| `VIP` | Game Pass | Belly holds 50% more | 199 |
| `StarterPack` | Developer Product | +₹1,500 and 3 cooker blasts (this run) | 49 |
| `SpoonNow` | Developer Product | Unlock the Spoon now (this run) | 25 |
| `KadaiNow` | Developer Product | Unlock Spoon + Kadai now (this run) | 75 |
| `CookerBlast` | Developer Product | +5 pressure cooker blasts (this run) | 15 |

**Badges** (Engagement → Badges). Roblox lets you make a few free badges a day; after that each one costs Robux. Paste the ids into `Shop.BADGES`:
`Welcome` (joined), `FirstSale` (first sale to the doctor), `Floor2`, `Floor3` (the team opened that floor), `Pongalo` (helped open the vault), `SpeedRun` (a run under 20 min), `Lakh` (1,00,000 pongal eaten in total).

Anything still `0` is skipped safely: the shop shows "SOON" and no badge is given.

## 3. Turn on the player-list leaderboard (you, optional)
Creator Dashboard → your game → **Leaderboards**: register the data store **`PongalEatenAllTime_v1`** and turn on **Active leaderboard**. That adds Friends / Global tabs to the player list. The wooden "Top Pongal Eaters" boards next to each clinic work without this step.

## 4. Test on your phone (you)
- Studio → **Test → Player Emulator**: try a phone size and **Show Preroll Ad**.
- Once the real ids are in, test a purchase in Studio: Roblox shows its test purchase prompt there and charges nothing. Then check that the item arrives.

## How long a run takes (tools/pace_model.py)
Rough model after the 29 Dec retune (belly tops out at 6,500 instead of 25,000; Spoon ₹600, Kadai ₹3,500, Anda ₹35,000):

| Players in the server | Run length |
|---|---|
| 1 | about 27–34 min |
| 2 | about 15–19 min |
| 4 | about 10–12 min |
| 8 | about 7–9 min |

Check this in real playtests with friends (4–8 Jan) and adjust `src/shared/Config.luau`.

## Studio test shortcuts (server side, Studio only)
`game.ServerStorage.PongalDebug:Invoke(cmd)` with `"finish"`, `"win"`, `"reset"`, `"deposit"`, `"eatfloor"`, `"progress", n`.
