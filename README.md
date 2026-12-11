# CoreForge 核心熔爐

[English](README.en.md) | **繁體中文**

2D 自動化工廠 + 塔防遊戲，用 Godot 4.7（GDScript）製作的期末專題。
挖礦、鋪輸送帶、加工合金、建造砲塔，守住核心撐過蟲群。標題畫面可選三個關卡：第 1 關 10 波；第 2 關有水和電力、15 波更強的蟲群；第 3 關（突擊）要打爆敵方基地。

![遊戲畫面](docs/screenshot.png)

驗收條件見 [docs/acceptance.md](docs/acceptance.md)。
想參與開發，請先看[協作指南](CONTRIBUTING.md)。

遊戲介面是英文：課程規定期末專案的簡報、影片和 Demo 都要用英文呈現。

## 下載

Windows 版在 [Releases](https://github.com/leto0309/coreforge/releases) 頁面。
把 `CoreForge-v<版本>-windows-x64.zip` 解壓，雙擊 `CoreForge.exe` 就能玩，不需要安裝 Godot。
執行檔沒有程式碼簽章，第一次執行時 Windows SmartScreen 可能會跳出警告，請按「其他資訊」→「仍要執行」。

## 從原始碼執行

1. 安裝 Godot 4.7（`winget install GodotEngine.GodotEngine` 或從 godotengine.org 下載）。
2. 開啟 Godot → 匯入 → 選這個資料夾的 `project.godot` → 按 F5 執行。

自動測試（需要 PowerShell 7.2 以上）：

```powershell
pwsh scripts/test.ps1
```

測試會依序執行：匯入專案 → 模擬層規則測試（`tests/test_world.gd`）→ 水與第 2 關測試（`tests/test_water.gd`）→ 敵方基地測試（`tests/test_enemy_base.gd`）→ 兵工廠與兵種測試（`tests/test_units.gd`）→ 第 3 關地形測試（`tests/test_terrain.gd`）→ 第 3 關勝負與 HUD 文字測試（`tests/test_assault.gd`）→ 第 3 關畫面測試（`tests/test_assault_ui.gd`）→ 輸入與選關測試（`tests/test_input.gd`）→ 主場景煙霧測試（`tests/smoke.gd`，會驗證產線真的有進貨、開波真的有出怪）→ 發行版自檢模式。
任何腳本錯誤或逾時都會讓測試失敗。

## 匯出 Windows 執行檔

需要和編輯器同版本的匯出範本：在 Godot 編輯器選「編輯器 → 管理匯出範本 → 下載並安裝」，
或手動處理：官方 `Godot_v4.7.2-stable_export_templates.tpz` 是 zip 檔，裡面有一個 `templates` 資料夾，
要把**資料夾裡的檔案**（不是資料夾本身）解壓到 `%APPDATA%\Godot\export_templates\4.7.2.stable\`。
裝好後應該看得到 `%APPDATA%\Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe` 和 `version.txt`。

```powershell
pwsh scripts/package.ps1 -Version 0.1.0
```

這個腳本會依序執行：
1. 跑完全部測試，有任何失敗就停止。
2. 用 `export_presets.cfg` 把 `CoreForge.exe` 匯出到這次專用的暫存資料夾 `build/run-*`（結束時自動刪除）。資源嵌入在 exe 裡，所以只有一個檔案；`tests/` 不會打包進去。
3. 把匯出的所有檔案和 `README.txt`（英文遊玩說明）壓成 zip，再解壓到一個空資料夾，用 `--self-check` 啟動解壓出來的 exe。
   這會跑正式的流程：載入並驗證定義檔、建立地圖、跑 10 秒模擬，必須印出 `SELF-CHECK OK` 才算通過。
4. 全部通過後，才把 `CoreForge-v<版本>-windows-x64.zip` 和 `CoreForge-v<版本>-SHA256SUMS.txt` 放進 `dist/`。
   其他版本的檔案會保留；中途失敗只會刪除這次建立的暫存資料夾。

想手動檢查發行版：把 `dist/` 裡的 zip 解壓，在解壓出來的資料夾開 PowerShell，執行 `.\CoreForge.exe --headless -- --self-check`，應該會印出 `SELF-CHECK OK`。

執行檔沒有程式碼簽章，第一次執行時 Windows SmartScreen 可能會跳出警告。

## 操作

| 按鍵 | 功能 |
|---|---|
| WASD／方向鍵 | 移動建造無人機（鏡頭跟著它） |
| 中鍵拖曳 | 自由移動鏡頭（再移動無人機時鏡頭會跟回去） |
| 滾輪 | 縮放（鏡頭不會拉到能看到整張地圖；畫面外的敵人和出生點在邊緣用紅色箭頭標出）。選擇輸送帶或水管時改成旋轉方向（往下＝順時針，同 R；往上＝逆時針，同 Shift+R） |
| Ctrl + 滾輪 | 一律縮放，鋪輸送帶時也能調整鏡頭 |
| 右下角建造選單 | 按分類（Transport、Mining、Liquid、Power、Crafting、Turrets、Defense）切換頁面，再點建築 |
| Tab / Shift+Tab | 切換到下一個／上一個分類 |
| 1–9 | 選擇目前分類頁的第 N 個建築（每一頁都從 1 開始） |
| R（Shift+R） | 旋轉 |
| 左鍵 | 放置；輸送帶、水管與牆可按住拖曳連續放置（輸送帶會自動轉向，拖進核心等建築會自動接上；碰到岩石或資源不足就停止；有敵人的格子不能蓋，拖曳時會跳過）。敵人出生點周圍 7 格（淡紅色的圓）是出生區：不能建造，無人機也飛不進去 |
| 右鍵 | 有選擇時取消；沒選擇時拆除（可拖曳） |
| X | 拆除工具（退回一半成本，`rules.refund_ratio`） |
| Space／P | 暫停 |
| F | 1x／2x 速度 |
| N | 提前開始下一波 |
| G | 顯示敵人的路徑場（Flow Field） |
| H／F1 | 顯示或隱藏說明 |
| I | 顯示或隱藏右下角的建造選單（隱藏時數字鍵、Tab 照樣能選建築） |

## 遊戲機制

- **資源**：鑽頭放在銅礦、煤礦上會產出礦物，推給相鄰的建築。物品進入核心就成為可用資源。
- **輸送帶**：依箭頭方向搬運，每格最多 3 個物品，不會從前方倒灌。
- **分流器**：把物品輪流送往其他三個方向。
- **建造無人機**：從核心出發，只能在它周圍 10 格內建造、拆除或互換建築（選了建築或拆除工具時會畫出範圍圈），範圍外會顯示「Out of build range」；拖曳時跳過範圍外的格子。暫停時也能飛。速度和範圍在 `rules.drone`。
- **建造時間**：放下建築時先扣錢、變成工地（虛線框加進度條），無人機照放下的順序一次蓋一個、只蓋範圍內的（範圍外的先等），有一道光束連到正在蓋的工地。工地會佔住格子、會被敵人打，但完工前完全不運作；耐久從 10% 長到 100%。取消還沒蓋好的工地全額退費。每種建築的秒數在 `buildings.*.build_time`（例如輸送帶 0.2、牆 1、加農砲 3）；沒寫就是秒蓋。
- **交叉器**：讓兩條輸送帶十字交叉。物品從哪邊進來就直直從對面出去（0.2 秒），不轉彎、不混線；四個方向各有 3 格緩衝，一邊堵住只擋那一邊。
- **熔爐**：1 銅 + 1 煤 → 1 合金。加農砲需要合金建造。
- **砲塔**：機槍塔吃銅（1 銅 = 3 發），加農砲吃合金（1 合金 = 4 發，範圍傷害）。沒有彈藥的砲塔會閃紅框。
- **敵人**：從紅圈出生（第 1 關是地圖左側三個，其他關卡由關卡資料決定），沿 Flow Field 走向核心。敵人依「總路徑成本」選路（像 Mindustry）：空地每格成本 1，緊貼岩石或水的格子多 1；建築不是牆壁，而是「可以打穿、但很貴」的格子，多出的成本 = 5 + 最大耐久 × 0.05（輸送帶約 6.5、砲塔 12.5、牆 17.5）。所以缺口夠近就繞過去，牆越硬、越厚，敵人願意繞的路越遠；薄的輸送帶會直接咬穿。擋路的建築會被停下來打掉，走路時射程內的建築也會順手開火。第 2 關沿路線走時也用同一套規則。
- **水（第 2 關起）**：水格只有**幫浦**能蓋；水管把水送到相鄰建築（一步一格，可旋轉、可拖曳放置、原地重新旋轉），**儲水槽**最多存 1000 單位。鑽頭用水產速 ×2，機槍塔與加農砲裝填時間 ×0.6；加速時水會被消耗，水不夠就恢復原速。敵人無法穿過水。
- **電力（第 2 關起）**：用輸送帶把煤送進**燃煤發電機**（每 2 秒燒 1 個煤，燒的時候每秒發 6 電）。**電力節點**放下時自動連到 6 格內還沒接電的電力建築和其他節點（最多 8 條線），之後蓋的電力建築也會自動連到最近的節點；連在一起的是一個電網。電網的滿足率 = 發電 ÷ 用電（最多 100%），網上的用電建築照這個比例運作：**電弧塔**（每秒用 3 電，不用彈藥，電弧會跳到附近 2 個敵人）、**修理信標**（每秒用 1 電，每 2 秒修復 4 格內的建築 12% 耐久）。電不夠的建築有黃色閃電標記，沒電是紅色；滑鼠移上去會顯示電網的發電和用電。
- **關卡**：每關有自己的名稱、說明、模式（防守／突擊）、可建造清單與波次；沒寫的規則沿用 `rules`。第 1 關和原本一樣；第 2 關地圖 48×48，有兩個出生點與預先畫好的牆。
- **勝負**：防守關撐過最後一波（第 1 關 10 波、第 2 關 15 波）並清空敵人即勝利；核心耐久歸零即失敗。突擊關（第 3 關）要打爆**所有敵方核心**才贏，撐過蟲群不算贏。結束畫面可 Restart（同一關重玩）或 Level select（回到選關）；第 3 關另外顯示用時、生產和陣亡的兵種數。
- **第 3 關的地圖**：像 Mindustry 第一星球，用雜訊產生：大片岩壁、湖、一簇一簇的礦、最外圈不規則的岩石邊界，還有彎彎曲曲的通道把我方核心、兩個蟲子出生點和敵方基地連起來（通道遇到水才涉水，非過不可才會）。沒有走不到的死角。由關卡的 `terrain` 設定控制，同一個地圖種子永遠是同一張圖。
- **第 3 關（突擊）**：地圖另一端有一座敵方基地：一個敵方核心，由牆、砲塔和加農砲守著。蟲子還是會一波一波攻擊你的基地（時間由關卡設定），但只是壓力。頂欄顯示敵方核心的耐久和我方兵種數，說明面板寫有目標。
- **敵方建築（第 3 關）**：屬於敵方陣營。不能蓋在上面、不能拆、不能取代、也不能餵料，輸送帶和鑽頭不會把貨送進去。蟲子把它們當障礙繞過去、不會攻擊它們；它們有耐久、可以被打爆；敵方砲塔的彈藥用不完，只打我方兵種（不打蟲子，也不打我方建築）。
- **兵工廠（第 3 關）**：輕型兵工廠（銅）和重型兵工廠（銅 + 合金）在 Crafting 分類。用輸送帶（或熔爐直接送）餵料，每種材料最多收 10 個。材料夠一個兵種時計時器開始走（輕型 5 秒、重型 10 秒），時間到就扣材料，兵種出現在兵工廠旁邊第一個空格。旁邊沒有空格，或兵種已到上限（`rules.unit_cap`，30）時兵工廠會等。兵種的數值和成本在 `defs.json` 的 `units`。
- **兵種（第 3 關）**：自己走向最近的敵方核心，邊走邊打射程內最近的敵方建築或蟲子。它們用另一張從敵方核心往外算的 Flow Field：我方建築不擋路，敵方建築是「可以打穿、但很貴」的格子（和蟲子相同的成本規則），所以敵方的牆有合理的缺口就繞過去，沒有就停下來打穿；被敵方建築擋住時先打那棟建築。蟲子不理兵種。兵種畫成朝移動方向的三角形，受傷時有 HP 條，滑鼠移上去看耐久。

所有數值都在 [data/defs.json](data/defs.json)，改這個檔案就能調整平衡，不用改程式：

- `buildings`：費用、耐久、射程、射速、傷害、彈藥、熔爐配方
- `enemies`：血量、速度、每秒傷害、擊殺獎勵
- `rules`：起始資源、首波倒數 `first_wave_delay`、波間隔、總波數 `max_wave`、出生間隔、每波血量成長 `hp_growth`（目前 0：波次靠數量變難）、拆除退費比例 `refund_ratio`（0.00 到 1.00、以 0.01 為單位的整數百分比，目前 0.5；每種資源退回的數量各自無條件捨去；沒寫是全額）
- `rules.waves`：每波數量。爬蟲 = `crawler_base + 波數 × crawler_per_wave`；
  甲蟲從第 `brute_start_wave` 波開始，每多一波多 `brute_per_wave` 隻，最終波再加 `final_bonus_brutes` 隻
- `levels`：每關的 `id`（不可重複）、`name`、`description`、`mode`（`defense`／`assault`）、`buildable`（建築清單）、`wave_list`（該關的每波敵人，不能和 `max_wave`、`waves` 同時寫），以及地圖欄位 `map_size`、`core_pos`、`rock_count`、`map_seed`、`ore_layout`、`water`、`walls`、`spawns`（含路線）。關卡可以用 `terrain` 取代 `rock_count` 和 `ore_layout`，用雜訊產生地圖：`scale`（地形特徵大小，4–64 格）、`rock`、`water`（岩石、水佔全圖的比例）、`copper`、`coal`（礦佔空地的比例），全部選填。突擊關一定要有 `enemy_base`：`core`（敵方核心的中心格）、`buildings`（`["wall" | "turret" | "cannon", x, y]` 的清單），以及選填的 `hp_scale`（敵方牆和砲塔的耐久倍率）和 `core_hp`（敵方核心的耐久，不寫就用 `buildings.core.hp`）。檔案錯誤時 `Defs.validate()` 會回報欄位路徑。
  關卡要改規則時，把 `rules` 裡的欄位直接寫在關卡上（`start_resources`、`first_wave_delay`、`wave_interval`、`max_wave`、`spawn_interval`、`hp_growth`、`waves`、`ore_layout`、`unit_cap`），沒寫的沿用 `rules`；`wave_list` 只能寫在關卡上。例如：`{"id": "level_2", "name": "Level 2", "description": "...", "mode": "defense", "wave_interval": 30, "start_resources": {"copper": 200}}`
- `units`：我方兵種。每種有 `name`、`hp`、`speed`、`radius`、`range`、`reload`、`damage`、`build_time`（秒）、`cost`（物品）和 `color`。建築寫了 `unit` 欄位（例如 `factory`）就是生產那種兵種的兵工廠；`rules.unit_cap` 是同時存活的兵種上限。
- `buildings.*.category`：建造選單的分類；`water_use`／`water_tank`／`water_boost` 設定耗水加速
- `rules.ore_layout`：銅礦 `copper` 和煤礦 `coal` 的礦區中心，每個是 `[x, y]`，數值是地圖寬、高的比例（0 到 1）。沒寫時沿用 v0.4.1 的位置

標題畫面與說明會讀取這些設定。定義檔遺失或缺欄位時，遊戲會顯示錯誤訊息而不是直接當掉。

## 程式架構（報告可用）

```
data/defs.json      建築、物品、敵人、規則的資料定義（資料驅動）
scripts/defs.gd     讀取定義、字型等工具函式
scripts/world.gd    純模擬層：格子地圖、物流、Flow Field、敵人、波次（不依賴畫面）
scripts/game.gd     畫面與輸入層：繪圖、鏡頭、把滑鼠鍵盤轉成建造指令
scripts/hud.gd      介面：資源列、工具列、說明、標題與結束畫面
tests/test_world.gd 模擬層自動測試（headless）
tests/test_water.gd 水、第 2 關地圖、路線與儲水槽測試
tests/test_enemy_base.gd 敵方基地、陣營與敵方建築規則測試
tests/test_units.gd 兵工廠、兵種移動與戰鬥測試
tests/test_terrain.gd 第 3 關雜訊地形測試（礦簇、連通、出生區）
tests/test_assault.gd 第 3 關勝負、HUD 文字與平衡數字測試
tests/test_assault_ui.gd 第 3 關頂欄、說明與結束畫面測試（真正的 Game 場景）
tests/test_input.gd 輸入手勢、選關、建造選單測試
tests/smoke.gd      主場景煙霧測試，也可輸出截圖
scripts/test.ps1    執行全部測試
scripts/package.ps1 打包發行版 zip（見「匯出 Windows 執行檔」）
tools/assault_sim.gd 第 3 關平衡機器人：headless 跑一場腳本化的遊戲並印出結果（見下方）
```

技術重點：

1. **模擬與畫面分離**：`world.gd` 只有資料和規則，可以在沒有視窗的情況下測試；`game.gd` 只讀取狀態來畫圖。
2. **固定步長模擬**：每秒 30 次 `world.step()`，和畫面幀率無關。2 倍速只是每幀多跑幾步，結果一致、可重現。每幀最多補 8 步，電腦太慢時遊戲會變慢，而不是卡死。
3. **輸送帶模型**：物品不是節點，只是 `{item, p, from}` 資料（p = 0～1 為在格內的進度；`from` 記錄物品從哪一邊進來，只給畫面決定走直線還是轉角弧線）。每個 tick 分兩階段：先在格內推進（保持最小間距），再跨格交貨，所以結果不受建造順序影響。一次繪製所有物品，數量多也不會卡。
4. **Flow Field 尋路**：用 Dijkstra（自寫二元堆積）從核心往外擴散，算出每格到核心的成本。所有敵人共用這張表（第 2 關每個路線點另有一張，成本規則相同），只在建築變動時重算。建築格的成本依最大耐久計算，所以敵人會比較繞路與打牆哪個比較划算（一張表就夠，不需要另外的「繞路門檻」）。我方兵種另用一張從敵方核心往外算的表，只在地形或敵方建築變動時重算。
5. **資料驅動**：既有建築、敵人與波次的數值只要改 JSON，啟動時會驗證欄位與型別。
   新增**全新類型**的建築仍需寫程式：`world.gd` 的 `offer()`（收什麼貨）、`step()`（每步做什麼）、`ACCEPTORS`（輸送帶能否接上），以及 `game.gd` 的 `_draw_building()`（外觀）。
6. **更新順序固定**：建築依位置（列、行）排序更新，先物流、後戰鬥。相同配置不論建造順序，結果都一樣；兩條輸送帶匯流時會輪流收貨。

## 美術

所有貼圖都是原創，由 [tools/art_gen.gd](tools/art_gen.gd) 用程式畫出來（風格參考團隊的素材方向：所有建築和建造無人機都是橄欖灰軍用金屬（輸送帶有動畫）、食人花甲蟲、橘色爬蟲、像素風礦物與地形：碎石地面、圓石岩塊、帶波光的水），沒有使用外部素材。

- 檢查（預設，不寫檔）：`godot --headless --path . -s tools/art_gen.gd`。`assets/` 下的 PNG 必須剛好是腳本畫的那些、逐像素相同；`scripts/test.ps1` 會跑
- 重新產生：`godot --headless --path . -s tools/art_gen.gd -- --write`（覆寫 `assets/` 下的 PNG）
- 要改圖就改腳本再重新產生；圖集排版（格數、朝向、砲管位置）寫在腳本開頭，必須和 `scripts/game.gd` 一致

第 3 關的平衡檢查：`tools/assault_sim.gd` 會 headless 跑一場腳本化的遊戲（機器人在核心旁蓋兵工廠和砲塔，用固定收入餵它們），印出結果、用時、波數、生產與陣亡的兵種數。
例如 `godot --headless --path . -s res://tools/assault_sim.gd -- --income=4 --alloy=0.4 --light=2 --heavy=1 --turrets=6`。
它不模擬挖礦和輸送帶，只能比較數值，不能取代真人試玩。

## 兩週時程建議

MVP 已經可以完整遊玩，剩下的時間可以這樣安排：

| 時間 | 工作 |
|---|---|
| 第 1–2 天 | 讀懂 `world.gd` 與 `game.gd`，實際玩幾場 |
| 第 3–5 天 | 調整 `defs.json` 平衡；加 1～2 個延伸功能（見下方） |
| 第 6–8 天 | 音效（Godot 的 `AudioStreamPlayer`）、畫面細節、新手提示 |
| 第 9–10 天 | 用 `scripts/package.ps1` 打包 Windows 發行版 |
| 第 11–14 天 | 錄 demo 影片、寫報告、準備簡報 |

延伸功能建議（由易到難）：

- 新敵人類型：在 `defs.json` 加一種敵人，再在 `world.gd` 的 `start_next_wave()` 加入出生規則。
- 存檔與讀檔：把 `terrain`、`buildings`、`resources` 轉成 Dictionary，再用 `JSON.stringify` 寫入檔案。
- 電力延伸（基本電力已在第 2 關完成）：電池存電、讓熔爐或鑽頭也用電加速。
- 科技樹：一開始只能蓋部分建築，用合金解鎖其他建築。
