# GALAXY EMPIRE — Master Game Design Document
> Version 0.9 | Status: Stage 4, Zones
> Last Updated: December 2026

---

## 🎯 Core Concept
A hybrid FPS/RTS open-world space sandbox combining:
- **Empyrion** — seamless planet-to-space travel, first-person gameplay, planetary exploration, ships built block by block
- **Avorion** — deep faction economies, procedural galaxy, sector-based space structure, blocks you can stretch
- **Bannerlord** — seamless FPS ↔ RTS camera switch during combat

**In one line:** fight for zones on foot, build them up from above, and hold them against factions doing the same thing.

**What sets it apart:** planets and ground battles tied to a living economy. You fight in the mud with a rifle, then lift the camera to build and give orders. (X4: Foundations already covers first person, flying every ship, map command and a simulated economy in space.)

Single player. "Galaxy Empire" is a working title, because other games already use that name or one close to it.

---

## 🔁 Core Gameplay Loops
> Build your empire. Explore POIs. Fight or trade. Expand.

- **Seconds:** mine, shoot, build, switch views.
- **Minutes:** feed the smelter, grow the base, hold off an attack.
- **Hours:** make goods, trade, take new zones, then planets and systems, deal with factions.

Each stage of development has to be fun at the shorter loops before the longer ones are added.

---

## 🌌 World Structure

### Galaxy Scale
- Procedurally generated galaxy of solar systems, with a set number of planets: about 8 to 12 (a first guess), shuffled for each new game, 2 or 3 of them within reach at the start
- It is limited on purpose. Factions need a limited amount of ground to fight over, and every planet should be worth visiting
- Travel between systems requires **hyperjump**
- Each system contains: planets, moons, asteroid fields, space stations, faction territory

### Space (Avorion Model)
- Space divided into **sectors** — each a self-contained zone
- Each sector has unique resources, factions, POIs, dangers
- Sectors stream in/out as the player travels
- You fly in first person, and the same key lifts the camera to a top-down view of the whole sector
- Ships fly freely in every direction. Top-down orders are given on one flat level, so they stay easy to read
- Mine asteroids, build stations and factories, and run them from either view

### Sector Map (Avorion Model)
- A square grid, one square per sector, showing what you have found: asteroid fields, stations, factions, your ships
- Pick a square to jump there, or to send a ship there with a job: move, mine, haul, guard
- A ship can only jump so far at once. Better drives reach farther
- Starts as a small grid around Verath in stage 7, and grows into the full galaxy in stage 8
- Sectors you are not in keep running as simple numbers

### Planets (Looping Ground)
- A planet is **flat ground that loops**: keep going in any direction and you come back to where you started. The map shows it as a globe
- A truly round planet is not planned. The building grid doesn't fit on a ball, and movement, aiming and enemy paths would all have to be redone
- The first looping map is about 1.2 km across with 9 zones (first guesses). Planets grow from there, up to about 8 km across, which Godot's guide gives as fine for a walking area
- Not known until tested: whether the seam shows, whether enemies and drones can chase across it, and how many zones can be busy at once
- Only the zones near you run in full. The rest run as simple numbers
- Flying in from space lands you in the zone you aim for
- A short entry or exit sequence (clouds, heat glow) hides the swap between planet and space
- This hidden swap is the plan. True seamless flight is only looked at again if the swap feels wrong
- Bases sit on the surface. There are no tunnels, underground mines or underground bases, because they fight with the overhead view
- No digging on planets. Ground can later be leveled or built up for a base, about 3 m up or down (a first guess)
- Ore sits in deposits on the surface. Drills go on deposits, and you can drill ore by hand. A scanner finds deposits and shows how rich they are

### Zones
- Every planet is split into zones, each with its own resources
- **You can only build and run drills in zones you own.** Anywhere else you can still sneak, fight, loot and mine a little by hand
- **To claim a zone,** clear out whoever holds it, plant a beacon, and hold it
- **Factions take zones too.** When one clears a zone, a premade outpost goes up, and it grows in steps you can see: camp, outpost, fort. Each step adds defenses and drills
- **Only zones that touch an enemy's zone can be attacked,** by you or by them. You guard a border, not every zone you own

How much danger a zone holds depends on where it is:
- **Home:** small, basic deposits. Trouble is rare and light. Deposits here are slow but never run dry, so the first base stays worth keeping
- **Contested:** bigger deposits that factions want too
- **Faction ground:** the richest and rarest ore
- A rare ore comes into the game together with the first thing that needs it

### Planet Types & Biomes
| Planet Type | Example Biomes | Key Resources |
|-------------|---------------|---------------|
| Temperate | Forest, Grassland, Swamp | Wood, Iron, Food crops |
| Arid | Desert, Badlands, Canyons | Silicon, Rare minerals |
| Lava | Volcanic, Ash fields | Rare metals, Thermal energy |
| Ocean | Open sea, Coastal, Deep | Hydrogen, Exotic compounds |
| Ice | Tundra, Glaciers, Ice cliffs | Crystals, Frozen gases |
| Barren | Rocky, Craters | Basic ore, Salvage |

- Flora and fauna match planet type and biome
- Resource deposits vary by biome within a planet
- NPC spawning tied to biome type

---

## ⚔️ FPS / RTS Hybrid System

### The Switch
- **FPS Mode** — First person, on foot or piloting a ship/vehicle
- **RTS Mode** — Camera pulls up to overhead view of the zones around you, or of the sector
- Switch is seamless, no menus, no load — like Bannerlord on a battlefield

### What Each Mode Does
| Mode | Controls | Best For |
|------|----------|----------|
| FPS | Direct player control | All your fighting, exploration, looting POIs |
| RTS | Build, and give units orders | Base building, directing drones and ships |

### Maps
- **Mini map:** always on screen, showing what is near you
- **Global map:** the whole planet as a globe, showing its zones and who owns them
- A basic version of both comes with the looping map (stage 4A), because it is easy to get lost on one
- Suggested, not agreed yet: the mini map sits in a corner and shows enemies only once you have seen or scanned them, so an outpost can still surprise you. The global map opens with a key and also shows attack warnings

### Rules
- **Overhead is only for building and giving orders. You can't shoot from up there.** All your own fighting is in first person
- Orders are few: go here, guard this, attack that, come back. Units, ships included, then fight by themselves in real time, and nothing pauses
- Your units help, but you are the best fighter on the field. If they could win without you, there would be no reason to come down
- RTS view is bounded by the zones around you or the space sector. The sector map covers everything beyond it
- Units follow orders while you're in FPS — AI executes your last command
- You can re-enter FPS as any unit you control (your character or a ship)
- Your body stays where you left it while you command, and it can be hurt
- If you die, you wake up at your base

### Attacks While You Are Away (from stage 4C)
It starts with the zones of one planet and reaches space and other planets as they arrive. Your bases can be attacked while you are somewhere else. Nothing happens to them while the game is closed.

1. **You get a warning** with time to react: which base, who is coming, why, and how your defenses compare
2. **You pick one**
   - **Go there** by ship, or later by jump gate. Your own guns make the biggest difference
   - **Command it from afar.** With a comms relay at that base, you open its overhead view from anywhere and give the orders
   - **Trust its defenses.** The fight is worked out in the background from what you built and what they sent. The report says what beat you, or what held
3. **A loss hurts but never wipes a base out.** Some buildings are wrecked and some stored goods are taken. The base stays yours to repair

- You are only called for fights you could lose. A well-defended base handles small trouble by itself and sends a short report
- One far-off attack at a time, with quiet time after it
- While you make your first flights, your base is left alone

### Jump Gates (stage 8)
- Build a gate at two of your bases and step from one to the other. The first trip is always by ship
- A gate takes you and your backpack. Bulk cargo goes by ship
- Gates are expensive and use power, and raiders can knock them out

### The First Enemy (stage 3)
A shooter first. You win mostly with your own guns, and the overhead view is for quick looks, placing defenses and covering the side you can't reach. Every number here is a first guess.

- The Remnant has one small outpost across the map from you, with rich deposits near it and guards that leave you alone until you come close or shoot
- It attacks because it decided to (see How a Faction Decides), never because a timer ran out. There are no waves or countdowns. They stay only as a way to test features
- An attack walks over from the outpost, using machines that are really there. What you destroy is gone until the outpost rebuilds, slowly and up to a limit
- You can destroy the outpost. The machines that are left are likely to come after you

**Raiders** are machines sent by The Remnant.
- **Scouts:** fast and weak. They strafe, circle behind you and go after you first
- **Breakers:** slow and armored. They go for walls and the smelter. Only the launcher or a hit to the weak spot on the back stops one

**What you fight with**
- **Rifle:** fast and accurate. Overheats instead of using ammo
- **Launcher:** slow, heavy shot that hits an area. You start with it
- **Turret:** 15 plates. Shoots the nearest raider by itself, but can't stop a Breaker
- **Fighting drones:** 20 plates each, 3 at most, from a drone bay you build. They follow you unless sent to guard a spot
- **Walls:** cover for you, and they slow raiders down

**When you lose**
- If you die, you wake up at your base five seconds later and the attack keeps going
- If your last smelter falls, the attack ends. The Remnant takes your stored plates and leaves, and everything still standing stays yours
- A smelter costs only ore you can drill by hand, so you can never get stuck
- The game saves just before an attack. Quitting in the middle puts you back there

---

## 🏭 Economy System (Avorion Model)

### Tiers
1. **Raw Extraction** — Mining rigs, drills, harvesters
2. **Processing** — Smelters, refineries, sawmills
3. **Manufacturing** — Component factories, weapons plants, ship parts
4. **End Products** — Ships, structures, weapons, trade goods

### Flow
- Factories consume inputs and produce outputs in real time
- Supply/demand shifts based on player AND NPC faction activity
- Players can fill supply gaps or crash markets by flooding them
- Automated trade fleets run supply lines between stations

### Player Economy Tools
- Found factories and mines, on planets and in space
- Mine asteroids with your own ship, or give another ship the job. They come apart in rough, natural bites. Harder rock takes longer, better drills cut faster, and no health bar shows
- Build a mine on a large asteroid you have claimed
- Set up automated trade routes
- Use spies/scouts to read faction economy status
- Blockade faction trade lanes to weaken their military

---

## 🤝 Faction System

### Behavior
- Factions are **actively expansionist** — they build new bases, factories, and ships
- Expansion is funded by their own economy (hurt economy = weaker military)
- They patrol and defend high-value worlds (life-bearing, resource-rich)
- They fight each other, not just the player
- They send scouts before claiming new territory
- Factions choose which of your bases to go after, and borders move as factions take zones (stage 4C)
- Factions far from the player run as simple numbers, and turn into real units and bases when the player is near

### How a Faction Decides
Every so often a faction weighs three things: what it wants, the machines it really has, and its mood toward you, from calm to angry.

- **Its mood gets worse** when you come close to its ground, build or mine near it, work loudly near it, or shoot at it. It slowly gets better when you leave it alone
- **Building on your own side never makes it angry,** however big you get. A bigger base should feel safer, not more hunted
- **It picks one:** leave you alone, watch you, warn you, attack, or try to clear you out with nearly everything it has
- **It weighs the fight.** If you look too strong, it may wait and build up
- **There is some chance in it,** so you can't predict when it will act
- **It warns you before its first attack,** unless you shot first
- **The screen always says why** it did something

This arrives in stage 4C with The Remnant. From stage 4D the same rules run every faction.

### Faction Types (Examples)
- Military/Aggressive — large fleet, less economy (**The Remnant**)
- Economic/Trade — large economy, small military, buys defense (**The Free Colonies**)
- Balanced — moderate both
- Pirate — raids everyone, no territory building (added later)

### Diplomacy
- Trade agreements, alliances, tributes, wars
- Reputation built through combat support, commerce, or missions
- High reputation = discounts, intel sharing, allied defense

---

## 🏗️ Building System

### Two Modes
1. **Premade Buildings** — Ready-made structures you place whole, for fast empire expansion. Used for bases, factories and space stations.
2. **Block Building** — Design your own ships block by block. Arrives in stage 6. Block-built bases, factories and stations are decided after stage 7.

Ground under a building can't be leveled until the building is taken down.

### Making, Carrying and Placing
- What you mine goes into your backpack. Stone comes from drilling loose rocks and boulders. A workshop turns plates and stone into building pieces, which you carry
- The smelter and the workshop can be made by hand, so you can never get stuck
- A build menu shows every piece, what it costs and how many you have. You drag pieces from it to a bar with nine slots. A slot holds a type, such as stone wall, and shows how many are left
- The mouse wheel picks the shape while a piece is selected: straight, corner, T, cross or gate. You carry walls, never separate shapes. When a piece has too many shapes for the wheel, as ships will, a page of pictures opens
- Storage boxes hold what you don't want to carry. The workshop uses your backpack and the boxes near it. Taking a piece down puts it back in your backpack
- On foot you build from your backpack. From overhead you mark the spot, and your helper drone brings a piece from storage and builds it
- The backpack has a limited number of slots, and like things stack. Weight waits until there is a ship or vehicle to haul with. You keep the backpack when you die
- Each wall type does a different job: stone is cheap and weak, metal is the standard, armored comes later. Placing a better wall on an old one upgrades it

### Structure Types
| Category | Examples |
|----------|----------|
| Bases | Starter Base, Command Center, Defense Outpost |
| Factories | Smelter, Component Factory, Shipyard, Food Plant |
| Extraction | Planet Mine, Space Mining Rig, Gas Harvester |
| Military | Turret Tower, Barracks, Launch Pad |
| Logistics | Trade Depot, Storage Hub, Fuel Station |

---

## 🚀 Ships & Vehicles

### Building Your Own
- You build ships from blocks at a shipyard, in first person or from overhead
- Blocks snap to one grid, as in Empyrion. Drag a block to stretch it, as in Avorion, and it still counts as one block
- Working parts are blocks too: cockpit, power, thrusters, cargo, and weapon mounts
- The ship flies the way it is built. More mass needs more thrust, and more parts need more power
- The shipyard says in plain words what is missing before a ship can fly
- Mirror building, copy and undo are included from the start

### Blueprints
- Save any ship you build as a blueprint, then build it again for the materials it costs
- The game comes with premade blueprints, made from the same blocks, so nobody has to design a ship to fly one
- Any premade blueprint can be opened, changed and saved as your own
- Blueprints are kept separately from saved games, so a design carries over to a new game
- Factions build their ships from blueprints too (after stage 6)

### Flying and Crew
- Classes: Fighter, Freighter, Capital Ship, Mining Vessel
- Can be crewed by NPCs and automated
- Piloted in FPS or commanded in RTS
- Seamless transition: land ship on planet, exit on foot, re-enter ship

---

## 🗺️ POIs (Points of Interest)

- Scattered across every zone and space sector
- Types: Abandoned bases, enemy outposts, derelict ships, resource caches
- Loot tiers: Common, Rare, Very Rare, Ultra Rare
- Some POIs are faction-owned and guarded
- Neutral POIs are open to anyone — race factions to them

---

## 🏆 Victory Conditions

### Sandbox (Default)
- No win condition — play indefinitely
- Build the biggest empire possible

### Optional Victory Settings
- **Domination** — Control X% of the galaxy
- **Economic** — Reach a credit/production threshold
- **Elimination** — Destroy all rival factions
- **Exploration** — Discover and chart the full galaxy

---

## 🔧 Tech Stack
- **Engine:** Godot 4.8
- **Why:** free, no royalties, and its scenes and scripts are plain text that Claude can write and check
- **Asteroids you can mine apart (stage 5):** Voxel Tools add-on, MIT license, tried out in the dig test
- **Known limit:** Godot recommends staying within about 2 to 4 km of the world center in first person. A looping planet up to about 8 km across stays inside that
- Details: `context/TOOLS.md`

---

## 📋 Development Stages
Each stage ends in something playable and answers one question. A "no" means fix it or cut it before moving on.

| Stage | What you get | Question it answers |
|-------|--------------|---------------------|
| 1. Camera switch | Walk around, lift to overhead, order one drone | Does the switch feel good? |
| 2. Outpost | Mining, smelter, building, saving | Is growing a base fun? |
| 3. Raid | Rifle, launcher, turret, and a Remnant outpost to destroy | Are the guns fun? (Yes: "the fight was actually fun") |
| 4A. The loop | A map about 1.2 km across that loops, split into 9 zones, with a mini map, a global map, and the guns and building so far | Does walking around the planet feel seamless? |
| 4B. Taking zones | Remnant outposts in some zones. Clear one, plant a beacon, hold it, then build and mine there | Is taking a zone fun enough to do again? |
| 4C. They push back | The Remnant decides by its mood, grows its outposts, takes empty zones and comes for yours. You send a few drones from above and fight beside them | Does the world feel alive, and do you know why each attack came? |
| 4D. A rival | The Free Colonies take zones too, and fight both you and The Remnant | Do three sides make better stories than two? |
| Before 5. Moving-world test | A small test that shifts the world around you as you travel | Can we go far without the picture shaking? |
| 5A. One ship, one asteroid field | Fly a premade ship to space, chew asteroids apart, and land again | Is space worth leaving the planet for? |
| 5B. Ship orders | A second ship that mines, guards or attacks on your orders from above | Is running ships fun in both views? |
| 6. Shipyard | Build your own ship from blocks, then save it as a blueprint | Is building your own ship fun? |
| 7. Space outpost and trade | A station, a factory, a mine on a claimed asteroid, a small sector map, and one automatic supply route | Does the economy give you decisions to make? |
| 8. Galaxy | The second and third planets, jump gates, then the rest of the 8 to 12, hyperjump, the full sector map | Does more space mean more fun? |
| 9. Finish | Art, sound, menus, tuning | Is it worth releasing? |

**Waiting for a good spot,** any time after 4B: the backpack, workshop and build menu, and leveling ground. Playing with friends is undecided.

Stages 1 to 3 make up the first playable piece, **Verath Outpost**.

---

## 🌿 World Details

**Starting Planet:** Verath
- Alien jungle biome
- Green and purple colour palette
- Ancient, overgrown feel
- Dense flora, high humidity atmosphere

**Faction 1 — The Remnant** (Military)
- Military survivors of a collapsed galactic government
- Disciplined, heavily armed
- Goal: restore order through force
- The first enemy the player faces

**Faction 2 — The Free Colonies** (Economic)
- Rebel colonists who broke from the government
- Scrappy, resourceful
- Goal: full independence from any central power

**Player**
- Arrives on Verath as an outsider
- Neither faction trusts you at the start
- Can ally, betray, or oppose either faction

---

## 🧩 To Be Designed
Filled in when each one's stage comes up.

- **Look:** like Empyrion, but more polished. Worn painted metal, rust soil, green and purple plants. See the [style guide](context/STYLE_GUIDE.md)
- **Saving:** stage 2. Game state is kept as plain data from the start so it can be saved
- **Damage and health numbers:** stage 3
- **Decided after the stage 1 playtest:** how fast the camera lifts in a fight, and whether the fight slows down while you are overhead
- **Player upgrades:** stages 2 and 3
- **Block size, block list and ship size limit:** stage 6
- **Sector size:** set by the moving-world test before stage 5
- **Losing single blocks in a fight, and walking around inside a ship while it flies:** decided after stage 6
- **Sound:** basic effects as needed, full pass in stage 9

---

## 📝 Open Questions
- How many factions at launch?
- What does the start of the game teach, and how?
- What is the final name?
- For fun only, or to sell? Decide at stage 9

---

*This document is a living design reference. Update after every planning session.*
