# Workflow

1. Work on a branch and make one small playable change.
2. Run the project in Godot without a window and fix every error and warning. If Godot can't be run where you are working, say so.
   - Checks: `godot --headless --path . --import`, then `godot --headless --path . --script res://tests/stage1_check.gd`
   - Windows build: `godot --headless --path . --export-release Windows build/windows/GalaxyEmpire.exe`
3. Open a pull request that says what changed, what was checked and what was not.
4. Give Scott the exact clicks to play it, and one or two things to try.
5. Tune from what he says. Merge once he is happy.
6. Update `context/SCOPE.md` when a stage changes.

## Code layout
- `scenes/`, `scripts/`, `assets/`, and `data/` for balance numbers.
- Keep balance numbers (speeds, costs, damage) in `data/tuning.gd` and `data/tuning.tres`, not buried in scripts, so tuning is quick.
- Keep saving in mind from the first build: game state lives in plain data, apart from what draws it.
