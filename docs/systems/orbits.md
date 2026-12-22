# The sun and orbits

The sun stays put. Planets circle it, and a moon circles a planet.

There are two systems. The game is played in the full-size one; the small one is
only for tests. Rules hold for both; where numbers differ, the text says which.

## The full-size system

`godot/main_full.tscn`, the scene the menu starts, has the real sizes and
distances of the Sun, Earth (Cradle), Mars (Ember) and the Moon (Thimble), from
`data/planets_full.json` and `data/stations_full.json`. A portal leads from it to
another system (`portals.md`).

| | Radius | Gravity | Orbit | Turns in |
|---|---|---|---|---|
| Sun | 696,000 km | 274 m/s^2 | | |
| Cradle | 6,371 km | 9.8 | 149.6 million km, a year | 24 h |
| Ember | 3,390 km | 3.7 | 227.9 million km | 24 h 40 min |
| Thimble | 1,737 km | 1.6 | 384,400 km | one orbit |

- Cradle has 100 km of air; ships follow its spin fully below 150 km and not at
  all above 200 km.
- The game starts 115 km up.
- Cruise reaches 500,000 km/s, faster than light. From the start: Thimble about
  1 minute, Ember about 6.
- Low orbit needs 7.8 km/s: about 5 minutes of full thrust from above the air.
- Not retuned for this size: the cannon (its shells cannot orbit Cradle and are
  forgotten 2,000 km away), the orbit guide, assisted climbing (17 minutes to
  leave the air nose up) and terrain.

**The year.** Cradle's axis leans 23.4 degrees to its orbit's, as Earth's does, so
the sun stays within 23.4 degrees of its equator. The game starts with it 20
degrees south and going north: midwinter in the north, a month past its shortest
day, with the sun over the equator after 60 days. A day lasts 12 hours of light at
the equator all year, 8.6 to 15.4 at 45 degrees north; within 23.4 degrees of the
poles the sun stays up, or down, for days to months.

- The orbits were turned to give this, not Cradle's or Ember's axes: each world's biomes, winds
  and places are laid out from its axis.
- Ember's orbit is in the same plane, and its axis leans as much (Mars: 25
  degrees). It starts 40 degrees behind Cradle, up in Hamlet's sky.
- Thimble's orbit leans 5 degrees to Cradle's, as the Moon's does to Earth's.
- Only the light follows the year. The climate does not: temperatures, plants and
  snow stay as they are.

## The small system

`godot/main.tscn` is the one most tests use, being quicker to fly round.

| | Radius | Surface gravity | Orbits | At | Speed, time to go round |
|---|---|---|---|---|---|
| Sun | 1,000 km | 98 m/s^2 | | | |
| Cradle | 100 km | 9.8 | Sun | 30,000 km | 1.8 km/s, 29 h |
| Ember | 60 km | 6.0 | Sun | 45,000 km | 1.5 km/s, 53 h |
| Thimble | 20 km | 1.6 | Cradle | 600 km | 400 m/s, 2 h 36 min |

Values are in `godot/data/planets.json`. The planets' orbits are tilted by 40
degrees, so that the sun is well up in the sky where the game starts. Ember
starts about 29,000 km from Cradle; the distance changes as both move.

## Motion

A body with a parent follows a fixed circle at the speed the parent's gravity
requires, carried along with the parent. It does not pull its parent.

## Spin

| | One turn | Ground speed at the equator | In the small system |
|---|---|---|---|
| Cradle | 24 h | 463 m/s | 1 h, 175 m/s |
| Ember | 24 h 40 min | 240 m/s | 2 h, 52 m/s |
| Thimble | 27.5 days (one orbit: the same face towards Cradle) | 5 m/s | 2 h 36 min, 13 m/s |

The sun does not spin. The game starts over Cradle's equator with the nose
pointing east.

- The ground and the air turn with the body. A landed ship rides along.
- **Assist and cruise follow the turning ground** low down: fully below 20 km,
  fading to not at all at 40 km. A body may set its own two heights with
  `corotation` in the data, as full-size Cradle does (150 and 200 km). The speed
  on screen, hovering, top speed and touchdown limits are all relative to it, and
  the ship turns with it.
- **Unassisted physics does not change.** The ship keeps its real momentum; the
  air and ground move around it. Switching assist off while hovering keeps the
  speed the ground gave.
- **Orbits ignore spin.** The orbit readouts and guide measure against the
  non-turning planet. Launching eastward starts with the ground's speed;
  westward has to cancel it first. The guide's heading advice is about
  this non-spinning motion, so after lift-off it asks you to head east.

Not included: seasons in the climate, and planets bulging from their spin. In the
small system, the planets' axes lie at right angles to their orbits', by accident.

## Frames: what speeds are measured against

Each orbiting body has an influence: `orbit distance x (mu / (3 x parent
mu))^(1/3)`. About 1.5 million km for Cradle, 1.1 million for Ember, 61,000 km for
Thimble; in the small system 2,100, 1,900 and 78 km.
Inside one, everything is measured relative to that body (the smallest, if
inside two), and it carries the ship along: assist hovers over it, cruise,
landing, instruments and the orbit guide use it, and a landed ship rides it.
Outside them all, speeds are relative to the sun.

With assist on, entering an influence makes the engines match that body's
speed: about 20 minutes for Cradle, 40 s for the moon (small system: 70 s and
20 s). Leaving a planet's influence
on any side starts the same long change back to the sun.

Unassisted flight feels the pull of every body. Beside a moving body, the pull
on the body itself is subtracted, which leaves the tide. Crossing an edge changes
nothing physically.

**Known problem:** these bodies are faster than assisted top speed. Flying out
of the front of an influence with assist on, the ship brakes, the body catches it
again, and this repeats. In the small system Thimble's edge is close enough to
meet this; a planet's is some 2,000 km out. Cruise or unassisted flight gets away. Left as it
is for now.

An orbit reaching beyond the influence is shown as an escape.

## The stars

4,000 points in fixed directions (`godot/stars.gd`): scenery, not places one can
go. They turn as the ship turns, hide behind bodies, and fade out in a daytime
sky.

## The sun

Its light comes from where it is, as seen from the ship, so a distant planet's day
side can look somewhat off. It does not burn and cannot be landed on: within about
1.6 million km of its surface (1,000 in the small system) its pull beats the
engines, and only cruise (which still works on its surface) gets away.

## Rules for data

A spinning body has `spin_period` (s) and `spin_axis`, or if it orbits,
`tidally_locked`, and may set `corotation: [full, none]` in metres (see Spin).
Any body may name its world of biomes, `"biomes"` (`biomes.md`); an unknown one
is rejected.
An orbiting body has `parent` (listed earlier, with gravity), `orbit_distance`,
`orbit_angle` and optionally `orbit_tilt` and `orbit_turn` (degrees: its plane
turned about the X axis, then about Y), and may have air. It is
rejected if its influence reaches its parent (or the parent's air, or within
the height where ships stop following a spinning parent), reaches beyond the parent's influence, is too small
to carry a ship near it (less than twice its radius, or inside its own air, or,
if it spins, less than the height where ships stop following it), or overlaps that of another
body with the same parent.

A station gives `body` and `offset`, and travels with that body. The offset must
be outside the body and inside its influence. A station does not turn with a
spinning body, so it must be 500 m above the height where ships stop following
it (40.5 km by default).

## In code

- `godot/core/planet.gd`: `orbit()`, `advance(dt)`, `motion(dt)`. List and
  advance a parent before its children.
- `godot/core/ship.gd` flies each step in the reference body's frame, then adds
  the body's movement. `vx, vy, vz` are world velocities; `relative_velocity()`
  is what the pilot sees and `orbital_velocity()` ignores spin.
  `match_reference()` puts a ship at rest as the pilot sees it.
- The caller advances the bodies after stepping the ship (`ship_node.gd`).

## Later

Elliptical orbits, stations in orbit, heat near the sun. Other star
systems: `portals.md`.
