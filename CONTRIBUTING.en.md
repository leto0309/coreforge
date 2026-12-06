# Contributing

**English** | [繁體中文](CONTRIBUTING.md)

This is a team final project and everyone works in the same repository: **create a branch for each change, open a Pull Request (PR) when you're done, and merge into `main` after another teammate has reviewed it.**
You don't need to fork.

## First-time setup

1. Accept the collaborator invitation from the repository owner (GitHub notification or email).
2. Install the tools:
   - [Git](https://git-scm.com/)
   - Godot 4.7 (`winget install GodotEngine.GodotEngine`, or download it from godotengine.org)
   - PowerShell 7.2 or later, to run the tests (`winget install Microsoft.PowerShell`)
3. Get the project:
   ```powershell
   git clone https://github.com/leto0309/coreforge.git
   cd coreforge
   ```
4. Open Godot, click **Import**, pick `project.godot`, then press F5 to check that it runs.
5. Run the tests once to check your setup:
   ```powershell
   pwsh scripts/test.ps1
   ```
   You should see `ALL TESTS PASSED` at the end.

## Workflow for every change

1. Create a branch from the latest `main`:
   ```powershell
   git switch main
   git pull
   git switch -c feature/flying-enemy
   ```
   Suggested branch names: `feature/…` for new features, `fix/…` for bugs, `balance/…` for tuning numbers, `docs/…` for documentation.
2. Make your change and play it in Godot.
3. Run the tests and continue only if they all pass:
   ```powershell
   pwsh scripts/test.ps1
   ```
4. Commit and push:
   ```powershell
   git add -A
   git commit -m "feat: add flying enemy"
   git push -u origin feature/flying-enemy
   ```
5. On the GitHub repository page, click **Compare & pull request**. In the description, say what you changed, how you tested it, and any known problems.
6. Merge after another teammate has reviewed it and clicked Approve. You can delete the branch after merging.

**Don't push directly to `main`.** Private repositories on the free plan usually can't enforce this rule, so it's up to all of us.

## Commit messages

Start with a type, then a short description of what changed (English or Chinese are both fine):

| Type | Use for | Example |
|---|---|---|
| `feat:` | New features | `feat: add flying enemy` |
| `fix:` | Bug fixes | `fix: router no longer sends items back to their source` |
| `balance:` | Tuning numbers | `balance: turret range 6 → 6.5` |
| `test:` | Adding or changing tests | `test: cover flying enemies ignoring walls` |
| `docs:` | Documentation | `docs: explain save files` |

## Splitting the work: avoid editing the same file

Conflicts happen most when two people edit the same file at the same time. When you split up tasks, try to give each person different files:

| File | What it covers |
|---|---|
| `data/defs.json` | Balance: costs, HP, range, waves |
| `scripts/world.gd` | Game rules: logistics, enemies, combat, waves |
| `scripts/game.gd` | Rendering and controls: drawing, camera, mouse and keyboard |
| `scripts/hud.gd` | UI: resource bar, toolbar, menus |
| `tests/` | Automated tests |

To compare a balance change with the v0.4.1 numbers, run the headless balance report (takes a few minutes):

```
godot --headless --path . -s tools/balance_sim.gd
godot --headless --path . -s tools/balance_sim.gd -- --only-current --set=enemies.brute.hp=200
```

With one fixed turret layout near the core and ammo refilled every step, it finds the fewest turrets that survive every wave on the real map, and estimates how many drills it takes to pay for them and keep them fed. The baseline is the saved v0.4.1 definitions (`tools/defs_v041.json`). It is a guide for tuning, not proof that a real game is winnable; that needs playtesting.

If you really need to edit the same file, tell the group first. Start your change after the other person has merged and you've run `git pull`.

## Godot-specific notes

- **Commit the `*.gd.uid` files.** Godot 4 creates one next to each script to identify it.
- **Ignore `.godot/`.** It's excluded by `.gitignore` and rebuilt automatically when you open the project.
- **A few comment lines added at the top of `project.godot` are normal.** That's a header Godot adds automatically; it's fine to commit it.
- **Scene files (`.tscn`) are hard to merge by hand.** Most of this project's UI is built in code; please keep it that way and don't have several people editing the same scene.
- **All player-facing text must be English** (course rule). This covers names and descriptions in `defs.json`, the HUD, menus, hover info and error messages. The smoke test fails if any on-screen text contains Chinese. Code comments may be in either language.
- **Game rules live in `world.gd`, rendering lives in `game.gd`.** Rules must not depend on rendering, which is what makes headless testing possible.

## Tests

- If you change game rules (`world.gd`), add a matching test in `tests/test_world.gd`.
- If you change input gestures (dragging and demolishing in `game.gd`), add a test in `tests/test_input.gd`.
- Use the existing `test_…` functions in those files as examples. After adding a function, add its name to the `tests` list (in `_initialize()` in `test_world.gd`, in `_run_all()` in `test_input.gd`).
- **Don't delete or loosen existing tests to make them pass.** A failing test means behavior changed; first check whether that change was intended.

## Resolving conflicts

If `git pull` or a merge reports a conflict:

1. Open each conflicted file, find the `<<<<<<<`, `=======` and `>>>>>>>` markers, keep the correct content and delete the markers.
2. Run `pwsh scripts/test.ps1`.
3. Run `git add <file>`, then `git commit`.

If you're not sure what to do, don't force-push (`git push --force`); ask in the group chat first.

## Releasing a new version

One person handles this, on `main`:

```powershell
pwsh scripts/package.ps1 -Version 0.2.0
```

The first time, install the export templates as described in the [README](README.en.md#export-a-windows-build). After packaging succeeds, upload `CoreForge-v<version>-windows-x64.zip` and `CoreForge-v<version>-SHA256SUMS.txt` from `dist/` to the repository's GitHub Releases page.
