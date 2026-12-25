# Style test

A small separate project that answers one question: is this the look we want? It shows one outpost on the game's own ground, with five pieces meant to set the style: a wall with its gate, a turret, a drill, a Remnant Scout, and ground with a rock and plants. It is not part of the game, and the game skips this folder because of `experiments/.gdignore`.

The direction came from Scott: like Empyrion, but more polished. Empyrion's official screenshots were only looked at. Nothing was copied from them.

- `style_pieces.gd`: the models, all original, in the sizes the game already uses.
- `mesh_kit.gd`: stands in for the game's `MeshKit`, so anything the game builds gets beveled edges and the metal hull material.
- `real_patch.gd`: the game's own land with new ground, trees, plants, rocks, sky and light. Heights and tree positions are unchanged.

## Run
1. `python3 experiments/style_test/fetch_assets.py`, then `python3 experiments/style_test/make_textures.py`
2. `experiments/style_test/assemble.sh`, then `godot --headless --path build/style_test --import`
3. Play: `godot --path build/style_test`
4. Pictures: `godot --path build/style_test --script res://shots.gd -- FOLDER`
5. Windows: `godot --headless --path build/style_test --export-pack Windows StyleTest.pck`

R switches between afternoon and dusk. Every 10 seconds the log gets the frame rate, triangles and graphics memory.

Sources and licenses are in `context/ASSETS.md`.
