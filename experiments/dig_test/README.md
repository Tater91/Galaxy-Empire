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
- Pictures of rooms: `godot --path experiments/dig_test --script res://rooms.gd -- FOLDER`
- Pictures of the digging tools: `godot --path experiments/dig_test --script res://feel.gd -- FOLDER`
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
7. The grain of the ground is always 1 unit. For finer ground, shrink the whole node evenly and enlarge everything handed to it. The add-on's own `raycast` then answers wrong; read the values downward instead.
8. Values are rounded to steps of about 0.015. Its 32-bit setting avoids that but makes the built-in "add" sphere produce broken shapes, so square cuts are stored at a larger scale instead (`FIRM`).
9. Smooth ground cuts outside corners off by almost one grain. `sharp_corners.gd` finds those grains beside square cuts and draws and collides the missing piece as a small box, which brings a doorway corner from 46 cm off to 2 cm. Inside corners stay sharp if the wall stops just past a sample point (`PAST`).
10. A floor is stored weaker than a wall so that ramps come out smooth. Where a flat floor ends at a drop, such as a niche in a wall, it has to be stored firm, or the wall below sags in.

## The tools
- Smooth: dig a ball, or level. Looking within about 17 degrees of level keeps the tunnel floor level. Lumps left hanging in the air are cleared.
- Grid: block (1, 2 or 4 m), room and hall, ramp. All line up with the 2 m building squares.
- Right-click builds up or fills, and uses rock that digging gave you.
- From above, drag out a room and it is dug square by square.
- Digging takes time by the cubic meter: 14, 32 or 75 a second with the three drills. These are guesses to be tuned by playing.
- All sounds are made by math in `dig_feel.gd`. No outside sound files.

## Grain size, measured without drawing
| Grain | 200 digs, slowest | An 8 x 2 x 4 m square cut | Doorway corner cut off by |
| --- | --- | --- | --- |
| 1 m | 1.5 ms | 1.5 ms | 98 cm |
| 0.5 m (used) | 2.2 ms | 7 ms | 46 cm, or 2 cm with the corner pieces |
| 0.25 m | 5.2 ms | 36 ms | 19 cm |

## Cost of one bite at 0.5 m, corner pieces included, measured without drawing
| Bite | Average | Slowest |
| --- | --- | --- |
| 2 m block | 1.8 ms | 2.7 ms |
| 4 x 2 x 3 m | 2.7 ms | 3.0 ms |
| 8 x 2 x 4 m | 6.6 ms | 7.2 ms (19.5 ms once, on a busy machine) |
| 10 x 2 x 6 m, the widest | 10.6 ms | 13.4 ms |
| Ball 3.2 m across | 2.1 ms | 2.9 ms |
| Ball 8 m across | 8.7 ms | 10.0 ms |

A frame at 60 a second is 16.7 ms.
