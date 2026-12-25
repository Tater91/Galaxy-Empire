# Digging test

A small separate project that answers one question: can Verath's ground be dug anywhere, with tunnels, and still run well? It is not part of the game. The game skips this folder because of `experiments/.gdignore`.

## Set up
The voxel add-on is not stored here. Get Voxel Tools 1.7 (GDExtension build, MIT license) from
https://github.com/Zylann/godot_voxel/releases/tag/v1.7x, file `GodotVoxelExtension.zip`,
SHA-256 `600737572a5e25541ba6f503e842a3717ba19afafa5474510a6ceff995a1d2d8`, and unzip it in this folder.
It works with the standard Godot 4.8 download.

## Run
- Play: `godot --path experiments/dig_test`
- Checks: `experiments/dig_test/run_checks.sh`
- Pictures: `godot --path experiments/dig_test --script res://shots.gd -- FOLDER`
- Windows: `godot --headless --path experiments/dig_test --export-pack Windows build/DigTest.pck`, then put
  `libvoxel.windows.template_release.x86_64.dll` beside the game's `.exe`.

## Traps in the add-on, found here
1. The world's edges must line up with the largest pieces (128 m with 4 levels of detail), or it reports errors and never finishes loading.
2. In full load mode with a save file and the clipbox streaming system, a viewer added before the save has loaded never gets any ground. Add it afterward.
3. A hole dug while the ground is still loading is remembered but not shown until that spot is dug again. Hold off digging until loading settles.
4. Each piece of ground gets its own copy of the material, so a setting that changes while playing has to be a global shader value.
5. In a generator graph, turn off default input autoconnect, or a plain number on an `x` or `z` input is replaced by the position.
6. A ray can slip between two triangles when it lands exactly on their shared line. Bodies did not fall through in the test.
