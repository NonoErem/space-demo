# Portals and star systems

## Portals

A portal is a pair of rings, 200 m across, one in each of two star systems. Each
ring travels with a planet, keeping a fixed offset from it, above where ships
follow the planet's spin. It does not turn with the planet and does not pull.

- Fly through either way. Only a flying ship goes: docked or landed ones do not.
- The ship comes out placed, headed, moving and turning as it went in, **as seen
  from the rings**. The two planets' own speeds do not matter, so nothing arrives
  with a large leftover speed. Turn back through the same ring to return.
- The whole path of each step is checked, so no speed or time warp skips a ring.
- Cruise slows near a ring, as near a station.
- In time warp, the frame ends at the passage.
- Cannon shells and the target stay behind.
- Every system goes on moving while the ship is elsewhere.

## In the game

Only `main_full.tscn` has portals.

- A glowing ring with a faint film across it, lit on the night side too.
- T cycles through planets, stations, portals and then places. The marker shows the way.
- Within 3 km, the seated pilot is told to fly through the ring.
- Passing gives a short flash and names the system. The target becomes the way
  back.
- The map shows the ring when it can be told apart from its planet.
- Far things are drawn closer than they are (`view_math.gd`), so a planet can
  hide a ring in front of it until about 30 km from the ring, where the ring is a
  few pixels wide. The marker still shows it.
- Only the ship's system is drawn: **nothing is seen through a ring** before
  passing. The stars are the same in both systems.
- Held at full throttle, cruise speeds up again past the ring and is thousands
  of kilometres away about 20 s later.

## The systems

`data/systems_full.json`, for the full-size game:

| System | Bodies | Portal |
|---|---|---|
| Sun | as in `orbits.md`, "The full-size system" | 400 km above Cradle, straight over the starting point (285 km up from it) when the game starts |
| Ruby | below | 80 km above Anvil, on its sunny side at the start |

Ruby is at the small scale (`data/planets_ruby.json`):

| | Radius | Surface gravity | Notes |
|---|---|---|---|
| Ruby | 300 km | 40 m/s^2 | the star |
| Anvil | 120 km | 13 | 20 km of thick air; unassisted lift (15 m/s^2) only just raises the ship |
| Whirl | 40 km | 4 | one turn in 14 minutes: 300 m/s at the equator, where weight is under half and orbit needs 400 m/s |

From the start of the game, cruise reaches the ring in about 17 seconds.

## Rules for data

A systems file has `systems`, each with `name`, `planets` (a planets file) and
optionally `stations`, and `portals`, each with two `ends` in different systems: `system`, `body`,
`offset` (placed as a station is, `orbits.md`) and `axis`, the direction through
the ring.

## In code

- `core/portal.gd`: one ring, and whether a step goes through it.
- `core/star_system.gd`, `core/system_list.gd`: the systems and their loading.
- `core/travel.gd`: where the ship is, and moving it through. `TimeWarp.advance()`
  calls it around every step.
- `Ship.portals` holds the rings nearby, for the cruise speed.
- In the scene, `ship_node.gd` emits `system_changed` after a passage. `main.gd`
  builds every system at the start (colours in `SYSTEM_LOOKS`) and shows one.
  `portal_view.gd` draws a ring.

## Later

Seeing through a ring; other stars in the sky of another system.
