# Style guide

Scott approved this look on 2026-12-25 from the style test: like Empyrion, but more polished. Match every new piece to the five in `experiments/style_test`. Run that scene and put the new piece next to them before calling it a match.

The real game still has its simple look. Changing it over needs Scott's go.

**The five pieces:** wall and gate, turret, ore drill, Remnant Scout, and ground with a rock and plants. The models are in `style_pieces.gd`, the ground and light in `real_patch.gd`.

## Shapes
- Chunky, practical, built from blocks and slopes. Wider at the bottom than the top.
- Every edge is beveled: about 12% of the thinnest side, 5 cm at most. No razor edges.
- Round parts have 24 sides. Use 8 sides when it is meant to look machined.
- Three sizes of detail: one big shape, a few parts that explain what it does (barrels, pistons, vents), then small trim. Leave some plain surface.
- Things stand on something: a dark footing, a pad or feet.

## Colors
| Use | Color (red, green, blue, 0 to 1) |
| --- | --- |
| Our main hull | 0.60, 0.60, 0.64 |
| Our lighter panels and posts | 0.72, 0.71, 0.73 |
| Footings, frames, vents, gun barrels | 0.20, 0.20, 0.24 |
| Our orange trim: caps, bands, stripes | 0.85, 0.42, 0.14 |
| Our work lights, warm | 1.0, 0.78, 0.42 |
| Our powered parts: gates, screens, sights | 0.35, 0.95, 0.85 |
| Remnant hull | 0.17, 0.16, 0.19 |
| Remnant markings | 0.62, 0.07, 0.08 |
| Remnant eyes and lights | 1.0, 0.14, 0.08 |

- Ours is mostly pale hull, some dark, a little orange. The Remnant are nearly black with a little red.
- Red light always means Remnant. Teal and warm light always mean ours. A player should be able to tell them apart at a glance from overhead.
- Black and yellow stripes only go where something moves or can hurt you.
- A new faction gets its own hull color, marking color and light color, and none of them may be close to these.

## Materials
- Painted metal with panel lines that repeat every 2 m, the same as the build grid.
- Paint chips mostly on edges, down to bare gray metal. Flat faces stay nearly clean. The first try had chips everywhere and looked like camouflage.
- Rust-colored dust settles on tops.
- Windows are dark glass by day and warm at dusk.
- All of this comes from `hull.gdshader` and `mesh_kit.gd`. A new model should use them and not bring its own metal.

## Sizes
Use the game's sizes, never a new one for looks.
- Build grid 2 m. Wall 2 m long and 1.5 m high. Gate 2 m wide.
- Turret base 1.4 m square, gun at 2.05 m. Drill about 3 m across. Scout about 2.3 m across.

## Land
- Rust-red soil, moss-green grass with purple patches, brown rock on steep slopes. The ground uses photographed surfaces at about 4 m per repeat, mixed at two sizes so the repeat doesn't show.
- Trees are mostly green with some purple. Purple glowing mushrooms are Verath's signature.
- Tone photographed rocks down until they sit in the soil. Straight from the download they were too orange.
- Other planets change the soil, plant and sky colors. Buildings keep theirs.

## Light and sky
- One warm, low sun with long shadows. Violet sky, big clouds, a ringed planet, light haze far away.
- Small lights glow. Large surfaces never do.

## Speed
- On Scott's PC (RTX 4080) the scene held about 60 frames a second for two minutes, with rare dips to about 30. It looked capped at 60, so how much room is left is unknown.
- It draws about 7 million triangles and uses about 1 GB of graphics memory on a 240 m map. The bigger looping map needs simpler trees, rocks and grass far away before it gets this look.

## Outside models
Free or bought models are allowed if the license lets us sell the game. Record the source in `ASSETS.md`, then change the colors, material and size to fit this page. If it still stands out next to the five pieces, don't use it.
