# Places on planets

A place is a spot fixed to a planet's surface, turning with it, with things
standing on it. The one so far is **Hamlet**, a village on full-size Cradle,
straight below where the game starts: 20 houses, 300 trees and a landing pad of
30 m radius, all within 200 m.

## In the game

Only `main_full.tscn` has a place.

- T cycles through planets, stations, portals and then places: from the start,
  press it twice.
- The village is drawn within 20 km.
- The ground has no decorative rocks inside it.
- **Nothing of it is solid yet**: the ship and the player pass through houses and
  trees.

## A place's frame

x east (the way the ground moves as the planet spins), y up, -z north, in metres
from its centre on the ground. At a pole, where there is no east, any direction
serves. Things stand on the curving ground.

## Rules for data

`data/places_full.json` is a list of places, named by `places` in a systems file.
Each has `name`, `body`, `direction` (from the planet's centre, as the planet is
before it has turned), `radius` (at most a tenth of the planet's), optionally `pad_radius`, `houses` as
`[east, north, width, depth, height, turn in degrees]` and `trees` as
`[east, north, height]`. Everything is centred within the radius. The pad is not
a rule: only the data keeps it clear.

## In code

- `core/place.gd`, `core/place_list.gd`: where a place is and what stands in it.
  Positions are double precision; what is within it is relative to its centre.
- `village_view.gd`: one MultiMesh for each of walls, roofs, trunks and crowns,
  so that moving the world costs a few nodes however many things there are.

## Later

Solid houses and trees, walking farther from the ship, measuring with many more
things (roadmap step 19). Then perhaps the ship colliding, hills and people.
