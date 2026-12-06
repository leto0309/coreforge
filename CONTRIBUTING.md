# 協作指南

[English](CONTRIBUTING.en.md) | **繁體中文**

這是小組期末專題，大家都在同一個倉庫工作：**每個功能開一條分支，做完發 Pull Request（PR），經另一位組員看過再合併到 `main`。**
不需要 fork。

## 第一次設定

1. 接受倉庫擁有者寄給你的 Collaborator 邀請（GitHub 通知或 Email）。
2. 安裝工具：
   - [Git](https://git-scm.com/)
   - Godot 4.7（`winget install GodotEngine.GodotEngine`，或從 godotengine.org 下載）
   - PowerShell 7.2 以上（用來跑測試；`winget install Microsoft.PowerShell`）
3. 下載專案：
   ```powershell
   git clone https://github.com/leto0309/coreforge.git
   cd coreforge
   ```
4. 打開 Godot，按「匯入」，選 `project.godot`，再按 F5 確認可以執行。
5. 跑一次測試，確認環境正常：
   ```powershell
   pwsh scripts/test.ps1
   ```
   最後應該看到 `ALL TESTS PASSED`。

## 每次修改的流程

1. 從最新的 `main` 開一條分支：
   ```powershell
   git switch main
   git pull
   git switch -c feature/flying-enemy
   ```
   分支名稱建議：`feature/…` 新功能、`fix/…` 修 bug、`balance/…` 調數值、`docs/…` 改文件。
2. 修改、在 Godot 裡實際玩一下。
3. 跑測試，全部通過才繼續：
   ```powershell
   pwsh scripts/test.ps1
   ```
4. 提交並推送：
   ```powershell
   git add -A
   git commit -m "feat: 新增飛行敵人"
   git push -u origin feature/flying-enemy
   ```
5. 到 GitHub 倉庫頁面，按 **Compare & pull request**。在說明欄寫：改了什麼、怎麼測試的、有沒有已知問題。
6. 請另一位組員看過、按 Approve 後再合併。合併完可以刪除分支。

**不要直接推送到 `main`。** 免費方案的私人倉庫通常無法強制這條規則，所以要靠大家遵守。

## 提交訊息格式

開頭用一個類型，後面簡短說明做了什麼（中文或英文都可以）：

| 類型 | 用途 | 範例 |
|---|---|---|
| `feat:` | 新功能 | `feat: 新增飛行敵人` |
| `fix:` | 修 bug | `fix: 分流器不會把貨送回來源` |
| `balance:` | 調整數值 | `balance: 機槍塔射程 6 → 6.5` |
| `test:` | 新增或修改測試 | `test: 涵蓋飛行敵人無視牆壁` |
| `docs:` | 文件 | `docs: 補充存檔說明` |

## 分工建議：避免改到同一個檔案

同時修改同一個檔案最容易發生衝突。分工時盡量讓每個人負責不同的檔案：

| 檔案 | 負責內容 |
|---|---|
| `data/defs.json` | 數值平衡：費用、血量、射程、波次 |
| `scripts/world.gd` | 遊戲規則：物流、敵人、戰鬥、波次 |
| `scripts/game.gd` | 畫面與操作：繪圖、鏡頭、滑鼠鍵盤 |
| `scripts/hud.gd` | 介面：資源列、工具列、選單 |
| `tests/` | 自動測試 |

想比較平衡調整和 v0.4.1 的差別，可以跑無頭平衡報告（要跑幾分鐘）：

```
godot --headless --path . -s tools/balance_sim.gd
godot --headless --path . -s tools/balance_sim.gd -- --only-current --set=enemies.brute.hp=200
```

它在真實地圖上用一種固定的砲塔佈陣、每一步都補滿彈藥，找出撐過所有波次最少要幾座砲塔，並估算要幾台鑽頭才付得起、供得上彈藥。對照組是存起來的 v0.4.1 定義檔（`tools/defs_v041.json`）。它只是調數值的參考，不能證明實際遊戲一定贏得了，那要靠試玩。

真的需要改同一個檔案時，先在群組講一聲，一個人合併完、另一個人 `git pull` 之後再開始。

## Godot 專案要注意的

- **`*.gd.uid` 要一起提交。** Godot 4 會在每個腳本旁邊產生這個檔案，用來辨識腳本。
- **`.godot/` 不用管。** 已經被 `.gitignore` 排除，每個人開專案時會自動重建。
- **`project.godot` 開頭多了幾行註解是正常的。** 那是 Godot 自動加的標頭，可以一起提交。
- **場景檔（`.tscn`）很難手動解衝突。** 這個專案的介面大多用程式建立，盡量維持這個做法，不要多人同時改同一個場景。
- **玩家看得到的文字一律用英文**（課程規定）。包括 `defs.json` 的名稱和說明、HUD、選單、滑鼠提示和錯誤訊息。只要畫面上出現中文，煙霧測試就會失敗。程式註解用中文或英文都可以。
- **遊戲規則寫在 `world.gd`，畫面寫在 `game.gd`。** 規則不要依賴畫面，這樣才能用 headless 測試。

## 測試

- 改了遊戲規則（`world.gd`），就在 `tests/test_world.gd` 加對應的測試。
- 改了操作手勢（`game.gd` 的拖曳、拆除），就在 `tests/test_input.gd` 加測試。
- 測試的寫法可以參考檔案裡現有的 `test_…` 函式；新增函式後，記得把名字加進 `tests` 清單（`test_world.gd` 在 `_initialize()` 裡，`test_input.gd` 在 `_run_all()` 裡）。
- **不要為了讓測試通過而刪掉或放寬原有的測試。** 測試失敗代表行為改變了，先確認是不是預期的改變。

## 解決衝突

`git pull` 或合併時出現衝突：

1. 打開有衝突的檔案，找到 `<<<<<<<`、`=======`、`>>>>>>>` 標記，保留正確的內容，刪掉標記。
2. 跑一次 `pwsh scripts/test.ps1`。
3. `git add <檔案>`，再 `git commit`。

不確定怎麼處理時，先不要強制推送（`git push --force`），在群組問一下。

## 發佈新版本

由一個人負責，在 `main` 上執行：

```powershell
pwsh scripts/package.ps1 -Version 0.2.0
```

第一次需要先安裝匯出範本，步驟見 [README](README.md#匯出-windows-執行檔)。打包成功後，把 `dist/` 裡的 `CoreForge-v<版本>-windows-x64.zip` 和 `CoreForge-v<版本>-SHA256SUMS.txt` 上傳到 GitHub 的 Releases。
