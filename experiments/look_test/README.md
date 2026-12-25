# Look test

A small separate project that answers one question: how do free downloaded models look on Verath, next to what the game builds for itself? It is not part of the game, and the game skips this folder because of `experiments/.gdignore`. Finished art is still stage 8.

`assemble.sh` copies the game's own scripts and these files into `build/look_test`, so the ground, light and walking are the real ones.

## Run
1. `experiments/look_test/assemble.sh`, then `godot --headless --path build/look_test --import`
2. Play: `godot --path build/look_test`
3. Pictures: `godot --path build/look_test --script res://shots.gd -- FOLDER`
4. Windows: `godot --headless --path build/look_test --export-pack Windows LookTest.pck`

R puts the cartoon and blocky models in the game's own colors (`recolor.gdshader`).

Sources and licenses are in `context/ASSETS.md`.
