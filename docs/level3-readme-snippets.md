# Level 3 text for the READMEs (paste-ready)

I did not have `README.md`, `README.en.md` or `scripts/package.ps1`, so these are snippets to paste in.
Delete this file once they are in.

## README.en.md

Replace the Level 3 part of the intro sentence with: `Level 3 (assault: destroy the enemy base)`.

Add under the game description / mechanics:

```markdown
### Level 3: assault

Level 3 has an enemy base on the far side of the map: an enemy core guarded by walls, turrets and a cannon.
You win by destroying **every enemy core**. You lose if your own core is destroyed.
Bugs still attack your base in waves, but surviving them does not win the level.

- **Unit factories** (Crafting menu, Level 3 only): feed a Light Factory copper, or a Heavy Factory copper and alloy, by conveyor.
  When it holds enough for one unit it builds it (5 s for a Light Unit, 10 s for a Heavy Unit) and the unit appears on a free tile next to the factory.
  If every neighbouring tile is blocked, or you already have the maximum number of units (30), the factory waits.
- **Units** walk to the enemy core by themselves and shoot the nearest enemy building or bug in range.
  They go around enemy walls when there is a reasonable gap and shoot through them when there is not. Your own buildings never block them.
  Light Units are fast and fragile; Heavy Units are slow, tough and shoot farther.
- **Enemy buildings** cannot be built on, demolished, replaced or fed. Their turrets never run out of ammo and shoot your units (not bugs, not your buildings).
- The top bar shows the enemy core's HP and your unit count. The end screen shows the time, units built and units lost.
```

Add to the test list sentence: `enemy base tests (tests/test_enemy_base.gd) → unit factory tests (tests/test_units.gd) → Level 3 win/loss and HUD text tests (tests/test_assault.gd, tests/test_assault_ui.gd)`.

Add under a "Tools" heading (or next to `tools/balance_sim.gd`):

```markdown
`tools/assault_sim.gd` runs a scripted Level 3 game headless (a bot that builds factories and turrets near the core and feeds them a fixed income) and prints how it ended: result, time, waves, units built and lost.
Use it to compare balance numbers: `godot --headless --path . -s res://tools/assault_sim.gd -- --income=4 --alloy=0.4 --light=2 --heavy=1 --turrets=6`.
It does not model mining or conveyors, so it does not replace a real playtest.
```

## README.md (繁體中文)

```markdown
### 第 3 關：突擊

第 3 關的地圖另一端有一座敵方基地：一個敵方核心，由牆、砲塔和加農砲守著。
打爆**所有敵方核心**就贏；自己的核心被打爆就輸。蟲子還是會一波一波攻擊你的基地，但撐過蟲子不算贏。

- **兵工廠**（建造選單的 Crafting 分類，只有第 3 關能蓋）：用輸送帶餵輕型兵工廠銅，或餵重型兵工廠銅和合金。
  材料夠一個兵種就開始生產（輕型 5 秒、重型 10 秒），兵種出現在兵工廠旁邊的空格。旁邊的格子都被擋住，或兵種已經到上限（30）時，兵工廠會等。
- **兵種**會自己走向敵方核心，打射程內最近的敵方建築或蟲子。敵方的牆有合理的缺口就繞過去，沒有就打穿；我方建築不會擋住它們。
  輕型兵種快但脆，重型兵種慢、耐打、射程更遠。
- **敵方建築**不能蓋在上面、不能拆、不能取代、也不能餵料。敵方砲塔的彈藥用不完，只打我方兵種（不打蟲子，也不打我方建築）。
- 頂欄會顯示敵方核心的耐久和我方兵種數量；結束畫面顯示用時、生產和陣亡的兵種數。
```

## Release README.txt (player notes, written by scripts/package.ps1)

```text
LEVEL 3: ASSAULT
Destroy every enemy core to win. If your own core is destroyed, you lose.
Bugs keep attacking your base in waves, but surviving them does not win this level.

Build a Light Factory (copper) or Heavy Factory (copper + alloy) and feed it with conveyors.
Its units walk to the enemy base on their own and attack it.
Enemy buildings cannot be built on, demolished or replaced. Press H for the in-game help.
```

## docs/acceptance.md (Chinese, optional)

Add a Level 3 item: 打爆所有敵方核心 -> 勝利畫面寫 "Enemy core destroyed!"；我方核心被打爆 -> 失敗；頂欄顯示敵方核心耐久與兵種數；兵工廠只能在第 3 關蓋。
