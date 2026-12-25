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
- Pictures of a base being laid out and mined: `godot --path experiments/dig_test --script res://plan.gd -- FOLDER` (the folder has to exist)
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

## How digging works
- The drill takes rough bites of 2 to 3 m. There are no square cutters. Looking within about 17 degrees of level keeps the tunnel floor level. Lumps left hanging in the air are cleared.
- Ground has health by material: dirt, rock, ore, and hard rock below 20 m. The drill sets how fast it breaks. A weak drill is slow on hard rock, never stopped. Every number is in `dig_rules.gd`, and all of them are guesses to be tuned by playing.
- No health is shown on screen. Cracks spread as a bite weakens, and chips, sparks and the drill's sound change with how hard the ground is for that drill.
- Damage stays when you look away and heals after 2 minutes. It is kept by 1 m block and is not saved.
- Material goes by depth below the untouched ground, so rock you fill back in counts as whatever was there before.
- From above you lay out rooms, halls and ramps on the 2 m building squares (`dig_plan.gd`). Nothing digs itself. On foot, Z locks the drill to the plan so it can't cut outside it.
- Finished floors are flat. Walls and ceilings are rough, by up to 11 cm and only ever outward, so a full 2 m block still fits every square.
- Right-click builds up, or patches a wall you cut past when locked. It uses rock that digging gave you.
- All sounds are made by math in `dig_feel.gd`. No outside sound files.

## Grain size, measured without drawing
| Grain | 200 digs, slowest | An 8 x 2 x 4 m square cut | Doorway corner cut off by |
| --- | --- | --- | --- |
| 1 m | 1.5 ms | 1.5 ms | 98 cm |
| 0.5 m (used) | 2.2 ms | 7 ms | 46 cm, or 2 cm with the corner pieces |
| 0.25 m | 5.2 ms | 36 ms | 19 cm |

## Cost of one locked bite at 0.5 m, corner pieces included, measured without drawing
About 8 ms usual and 14 to 21 ms slowest over a whole base (138 to 165 bites, ramp, room and halls). It is only paid when a bite breaks loose, not while drilling.

A frame at 60 a second is 16.7 ms.
