# Eat 1 Million Pongal — Game Plan

A Tamil-themed Roblox "eat-the-pile" game, inspired by the loop in *I Have To Eat 1 MILLION Cookies in Roblox* (analysed frame by frame, ~16.5 min video covering a full 36:48 run).

---

## Part 1 — What the cookie game actually is

### The core loop (one run ≈ 35–40 min)
1. You spawn in a huge warehouse **completely filled with a physical pile of cookies**. Top bar: `0 / 1,000,000` and a run **timer**.
2. **Click cookies to eat them** (+8, +12 per click with your hand). Floating `+N` numbers everywhere.
3. Your **belly** fills (bottom-left bar `0 / 300`). When it shows **FULL!** you can't eat more.
4. Walk back to the **deposit station** (a giant COCOA mug with a "COOKIES DUNKED" counter) and press E to deposit → belly becomes **cash**.
5. Spend cash in **Upgrades**: bigger belly, more cash per cookie, then new **tools**.
6. Eating carves the pile down and **uncovers new floors** ("FLOOR 02 UNCOVERED! Take the lift down!"). (Dec 8: floors are sealed; finish 97% of a floor and its carved lift door opens and takes you down.)
7. At the bottom: a **VAULT**. Hit 1,000,000 → "Hold to open vault" → escape cutscene (Santa's sleigh) → **results screen**: mode, **your time (NEW BEST!)**, cookies eaten, vault bonus diamonds → back to lobby.

So it's **not** an endless simulator. It's a **timed run with a finish line**. Upgrades and cash reset each run, diamonds carry over, and replay value comes from beating your best time and harder modes.

### Tool progression (this is the whole game's "feel")
| Tool | Unlock | What it does | Upgrade stats seen |
|---|---|---|---|
| Hand | start | click one spot, +8–12 | – |
| Magnet | $450 (~3 min) | pulls in every cookie around where you aim | Range 5.5→7.5 studs, Pull 52→76/pull, Speed 2.9→4.0/s |
| Vacuum | max Magnet first (~8.5 min) | sucks every cookie in front of you | Width 8→12, Power 120→200, Reach 11→16 |
| Drill | $40,000 (~14 min) | "bores straight down, the best tool there is" | Power 185→250/turn, Speed 4.3→6.2/s, Length 11→25 studs |
| TNT / Nuke | Robux | blows up a chunk of the pile | – |

Each tool rule is "max the previous tool before you can unlock the next", so players always have something to buy.

### Economy numbers seen
- **Bigger Belly**: 300 → 600 → 1,100 → 1,800 → … → 4,200 → 6,000 → 8,500 → 12,000 → 17,000 → 25,000 (MAX). Costs went $80, $250, … $4,500, … $33,000.
- **Cash Bonus**: x1 → x1.25 ($300) → x1.5 ($2,500) → x1.75 ($15,000) → x2 ($52,500) → x2.5 ($150,000).
- **Cookie Chute** (extra deposit points on lower floors): $1,200, then $9,500. These save walking back up.
- **Milestones in the run**: magnet ~3:00 · vacuum ~8:30 · drill ~14:00 · Floor 2 ~15:30 · Floor 3 ~25:00 · vault ~33:00 · 1M at 36:48.

### Currencies
- **Cash ($)**: per-run, from deposits.
- **Diamonds**: persistent, trickle in during the run, plus a **Vault Bonus (100)** at the end.
- **Candy Canes**: event currency from special "Christmas cookies" (+1) and "Santa's presents" hidden in the pile (+3).

### Monetization (all on screen at once, right-side stack, rotating tags "OP!", "FOREVER", "30 MIN", "% OFF")
| Item | Robux (approx.) |
|---|---|
| Magnet Now / Vacuum Now (skip ahead) | 9 / 16 |
| 5 Min Drill | 5 |
| TNT (one blast) | 26 |
| Diamond Rush / Cash Rush (30 min) | 24 / 32 |
| Starter Pack | 40 |
| 2x Diamonds (forever) | 80 |
| 2x Cash (forever) | 96 |
| VIP | 200 |
| Nuke ("drop the nuke") | 240 |
| Auto Deposit (forever) | 320 |
| Big Belly Bundle | bundle |

The sneakiest one: after every deposit it shows **"That deposit: +$588 · With 2x Cash: +$1,176"**. That's a constant soft upsell. There's also a gift system ("THANK YOU! TNT (THIS ROUND)"), which means other players can buy boosts for the whole server.

### Why it works
1. **One giant, clear number**: `0 / 1,000,000` is always on screen.
2. **Physical destruction** feels great: you visibly carve through a mountain.
3. **The belly cap forces trips back**, so upgrading belly size feels huge.
4. **Each tool changes how you play**, not just a +10% stat.
5. **Floors reveal over time**, so the map feels like it's opening up.
6. **A finish line plus a timer** makes runs replayable ("NEW BEST!") and easy for YouTubers to film.
7. **Constant upsells inside the flow** (skip tools, 2x cash preview, gifting).

---

## Part 2 — Our game: **Eat 1 Million Pongal** 🍚

**Title**: *Eat 1 Million Pongal* (rides the "Eat 1 Million X" search trend). **Hard mode: "1 CRORE"** (10M). That's an Indian number twist on the same idea.

**Launch target: Thai Pongal, mid-January 2027** (Bhogi → Thai Pongal → Maattu Pongal → Kaanum Pongal, around 14–17 Jan; confirm exact dates). That's ~5 weeks from now, which is tight but doable for an MVP.

### Theme mapping
| Cookie game | Our version |
|---|---|
| Cookie | **Ven Pongal** blob (yellow, pepper, cashew on top) |
| Special "Christmas cookie" | **Golden Sakkarai Pongal** (sweet, brown) → +1 **Karumbu** (sugarcane, event currency) |
| Santa's present in the pile | **Mann Paanai** (clay Pongal pot) → +3 Karumbu |
| Belly | **Thattu** (plate) meter ("Thattu FULL! Go dip it in Sambar!"). Internal attribute is still `Vayiru`. |
| COCOA mug deposit station (take cookies → dunk in cocoa → eat → cash) | **Giant brass sambar vaali** with coconut chutney on a banana leaf: take pongal → dip in sambar → eat → ₹. Sign: "SAMBAR-LA DIP!" (changed from Filter Kaapi on Dec 8: nobody dips pongal in kaapi) |
| Cookie Chute | **Tiffin Carrier Drop** on lower floors |
| Cash $ | **Rupees ₹** |
| Diamonds | **Thanga Kaasu** (gold coins), persistent |
| Hand | **Kai**: eating with your hand, Tamil style 🙌 |
| Magnet | **Spoon** (steel spoon): scoops everything around where you aim |
| Vacuum | **Kadai**: swing it to scoop up everything in front of you |
| Drill | **Anda** (giant wedding-cooking vessel): slam it down to dig straight through the pile |
| TNT | **Pressure Cooker**: whistle, whistle, BOOM, one blast |
| Nuke | **Sivakasi Mega Vedi** (giant cracker; renamed from "Atom Bomb" so Roblox moderation doesn't flag it) |
| Santa's sleigh escape | **Maattu Vandi** (decorated bullock cart) ride out of the village |
| "MERRY CHRISTMAS!" result | **"PONGALO PONGAL!"** with a boiling-over pot animation |

### Map: one run, four floors (one per Pongal day)
1. **Floor 1: Bhogi Courtyard.** Village house, kolam floor, bonfire, old things being burned. Tutorial floor.
2. **Floor 2: Thai Pongal Street.** Rows of paanai on stoves, sugarcane stacks, turmeric plants.
3. **Floor 3: Maattu Pongal Shed.** Decorated cattle with painted horns, bells, garlands.
4. **Vault: the Giant Brass Paanai.** "Hold to open." Overflows on completion (the "Pongalo Pongal!" moment, with a server-wide toast so everyone sees it), then the bullock cart escape to a **Kaanum Pongal riverside picnic** finish.

Floor extras:
- Cleared ground reveals a **glowing kolam** underneath.
- An optional **pulli kolam** challenge on each floor gives bonus Thanga Kaasu.
- **Kolam teleport pads** unlock as each floor clears, so the lift shafts don't slow you down.
- A **Jallikattu bull speed lane** on Floor 3.
- Hidden **Nei (ghee) Fever** pickups give 10 s of fast scooping. Cashew bursts in the pile give bonus pongal.

**Runs are solo, or private for a party of friends.** Everyone gets their own pile. In a shared pile, late joiners only get leftovers and best times can't be compared fairly. *(Codex + agy both flagged this.)*

A lobby with **mode select** and a **best-time leaderboard**, **in the same place as the runs** for the MVP, so no teleporting yet (mobile teleport failures). Normal = 10 Lakh. Hard "1 Crore" comes after launch. Later maps reuse the same engine: **Idli Factory** (eat 1M idli), **Diwali Sweet Kadai**, **Biryani Mahal**.

### Tamil flavour (our differentiators)
- **Language toggle: English / தமிழ் / Tanglish.** All tutorial and popup text in all three.
- Tanglish popups: "Semma!", "Vera level!", "Mass!" on big combos; "Thattu full da! Sambar-la dip pannu!" when full.
- Sounds: nadaswaram/thavil stinger on level-ups, pot-boil bubbling, cracker bangs.
- Cosmetics paid in Thanga Kaasu: veshti/saree outfits, jasmine (malli poo), utensil skins (steel → brass → silver → gold), kolam trails.
- Avoid copyrighted film songs and dialogues. Use original music in a folk/kuthu style.

### Progression (first draft: same curve as the original, re-skinned)
| Upgrade | Levels | Cost range (₹) |
|---|---|---|
| Bigger Vayiru | 300 → 600 → 1.1k → 1.8k → 2.8k → 4.2k → 6k → 8.5k → 12k → 17k → 25k | 80 → ~50k |
| Kadai Bonus (cash mult) | x1 → 1.25 → 1.5 → 1.75 → 2 → 2.5 | 300 → 150k |
| Spoon | unlock ₹450 · Size / Scoop / Speed × 5 levels | 250 → ~1.5k |
| Kadai | unlock = max Spoon · Width / Power / Reach × 5 | 2.2k → 15k |
| Anda | unlock ₹40k · Power / Speed / Depth × 5 | 36k → 80k |
| Tiffin Drop | 2 purchases | 1.2k / 9.5k |

**Pacing target: a ~20 min Normal run** (the original's 37 min is too long for a first session on mobile):
- First deposit within **30 s**
- Spoon within **90 s**
- A floor reveal by **5 min**
- Kadai ~6 min · Anda ~10 min · vault ~18 min

**We'll tune these numbers in playtests.** Keep all of them in one config ModuleScript so we can tweak without touching code.

Controls:
- **Hold-to-scoop** on touch (no tapping 1,000 times on a phone)
- A free **Sprint** toggle
- A **Tiffin Drop** deposit point near each lower floor, to keep walking back short
- Later: let the player choose one upgrade path per tool tier instead of forcing a max on every stat

### Monetization plan
The original's set is proven, so we re-skin it, with two fixes from the reviews:
- **Fair leaderboards.** Codex warned that paid boosts make best times meaningless. So there are **two boards**: *Pure* (no paid boosts used this run) and *Open*. Buying is still fine, but fast Pure times stay meaningful.
- **Use Roblox price optimization / regional pricing.** Don't drop base prices for everyone. India gets affordable prices while other regions keep full revenue.

What we sell:
- Skip-ahead: **Spoon Now**, **Kadai Now** (cheap impulse buys)
- **Pressure Cooker** (per blast, short cooldown), **Sivakasi Mega Vedi** (big)
- **2x Rupees**, **2x Thanga Kaasu**, **Auto Sambar** (auto deposit), **VIP**, **Starter Pack**
- 30-min **Rush** potions: **Rasam Rush** (cash), **Thanga Rush** (gold)
- **Cosmetics** sold directly (never random): utensil skins, bullock cart decorations, outfits
- The Mann Paanai drops in the pile are **fixed rewards**, not paid random items (Roblox policy)

Free retention:
- **PB Ghost**: race a replay of your own best run
- Time badges (under 20 min, under 15 min)
- Weekly challenges with earnable cosmetics

After launch: server gifts ("one player buys a Mega Vedi for everyone"), the Pongal event pass / Karumbu track, and the post-deposit "With 2x Rupees: ₹X" preview (the reviewers disagreed on it, so we'll test it later).

---

## Part 3 — How we build it in Roblox

### The hard part: the pile
The original has what looks like **tens of thousands of cookies**. Real physics parts would lag badly, especially on low-end Android phones. Approach (Codex and agy agreed on this):
- **The server keeps no parts at all, only data.** The pile is a 3D grid stored in Luau `buffer` chunks (16×16×16), 1 byte per cell: empty / Ven Pongal / Sakkarai / Paanai / Nei. Each cell is worth N pongal, which is why one scoop gives +8.
- **The client draws only the surface.** It uses a pool of `MeshPart`s (Anchored; CanCollide, CanTouch, CanQuery and CastShadow all off), moved with `workspace:BulkMoveTo`. Buried cells are just data. Changed chunks are rebuilt within a per-frame time budget, with a cap on visible chunks.
- **Replication**: on join, the client gets a compressed snapshot of nearby chunks. After that, batched, versioned **deltas** go out through `RemoteEvent`. If a version is missed, the client asks for a fresh snapshot.
- **Aiming without physics**: we step through the grid in code (3D DDA) instead of using `workspace:Raycast` on thousands of parts. `Raycast` is only used against walls.
- **Walking**: no collider that follows the pile height (Codex: it snags once the Anda digs shafts). Instead there are **fixed walkways and ledges**, carving happens beside and below them, and invisible column parts cover the pile surface.
- **Anti-exploit**: the client only sends where it aimed. The server checks the run state, the equipped tool, cooldown (`os.clock`), range from the server's own character position, the tool's shape bounds, vayiru capacity, and a per-player rate limit (token bucket). Removal, belly and counters update together without yielding. Deposits and the vault check distance on the server.
- Tools are just different **shapes of cell removal**: sphere around the aim point (Spoon), cone in front (Kadai), vertical cylinder downward (Anda), big sphere (Cooker / Mega Vedi).
- **Tamil text**: Roblox fonts can draw Tamil letters wrongly on budget Android phones. Test in week 1, and turn key headings into images if needed.

### Physics and graphics that scale: PC players get the full show
The pile is data, so it never lags. **Everything players actually see and feel scales with the device.** PC players get real physics and better graphics, and phones get a lighter version of the same game.

**Physics: three layers**
1. **The pile settles like real sand.** When you eat under pongal, the pongal above falls. Steep slopes slide down into **avalanches**, and Anda shafts make the walls cave in. This runs as cheap "falling sand" rules on the grid data, and each client animates the falling pieces smoothly. It's identical on every device, because it's gameplay.
2. **Spill debris with real physics, local only.** Every scoop knocks loose real unanchored pongal blobs, cashews and pepper. They bounce, roll down the slope, then fly into your utensil or fade out after ~3 s. These exist only on your own device (no network cost), so the count scales: **Low 0–5 · Medium 15 · High 40 · Ultra 100+** per scoop.
3. **Big moments.** The Pressure Cooker and Mega Vedi blasts throw hundreds of physical pieces, shake the camera and collapse a crater. At the vault, the paanai boils over and pongal spills across the floor. Ultra settings get the full spill.

**Graphics tiers**
| | Low (budget phones) | Medium | High | Ultra (gaming PC) |
|---|---|---|---|---|
| Pongal look | simple mesh, flat colour | textured | PBR `SurfaceAppearance`: ghee shine, pepper and cashew detail | + higher-detail meshes up close |
| View distance (chunks) | short | medium | long | the whole floor |
| Pile shadows | off | off | nearby chunks | on |
| Effects | minimal | steam | steam, ghee sparkles, `Bloom`, `SunRays` | + `DepthOfField`, `Atmosphere`, heat shimmer near the stoves |
| Debris per scoop | 0–5 | 15 | 40 | 100+ |

- Lighting uses **Future** (realistic lights from stoves, lamps and the bonfire). Roblox automatically falls back to simpler lighting on weak devices.
- **Auto quality:** start from the player's Roblox graphics level (`UserGameSettings.SavedQualityLevel`), measure FPS for the first 10 s, and step the quality up or down. A **Graphics menu** (Low / Medium / High / Ultra) lets anyone override it.
- PC extras: mouse aim with **hold to scoop**, keyboard hotkeys 1–5 for tools, Shift to sprint, and a first-person option for the "drowning in pongal" camera.
- Showcase-quality art is also what makes a YouTube thumbnail pop, so it's worth the effort for marketing too.

### Systems
1. `PileService`: grid, surface meshing, removal by shape, floor-reveal triggers
2. `PlayerData`: belly, cash, upgrades (per run); Thanga Kaasu and cosmetics (DataStore, persistent)
3. `ToolService`: tool definitions and stats from config, server validation
4. `UpgradeService` + UI
5. `MatchService` (not "RunService", which would clash with Roblox's own `RunService`): timer, floor unlocks, vault, results screen, best-time leaderboards (OrderedDataStore, Pure + Open), PB ghost
6. `ShopService`: game passes, developer products
7. UI: top counter, timer, vayiru bar, cash/gold, hotbar, upgrade menu, shop stack, popups, language toggle, graphics menu
8. Lobby area (same place): mode select, starts a private solo/party pile
9. `SettleService`: falling-sand settling and avalanches (server data plus client animation)
10. `FxController` (client only): spill debris pool, blast physics, steam/ghee effects, auto-quality tiers

Decide in week 1 how deposits, progress and disconnects work, for example whether rejoining within 2 minutes resumes your run.

### MVP build order (aim: playable by early January)
| Week | Milestone |
|---|---|
| 1 | Pile data + surface rendering + **sand settling** + hand eating + thattu + sambar deposit + ₹. **Test on both a low-end Android phone and a PC** (frame time, memory, touch controls, Tamil text). |
| 2 | Spoon + Kadai + Anda, upgrades menu, config-driven numbers, **spill debris physics + quality tiers**. A **complete short run all the way through vault and results.** |
| 3 | Floors 1–3, teleport pads, timer, best time, PB ghost. Start **monetization wiring** (needs time for purchase testing). **External pacing playtests.** |
| 4 | Art pass (PBR pongal meshes with detail levels, floors, sambar vaali, Future lighting, High/Ultra effects), blast and boil-over physics, sounds, Tamil/Tanglish text, tutorial. Finish monetization and test purchases. |
| 5 | **Fixes and tuning only.** Lobby polish, **launch for Pongal.** |

Postponed until after launch (from the reviews): teleport lobbies, Hard "1 Crore", server gifts, event pass / Karumbu track, weekly challenges, more maps (Idli, Diwali sweets, Biryani).

### Marketing
- Pitch the game to **Tamil Roblox YouTubers** before Pongal. The run format (start to finish, "can I eat 10 lakh pongal?") is built for videos.
- Thumbnail: a character drowning in a mountain of pongal, with a giant boiling paanai.

---

## Reviews merged (Codex + agy, 2026-12-08)
Both reviewed v1 of this plan independently. Merged above:
- **Both:** solo/party piles; a server pile as `buffer` data with the client drawing the surface; server-side checks; test on a low-end phone in week 1; Tamil text check; postpone teleport lobbies and the event pass.
- **Codex:** fixed walkways instead of a collider that follows the pile height; a ~20 min run with a deposit in the first 30 s; hold-to-scoop; Pure/Open leaderboards; a complete short run by week 2; week 5 for fixes only; Kaanum Pongal picnic finish; pulli kolam challenge.
- **agy:** rename Atom Bomb → Sivakasi Mega Vedi; name the module `MatchService`; regional pricing; fixed drop rewards (policy); PB ghost + time badges; kolam teleport pads; Nei Fever; sprint; Jallikattu speed lane; server-wide "Pongalo Pongal!" toast.
- **Where they disagreed:** Codex wants to drop paid speed boosts and post-deposit upsells, while agy keeps 2x boosts. Our compromise: keep the boosts, but split the leaderboard into Pure and Open, and test the upsell after launch.

## Originality note
We copy the **genre and loop** (eat a pile, deposit, upgrade tools, reach the finish), not the original's art, UI layout, names or map. All assets, text, tools and the setting are our own Tamil design.
