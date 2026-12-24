# Galaxy Empire: project instructions

Galaxy Empire is Scott's own original PC game: a single-player space sandbox played in first person, with a key that lifts the camera overhead to command the same place like a strategy game. It is not a mod and is not connected to Dirt Town.

## Read first
1. `GAME_DESIGN_DOC.md`: what the game is.
2. `context/SCOPE.md`: the stage we are on and what is out of bounds.
3. `context/TOOLS.md`: engine, versions and Scott's PC.
4. `context/WORKFLOW.md`: how a change gets built, tested and handed over.

## Rules
1. Build only the current stage. Put new ideas under "Later" in `context/SCOPE.md`.
2. Claude writes everything. Scott is not technical: give him only the clicks he must do, one at a time, in plain words.
3. Make one small, playable change at a time, and say exactly what to try.
4. Keep "passes checks" separate from "tested in game". Only Scott playing it counts as tested in game. Never claim a check that was not run.
5. Do not guess how the engine works. Use the official Godot docs for the version in `context/TOOLS.md`, or say you don't know.
6. The design doc is Scott's. Show him a proposed change and the reason before editing it.
7. Use original names, art and sound, or assets whose license allows selling a game. Record every outside asset and its license in `context/ASSETS.md`. Never copy other games or real brands.
8. Nothing is published, released or paid for without Scott's go.
9. Say so plainly when an idea has a weak spot, then offer a fix. Lead with the answer and keep it short, because Scott reads on his phone.
