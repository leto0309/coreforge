# CoreForge

**English** | [繁體中文](README.md)

A 2D factory-automation + tower-defense game, built with Godot 4.7 (GDScript) as a final project.
Mine ore, lay conveyor belts, smelt alloy, build turrets, and protect your core from waves of bugs. The title screen offers three levels: Level 1 (10 waves), Level 2 (water, power and 15 stronger waves) and Level 3 (assault: destroy the enemy base).

![Gameplay](docs/screenshot.png)

The acceptance criteria are in [docs/acceptance.md](docs/acceptance.md) (Chinese).
Want to help? Read the [contributing guide](CONTRIBUTING.en.md).

The game's interface is in English: the course requires the final project's slides, video and demo to be presented in English.

## Download

The Windows build is on the [Releases](https://github.com/leto0309/coreforge/releases) page.
Unzip `CoreForge-v<version>-windows-x64.zip` and double-click `CoreForge.exe`; Godot does not need to be installed.
The exe is not code-signed, so Windows SmartScreen may warn you the first time: click **More info → Run anyway**.

## Run from source

1. Install Godot 4.7 (`winget install GodotEngine.GodotEngine`, or download it from godotengine.org).
2. Open Godot → **Import** → pick `project.godot` in this folder → press **F5**.

Automated tests (requires PowerShell 7.2 or later):

```powershell
pwsh scripts/test.ps1
```

The tests run in this order: import the project → simulation rule tests (`tests/test_world.gd`) → water and Level 2 tests (`tests/test_water.gd`) → enemy base tests (`tests/test_enemy_base.gd`) → unit factory tests (`tests/test_units.gd`) → storage tests (`tests/test_storage.gd`) → Level 3 terrain tests (`tests/test_terrain.gd`) → Level 3 win/loss and HUD text tests (`tests/test_assault.gd`) → Level 3 screen tests (`tests/test_assault_ui.gd`) → input and level-select tests (`tests/test_input.gd`) → main-scene smoke test (`tests/smoke.gd`, which checks that a production line really delivers ore and that a wave really spawns enemies) → release self-check mode.
Any script error or timeout fails the run.

## Export a Windows build

You need export templates that match the editor version. In the Godot editor, choose **Editor → Manage Export Templates → Download and Install**.
Or install them by hand: the official `Godot_v4.7.2-stable_export_templates.tpz` is a zip file that contains a `templates` folder.
Extract **the files inside that folder** (not the folder itself) into `%APPDATA%\Godot\export_templates\4.7.2.stable\`.
When you're done, `%APPDATA%\Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe` and `version.txt` should exist.

```powershell
pwsh scripts/package.ps1 -Version 0.1.0
```

The script does the following, in order:
1. Runs every test and stops if any of them fails.
2. Uses `export_presets.cfg` to export `CoreForge.exe` into a temporary per-run folder, `build/run-*` (deleted at the end). Resources are embedded in the exe, so it is a single file; `tests/` is not included.
3. Zips everything the export produced together with `README.txt` (player notes), unzips it into an empty folder, and starts the unzipped exe with `--self-check`.
   This runs the real startup path: it loads and validates the definitions file, builds the map, and simulates 10 seconds. It passes only if it prints `SELF-CHECK OK`.
4. Only after all of that passes, it places `CoreForge-v<version>-windows-x64.zip` and `CoreForge-v<version>-SHA256SUMS.txt` in `dist/`.
   Files for other versions are kept. If anything fails, only the temporary folder from this run is deleted.

To check a release by hand: unzip the zip from `dist/`, open PowerShell in the unzipped folder, and run `.\CoreForge.exe --headless -- --self-check`. It should print `SELF-CHECK OK`.

## Controls

| Key | Action |
|---|---|
| WASD / arrow keys | Move the builder drone (the camera follows it) |
| Middle-mouse drag | Pan the camera freely (it follows the drone again once the drone moves) |
| Mouse wheel | Zoom (you can never zoom out far enough to see the whole map; red arrows at the screen edge point to enemies and spawn points off screen). With a conveyor or pipe selected it rotates it instead (wheel down = clockwise, like R; wheel up = counter-clockwise, like Shift+R) |
| Ctrl + mouse wheel | Always zoom, even while placing conveyors |
| Build menu (bottom right) | Pick a category (Transport, Mining, Liquid, Power, Crafting, Turrets, Defense), then click a building |
| Tab / Shift+Tab | Open the next / previous category |
| 1–9 | Select the Nth building of the open category (every page starts at 1) |
| R (Shift+R) | Rotate |
| Left click | Place. Hold and drag to place conveyors, pipes and walls in a line (conveyors turn to follow the drag and connect automatically when dragged into the core or another building; the drag stops at rock or when you run out of resources). You cannot build on a tile an enemy is standing on; a drag skips those tiles. The 7 tiles around each enemy spawn (the faint red circle) are a spawn zone: nothing can be built there and the drone cannot fly in |
| Right click | Cancel the current selection; with nothing selected, demolish (drag to demolish several) |
| Left click on an unloader | With nothing selected: change the item it unloads (Copper → Coal → Alloy → Any) |
| X | Demolish tool (refunds half the cost, `rules.refund_ratio`) |
| Space / P | Pause |
| F | Toggle 1x / 2x speed |
| N | Start the next wave early |
| G | Show the enemy path field (flow field) |
| H / F1 | Show or hide the help panel |
| I | Show or hide the build menu (bottom right); number keys and Tab still pick buildings while it is hidden |

## Game mechanics

- **Resources**: a drill placed on copper or coal ore produces ore and pushes it into neighboring buildings. Items that reach the core become usable resources.
- **Conveyors**: move items in the direction of the arrow, hold at most 3 items per tile, and never accept items from the tile in front of them.
- **Router**: sends the items it receives to the other three directions in turn.
- **Builder drone**: starts at the core; you can only build, demolish or swap within 10 tiles of it (the range circle shows while a building or the demolish tool is selected), otherwise the message is "Out of build range", and a drag skips out-of-range tiles. It can fly while the game is paused. Speed and range are in `rules.drone`.
- **Build time**: placing a building pays the cost and puts down a construction site (dashed outline and progress bar). The drone builds sites one at a time in the order you placed them, only within its range (sites out of range wait), with a beam to the one it is building. A site takes up its tile and can be attacked, but does nothing until finished; its HP grows from 10 % to 100 %. Cancelling an unfinished site refunds the full cost. Seconds per building are in `buildings.*.build_time` (e.g. conveyor 0.2, wall 1, cannon 3); without it a building is instant.
- **Junction**: lets two belt lines cross. An item leaves from the side opposite the one it came in (after 0.2 s), never turning or mixing lines; each direction buffers 3 items, so a blocked exit only blocks that direction.
- **Smelter**: 1 copper + 1 coal → 1 alloy. Cannons need alloy to build.
- **Turrets**: the machine-gun turret uses copper as ammo (1 copper = 3 shots); the cannon uses alloy (1 alloy = 4 shots, splash damage). A turret with no ammo flashes a red outline.
- **Enemies**: spawn from the red circles (three on the left edge in Level 1; other levels set their own) and follow the flow field to the core. They choose the path with the lowest **total cost**, like Mindustry: an empty tile costs 1, plus 1 next to rock or water. Buildings are not walls but tiles that can be broken through at a price: 5 + max HP × 0.05 extra (about 6.5 for a conveyor, 12.5 for a turret, 17.5 for a wall). So enemies walk around through a nearby gap, the tougher and thicker the wall the further they are willing to detour, and thin conveyors get chewed through. They stop to destroy a building in their way and fire at buildings in range while walking. Level 2 routes use the same rule.
- **Water (Level 2 and 3)**: only a **pump** can be built on water tiles. Pipes carry water to neighboring buildings (one tile per step; rotatable, drag to place, re-rotate in place), and a **water tank** stores up to 1000 units. Drills run 2x faster and turrets and cannons reload in 0.6x the time while boosted; boosting uses up water, and without water they return to normal speed. Enemies cannot cross water.
- **Power (Level 2 and 3)**: feed coal by conveyor into a **coal generator** (it burns 1 coal every 2 s and makes 6 power/s while burning). A **power node** automatically links, when placed, to unlinked power buildings and other nodes within 6 tiles (up to 8 links), and power buildings placed later link to the nearest node; linked buildings form a grid. A grid's satisfaction is production ÷ use (at most 100%), and every consumer on it works at that rate: the **spark tower** (3 power/s, no ammo, its spark jumps to 2 more enemies) and the **repair beacon** (1 power/s, repairs buildings within 4 tiles by 12% every 2 s). Underpowered buildings show a yellow lightning mark, unpowered ones a red one; hovering shows the grid's production and use.
- **Storage (Level 2 and 3, like Mindustry's container and unloader)**: a **container** (Transport menu) takes any item from conveyors, routers, junctions, drills and smelters and stores up to 100 of each; when an item is full, the belt feeding it backs up. It never pushes items out by itself. An **unloader** next to a container takes the chosen item out (11 per second) and passes it to its other neighbours, which take it by their usual rules (conveyors not from their front, turrets only their ammo, and so on). Click an unloader with nothing selected to switch between Copper, Coal, Alloy and Any (Any takes each item in turn); its centre shows the colour of the chosen item. Unloaders don't move items into another container, and they don't take from the core: core copper would then feed turrets directly and skip the drill-and-conveyor ammo supply (team decision, to revisit after playtesting). Hovering a container lists what it holds; a destroyed or demolished container loses its contents.
- **Levels**: each level has its own name, description, mode (defense or assault), buildable list and waves; anything it does not set falls back to `rules`. Level 1 plays as before; Level 2 is a 48x48 map with two enemy spawns and hand-drawn walls.
- **Win/lose**: in a defense level, survive the last wave (10 in Level 1, 15 in Level 2) and clear every enemy to win; you lose if the core's HP reaches zero. In the assault level (Level 3) you win by destroying **every enemy core**; surviving the bug waves does not win it. The end screen offers Restart (same level) and Level select; in Level 3 it also shows the time, units built and units lost.
- **Level 3 map**: generated from noise, like Mindustry's first planet: big rock walls, lakes, ore in clusters, an irregular rock border, and winding corridors that join your core, both bug spawns and the enemy base (a corridor only wades through water when it has to). Nothing open is cut off from your core. The level's `terrain` setting controls it, and the same map seed always gives the same map.
- **Level 3 (assault)**: an enemy base stands on the far side of the map: an enemy core guarded by walls, turrets and a cannon. Bugs still attack your base in waves (the timing is in the level's settings), but they are only pressure. The top bar shows the enemy core's HP and your unit count, and the help panel lists the goal.
- **Enemy buildings (Level 3)**: they belong to the enemy team. You cannot build on, demolish, replace or feed them; conveyors and drills never deliver into them. They are obstacles for the bugs (which walk around them and never attack them), they have HP and can be destroyed, and their turrets never run out of ammo. Turrets shoot only your units, not bugs and not your buildings.
- **Unit factories (Level 3)**: the Light Factory (copper) and Heavy Factory (copper + alloy) are in the Crafting menu. Feed one by conveyor (or straight from a smelter); each takes up to 10 of each item it needs, or one unit's worth when that is more (a Heavy Factory takes 25 copper and 12 alloy). When it holds enough for one unit, a timer runs (5 s for a Light Unit, 14 s for a Heavy Unit); then the unit appears on the first free tile next to the factory and the cost is taken. With no free neighbouring tile, or at the unit cap (`rules.unit_cap`, 30), the factory waits. Unit stats and costs are in the `units` section of `defs.json`.
- **Units gather in groups (Level 3)**: like a Mindustry wave, a new unit waits next to its factory until `unit_group` units (6) are gathering, the oldest has waited `unit_group_wait` seconds (45), or the unit cap is reached; then the whole group sets off together. Gathering units still shoot targets in range. The top bar shows how many are gathering ("Units 4/30 (4 gathering)"). Units sent one at a time would only be picked off by the enemy turrets.
- **Units (Level 3)**: they walk to the nearest enemy core by themselves and shoot the nearest enemy building or bug in range, without stopping. They use their own flow field, seeded at the enemy cores: your buildings never block them, and enemy buildings are tiles that can be broken through at a price (the same cost rule as the bugs), so they go around enemy walls through a reasonable gap and stop to shoot through them when there is none. A unit blocked by an enemy building shoots that building first. Bugs ignore units. A Light Unit is a four-wheeled scout car and a Heavy Unit a tracked tank, drawn facing where they move, with an HP bar when hurt; hover over one for its HP. A factory shows the unit it is building as a hologram in its assembly bay, growing with the progress bar.

All numbers live in [data/defs.json](data/defs.json). Edit that file to rebalance the game; no code changes needed:

- `buildings`: cost, HP, range, fire rate, damage, ammo, smelter recipe
- `enemies`: HP, speed, damage per second, kill reward
- `rules`: starting resources, first-wave countdown `first_wave_delay`, time between waves, total waves `max_wave`, spawn interval, HP growth per wave `hp_growth` (now 0: waves get harder by count), demolish refund ratio `refund_ratio` (0.00 to 1.00 in whole percent steps of 0.01, now 0.5; each resource's refund is rounded down; full refund when missing)
- `rules.waves`: enemies per wave. Crawlers = `crawler_base + wave × crawler_per_wave`.
  Brutes start at wave `brute_start_wave`, with `brute_per_wave` more each wave after that, plus `final_bonus_brutes` extra in the final wave.
- `levels`: per level `id` (unique), `name`, `description`, `mode` (`defense` or `assault`), `buildable` (building list), `wave_list` (that level's waves; not together with `max_wave` or `waves`), and the map fields `map_size`, `core_pos`, `rock_count`, `map_seed`, `ore_layout`, `water`, `walls`, `spawns` (with routes). A level can use `terrain` instead of `rock_count` and `ore_layout` to generate the map from noise: `scale` (feature size in tiles, 4–64), `rock` and `water` (share of the map), `copper` and `coal` (share of the open ground), all optional. An assault level must have `enemy_base`: `core` (the centre tile of the enemy core), `buildings` (a list of `["wall" | "turret" | "cannon", x, y]`), and the optional `hp_scale` (HP multiplier for the enemy walls and turrets) and `core_hp` (HP of the enemy core, instead of `buildings.core.hp`). `Defs.validate()` reports bad data with the field path.
  To change rules for one level, put the `rules` fields directly on the level (`start_resources`, `first_wave_delay`, `wave_interval`, `max_wave`, `spawn_interval`, `hp_growth`, `waves`, `ore_layout`, `unit_cap`, `unit_group`, `unit_group_wait`); anything it leaves out comes from `rules`. `wave_list` is allowed only on a level. Example: `{"id": "level_2", "name": "Level 2", "description": "...", "mode": "defense", "wave_interval": 30, "start_resources": {"copper": 200}}`
- `units`: the player's units. Each has `name`, `hp`, `speed`, `radius`, `range`, `reload`, `damage`, `build_time` (seconds) and `cost` (items), plus a `color`. A building with a `unit` field (for example `factory`) is a unit factory that builds that unit; `rules.unit_cap` is the most units alive at once.
- `buildings.*.category`: the build-menu category; `water_use`, `water_tank` and `water_boost` configure the water boost
- `rules.ore_layout`: centres of the `copper` and `coal` ore patches. Each is `[x, y]` as a fraction (0 to 1) of the map width and height. Without it, the v0.4.1 positions are used.

The title screen and help panel read these settings. If the definitions file is missing or has bad fields, the game shows an error message instead of crashing.

## Code structure

```
data/defs.json      Data definitions for buildings, items, enemies and rules (data-driven)
scripts/defs.gd     Loading and validating definitions, font helper
scripts/world.gd    Pure simulation: grid map, logistics, flow field, enemies, waves (no rendering)
scripts/game.gd     Rendering and input: drawing, camera, turning mouse/keyboard into build commands
scripts/hud.gd      UI: resource bar, toolbar, help, title and end screens
tests/test_world.gd Simulation tests (headless)
tests/test_water.gd Water, Level 2 map, routes and tank tests
tests/test_enemy_base.gd Enemy base, teams and enemy building rules
tests/test_units.gd Unit factory, unit movement and combat tests
tests/test_storage.gd Container and unloader tests (Level 2 and 3 storage)
tests/test_terrain.gd Level 3 noise terrain tests (clusters, reachability, spawn zones)
tests/test_assault.gd Level 3 win/loss, HUD text and balance-number tests
tests/test_assault_ui.gd Level 3 top bar, help and end screen tests (real Game scene)
tests/test_input.gd Input gesture, level-select and build-menu tests
tests/smoke.gd      Main-scene smoke test; can also save a screenshot
scripts/test.ps1    Runs every test
scripts/package.ps1 Builds a release zip (see "Export a Windows build")
tools/assault_sim.gd Headless Level 3 balance bot: prints how a scripted game ends (see below)
```

Key techniques:

1. **Simulation separated from rendering**: `world.gd` holds only data and rules, so it can be tested without a window; `game.gd` only reads that state to draw it.
2. **Fixed-step simulation**: `world.step()` runs 30 times per second, independent of the frame rate. 2x speed just runs more steps per frame, so results are consistent and reproducible. At most 8 steps are caught up per frame, so a slow computer makes the game slower instead of freezing it.
3. **Conveyor model**: items are not nodes, just `{item, p, from}` data (`p` from 0 to 1 is the progress across the tile; `from` records which side the item came in from, used only to draw it on a straight or curved path). Each tick has two phases: items first move within their tile (keeping a minimum gap), then cross into the next tile, so the result does not depend on build order. All items are drawn in one pass, so large numbers of them stay fast.
4. **Flow-field pathfinding**: Dijkstra (with a hand-written binary heap) spreads out from the core and computes each tile's cost to reach it. All enemies share this one table (each Level 2 route waypoint has its own, with the same cost rules), and it is recomputed only when buildings change. Building tiles cost more the more max HP they have, so enemies weigh walking around against breaking through with one table and no separate detour threshold. Player units use a second table seeded at the enemy cores, recomputed only when the terrain or the enemy buildings change.
5. **Data-driven**: existing buildings, enemies and waves are tuned purely in JSON, and fields and types are validated at startup.
   A **brand-new kind** of building still needs code: `offer()` (what it accepts), `step()` (what it does each tick) and `ACCEPTORS` (whether conveyors connect to it) in `world.gd`, plus `_draw_building()` (how it looks) in `game.gd`.
6. **Fixed update order**: buildings update sorted by position (row, then column), logistics before combat. The same layout gives the same result no matter the build order, and two conveyors merging into one take turns.

## Art

All graphics are original. [tools/art_gen.gd](tools/art_gen.gd) draws them in code, following the team's art direction: olive military metal for every building (animated conveyors, pipes, pump, tank, smelter, coal generator, power node, spark tower, repair beacon, light and heavy unit factories), the builder drone and the Level 3 units (scout car and tank), a carnivorous-flower brute, an orange crawler, pixel-art ore and pixel-art terrain (gravel ground, boulder rock, rippled water). No third-party assets are used.

- Check (the default, writes nothing): `godot --headless --path . -s tools/art_gen.gd`. The PNGs under `assets/` must be exactly the ones the script draws, pixel for pixel; `scripts/test.ps1` runs it
- Regenerate: `godot --headless --path . -s tools/art_gen.gd -- --write` (overwrites the PNGs under `assets/`)
- To change a picture, edit the script and regenerate. The atlas layouts (frame counts, facing, barrel positions) are listed at the top of the script and must match `scripts/game.gd`

Balance check for Level 3: `tools/assault_sim.gd` runs a scripted game headless (a bot builds factories and turrets near the core and feeds them a fixed income) and prints how it ended: result, time, waves, units built and lost.
Example: `godot --headless --path . -s res://tools/assault_sim.gd -- --income=4 --alloy=0.4 --light=2 --heavy=1 --turrets=6`.
The bot feeds its turrets first and gives the rest to the factories. It does not model mining or conveyors, and everything is built at second 0, so real games take a few minutes longer; it compares numbers but does not replace a real playtest.
Current results (default map): income 4 copper/s + 0.4 alloy/s with 2 light + 1 heavy factories wins at about 10:10; light factories only win at 11:14 (income 4) or 8:23 (income 5); heavy factories only (4 + 0.8 alloy) win at 12:06; income 3 with light factories only loses to the bugs.

## Two-week plan

The MVP is fully playable. One way to use the remaining time:

| Days | Work |
|---|---|
| 1–2 | Read `world.gd` and `game.gd`, play a few rounds |
| 3–5 | Rebalance `defs.json`; add one or two extension features (see below) |
| 6–8 | Sound (Godot's `AudioStreamPlayer`), visual polish, tutorial hints |
| 9–10 | Build the Windows release with `scripts/package.ps1` |
| 11–14 | Record a demo video, write the report, prepare the presentation |

Extension ideas (easiest first):

- New enemy type: add an enemy to `defs.json`, then add its spawn rule to `start_next_wave()` in `world.gd`.
- Save/load: convert `terrain`, `buildings` and `resources` into a Dictionary and write it to a file with `JSON.stringify`.
- Power: add generators with a power radius; turrets and smelters stop working without power.
- Tech tree: start with only some buildings unlocked and spend alloy to unlock the rest.
