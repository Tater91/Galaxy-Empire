# Workflow

1. Work on a branch and make one small playable change.
2. Run the project in Godot without a window and fix every error and warning. If Godot can't be run where you are working, say so.
   - Checks: `godot --headless --path . --import`, then `godot --headless --path . --script res://tests/stage1_check.gd` and the same with `stage2_check.gd` and `stage3_check.gd`, `raid_check.gd`, `neighbor_check.gd`, `scan_place_check.gd`, `loop_check.gd`, `pole_check.gd` and `planet_check.gd`. Up to three can run side by side; `loop_check.gd` splits in two with `-- --part=laps` and `-- --part=chase`
   - Windows build: `godot --headless --path . --export-release Windows build/windows/GalaxyEmpire.exe`
3. Open a pull request that says what changed, what was checked and what was not.
4. Give Scott the exact clicks to play it. Put everything to try in `data/what_to_test.txt`: he opens that list in the game with T, so he never has to stop playing to look it up. Rewrite it for every build.
5. Tune from what he says. Merge once he is happy.
6. Update `context/SCOPE.md` when a stage changes.

## Putting a build on Scott's PC (every update)
Scott asked for this on 2026-12-24: the same desktop icon, updated and checked with each build.

1. Export. `GalaxyEmpire.exe` is only the Godot engine and changes only with the Godot version. The game itself is the small `GalaxyEmpire.pck`.
2. Copy the new `.pck` over the old one in the test build folder. The folder, the icon and notes about his PC are in project memory, not here, because this repository is public.
3. Open the game from the desktop icon and read `last-run.log` beside it. Only say the icon works after seeing the game start.

## Code layout
- `scenes/`, `scripts/`, `assets/`, and `data/` for balance numbers.
- Keep balance numbers (speeds, costs, damage) in `data/tuning.gd` and `data/tuning.tres`, not buried in scripts, so tuning is quick.
- Keep saving in mind from the first build: game state lives in plain data, apart from what draws it.
