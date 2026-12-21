# Places on planets

A place is a spot fixed to a planet's surface, turning with it, with things
standing on it. The one so far is **Hamlet**, a town of about 2,000 people on
full-size Cradle, straight below where the game starts: a landing pad of 30 m
radius with a control tower, and around it some 360 buildings, streets and
trees, made by a formula (`towns.md`), all within 800 m.

## In the game

Only `main_full.tscn` has a place.

- T cycles through planets, stations, portals and then places: from the start,
  press it twice.
- The village is drawn within 20 km.
- No plants or rocks of the ground's biome stand inside it (`biomes.md`).
- On foot, buildings, tree trunks and lamp posts are solid: for the player,
  thrown objects and bullets. A trunk is as wide as its kind's, scaled to the tree, and 30% of
  its height tall (a cactus all of it, a palm 90%). Crowns and
  streets are not, and one cannot go into a building.
- On foot, the help line names the nearest place to visit (`towns.md`).
- Somebody stands on the pad, and can be talked to: see
  [dialogue.md](dialogue.md).
- Within 12 m of the ship nothing is solid, in case it landed among them.
- The shooting targets beside the ship take no account of the village: a house
  may stand in front of one.
- **The ship is not stopped**: it flies and lands through everything.

## A place's frame

x east (the way the ground moves as the planet spins), y up, -z north, in metres
from its centre on the ground. At a pole, where there is no east, any direction
serves. Things stand on the curving ground. On a planet with heights the
centre is raised to the place's terrace (`biomes.md`, "Terraces"): its level,
the height at its centre.

## Rules for data

`data/places_full.json` is a list of places, named by `places` in a systems file.
Each has `name`, `body`, `direction` (from the planet's centre, as the planet is
before it has turned), `radius` (at most a tenth of the planet's), optionally `pad_radius`, `houses` as
`[east, north, width, depth, height, turn in degrees]`, `trees` as
`[east, north, height]` (each of a kind of tree of the biome at the place's
centre, by the formula, as tall as written; broadleaf where no tree grows or
the planet has no biomes), or instead of both a `town` (`towns.md`), optionally
`residents` as `{"at": [east, north],
"character": an id in data/characters.json}` for notables, optionally `id`
(by default the name in lower case, `_` for spaces; unique in the file) and
`people`, its people from the formula (`population.md`). The character brings
their name, faction and role (`characters.md`, `crew.md`). Everything is
centred within the radius. The pad is not a rule: only the data keeps it clear.

A place with people shows a few of them at once, chosen by the hour of game
time when the ship lands (`Place.show_people`, `population.md`, Who is shown;
in a town, `towns.md`).

## In code

- `core/place.gd`, `core/place_list.gd`: where a place is and what stands in it.
  Positions are double precision; what is within it is relative to its centre.
- `core/town_plan.gd`, `core/town_rules.gd`, `data/towns.json`: a town from the
  formula (`towns.md`).
- `village_solid.gd`: the collision shapes, made when the player first steps out
  and kept until the ship leaves. They are in the ship's frame, where a landed
  ship's surroundings stand still. It also remembers where residents stand.
- `village_view.gd`: one MultiMesh for each kind of tree, from the plant kit
  (`plant_looks.gd`, `biomes.md`) scaled to its height, for streets, and for each
  model of the buildings' kit and of the service yards (`towns.md`, "Drawing"), so that moving the
  world costs a few nodes however many things there are.
  Residents are the exception, with two nodes each.

## How many things it takes

Measured once (December 2026) in the game on an RTX 3060 laptop at 1280x720,
with the village grown to a radius of 1 km (6% houses), flying over it and
standing in it. Boxes and eight-sided cones, no shadows.

| Things | Frame, flying | Frame, on foot | Stepping out the first time |
|---|---|---|---|
| 0 | 1.7 ms | 1.3 ms | 27 ms |
| 320 | 1.5 ms | 1.2 ms | 33 ms |
| 1,000 | 1.4 ms | 1.1 ms | 34 ms |
| 10,000 | 1.4 ms | 1.1 ms | 176 ms |
| 30,000 | 1.5 ms | 1.3 ms | 433 ms |

- Frame times do not grow with the village: no chunks or simpler distant models
  are needed at this scale. Real models and shadows would change this.
- The cost is a pause when first stepping out after landing, to make the
  collision shapes. The
  first thing to fix for a large town: make them near the player only, or over
  several frames. The 27 ms with nothing there is the ground's height map, made once for a size
  of planet.

## Later

Perhaps the ship colliding, hills, and more people.
