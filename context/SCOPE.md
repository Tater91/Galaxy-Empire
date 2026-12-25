# Current scope

**Stage 4 of 9: Zones.** Next is 4A, the loop. Scott plays each part before the next begins.

4A is done when Scott can walk or sprint all the way around a map about 1.2 km across, split into 9 zones, and come back to where he started without seeing or feeling the seam. It has a basic mini map and a global map that shows the planet as a globe with its zones. The guns and base building from stages 1 to 3 still work on it. Find out whether raiders and drones can chase across the seam, and how many zones can be busy at once.

**4A so far.** Scott played 0.6.0 on 2026-12-25: walking all the way around "went smooth" and he reached The Old Watch. He asked for two changes, built in 0.7.0. It passes its automatic checks and is **not tested in game yet**:
- **A true globe.** On 0.6.0's map his base could show up twice. Now the flat map wraps onto a globe with every place on it once: 1,600 m around and 800 m from pole to pole. It still loops east and west. Walk over a pole and you come down the other side of the globe, half a lap around. In the code that is a half turn of you and everything that moves within 200 m, on bare ice in a storm too thick to see out of. Pictures from just before and just after match but for a few pixels on the edges of the tool in your hand. Raiders and the drone cross too. The ground you walk on is still flat, and nothing can be built on the ice.
- **Uneven zones.** ("they should be randomized based on terrain and defendable points, along with random resource locations that need defending", which the coordinator read as being about zones.) Borders are crooked, ridges run along them with passes through, and each zone has a flat-topped rise with ore on it. Rich ore lies by the borders. Each new game lays out new land, and a saved game keeps its own. Home's ground and ore are the same in every game.

What the checks found earlier and still holds:
- The edge can be hidden: ground is laid in 80 m tiles, and every tile and machine is kept at the copy nearest to you.
- Scouts, guards and the Breaker cross it after you. In normal play the outpost guards give up after about 60 m.
- In 0.6.0, all 9 zones could be busy at once with 12 machines each: about 10 of the 16.7 milliseconds a step has, on the slow cloud computer, with some peaks over. The game now writes its frame rate to the log when it closes.
- Claude's choices, not Scott's: the zone names and what grows in each, the second Remnant outpost in The Old Watch, home shown as his until claiming comes in 4B, raiders on the maps only once seen or scanned, the storm at the poles, the planet's size, and the rises.
- Weak spot: ridges can be walked over, and Scouts fly. They give cover and high ground, but they don't yet force anyone through the passes.

**The shape of the game** (Scott, 2026-12-25): overhead is only for building and orders, all his fighting is in first person, no digging on planets, and a planet that loops, split into zones that you must own to build and mine in. The ground is flat and loops. It is not a real ball.

**Underground is out** (Scott, 2026-12-25). No tunnels, mines or bases below ground, so the outpost no longer waits on the ground. Drills go on surface deposits. The digging work moves to asteroids in stage 5.

Two rich ore rocks stand inside the guards' reach, because Scott wants the better deposits in the dangerous places. More kinds of ore and danger zones come later.

Stage 3, part 3, The neighbor, was played by Scott on 2026-12-25 ("the fight was actually fun", above all the guards coming for him when he got close). One Remnant outpost stands across the map, its guards leave him alone until he comes close or shoots, he can destroy it, and the machines that are left come after him. The turret trigger, countdown and waves are gone from normal play and stay only behind the G test key.

Stage 3, part 2, Defense, was played by Scott on 2026-12-24 ("things went smooth") and merged. He wants no waves: the world should feel alive, and factions should act for their own reasons.

Stage 3, part 1, Guns, was played by Scott on 2026-12-24 ("fighting was smooth") and merged. The rifle was hard to land on Scouts and the launcher too easy, so part 2 brings them closer together.

**Changes Scott asked for after playing stage 2** (2026-12-24), built on their own branch on top of part 1 and passing their automatic checks. Not tested in game yet:
- An ore scanner (C). Ore stays on the surface.
- Free placing (V) next to the build grid, so pieces can touch and turn any way.
- Wall pieces picked by hand (the mouse wheel, or 3 again): straight, corner, T, cross and gate. From above, Ctrl and the wheel zooms while a wall is in hand. On the grid, the last plain wall of a run turns the corner when you carry on beside it, and a wall inside a square stays plain. A gate, or a wall that carries on from another one, never leaves a gap: the piece it meets gets an arm there, so a corner becomes a T (Scott hit that gap on 2026-12-25). R overrides it. Placed freely, a piece joins only the end or side it is aimed at. Old saves turn into the matching pieces.
- Holding left-click and dragging lays a whole run of plain walls, with its count and price shown before letting go. R locks a corner while dragging. On the grid runs go square; with V on, each stretch goes at any angle, and its walls overlap a little so the ends meet. Right-click cancels.
- Repairs cost ore for a smelter and plates for everything else, up to half the price of a new one.
- E on a gate switches it between opening by itself and staying shut, on foot or from above. Red lights mean it stays shut.
- Moving the mouse up or down with the wheel held in swoops the overhead camera low or lifts it to look straight down.
- Holding the mouse wheel in turns the overhead camera. Q and E no longer do.

**Done and merged**, both played by Scott on 2026-12-24:
- Stage 1, Camera switch. Felt smooth. He will watch the switch more closely next time, so its timing stays easy to change.
- Stage 2, Outpost.

## First playable goal (stages 1 to 3): Verath Outpost
Mine ore, smelt plates, build a turret and drones, then deal with a Remnant outpost that has its own opinion of you, in either view. About 15 minutes of play.

## Stages
1. Camera switch
2. Outpost: mining, smelter, building, saving
3. Raid, a shooter first: guns, defense, and one Remnant outpost to destroy
4. Zones, in four playable parts:
   - 4A, the loop: a looping map with 9 zones, a mini map and a global map
   - 4B, taking zones: Remnant outposts in some of them, clear one, plant a beacon, hold it, then build and mine there
   - 4C, they push back: The Remnant's mood and choices with the reason on screen, outposts that grow from camp to outpost to fort, zones they take, warnings when yours is attacked, a few drones to send from above
   - 4D, a rival: The Free Colonies
5. Space. First, a small test that shifts the world around the player as they travel. Then:
   - 5A: one premade ship and one asteroid field to mine
   - 5B: a second ship that takes orders from above
6. Shipyard: build your own ship from blocks, then blueprints
7. Space outpost and trade: a station, a factory, an asteroid mine, a small sector map, one supply route
8. Galaxy: the second and third planets, jump gates, then the rest of about 8 to 12, hyperjump, the full sector map
9. Finish: art, sound, menus, tuning

Waiting for a good spot, any time after 4B: the backpack, workshop and build menu, and leveling ground.

## Out of bounds until their stage
Space, ships and asteroid mining (stage 5), block-built ships and blueprints (stage 6), space stations, the sector map and trading (stage 7), other planets (stage 8), diplomacy, block-built bases and stations (decided after stage 7), finished art (stage 9). Multiplayer is undecided.

## Later
- Sounds for mining, the smelter and building (only the fight has sound so far).
- Drones that carry ore from drills too far away to feed a smelter.
- Drones that go and dig ore themselves, can be attacked while doing it, and may need defenders. Scott is not sure he wants the drill to send ore by itself for good; it stays for now. Next step after part 2 is played: a small tryout where the helper drone digs and hauls and Scouts can wreck it. Scott decides from playing it whether it stays.
