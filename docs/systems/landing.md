# Landing and take-off

The ship can come down to a planet's surface, stand on its landing gear and
leave again. The surfaces are smooth spheres, or, on planets with biomes, their
mountains and hills (`biomes.md`): its ground (`Planet.ground_height()`), flat on
places' terraces.

## Vertical thrusters (Left Shift up, Left Ctrl down)

They push along the ship's own up, and are ignored in cruise.

| | Assist on | Assist off |
|---|---|---|
| Effect | Target vertical speed, 20 m/s, reached with what the thrusters have left after holding the ship up (about 5.5 m/s^2 for the starter on Cradle); none if they are weaker than gravity | Thrust, from the design (15.3 m/s^2 for the starter) |
| Released | Vertical drift is removed | Gravity acts |

With assist on, a descent on the thrusters slows near the ground: at most
`height x 0.25` m/s, and no faster than the thrusters, less gravity, can stop
in that height (`sqrt(2 x braking x height)`), never less than 3 m/s. Diving
nose first is not slowed.

## Touching the ground

On a spinning body, speeds here are relative to the turning ground (`orbits.md`).

Height is measured from the bottom of the gear, `ground_clearance` below the ship's
centre (5.3 m for the starter). A
contact is good if all three hold:

- at most 5 m/s downwards;
- at most 2 m/s sideways;
- tilted at most 15 degrees from level (from the slope, on heights).

Level is the ground's: on a slope, square to it. Ground steeper than the ship
may stand tilted (15 degrees) is no place to land: "the ground is too steep
here". Flying into a mountainside, the ship meets it as any ground and slides
along it if the contact is shallow, never through it: its path is checked
every metre, then more closely where it would go in. A ship come down on ground
too steep rests there, unlanded, until it lifts off. Contact is judged under the
ship's centre only: on a slope its nose or tail may dip into the drawn ground.
With assist it levels with the planet, not with the slope: flying low, the
slopes passing below would rock it, and landed it stands level on its gear, so
that down aboard and on foot outside is the planet's down. Its tilt from the
slope is then as steep as the slope.

Otherwise it is a hard landing: the ship stops, and the screen says why. There
is no damage. This also means that the ground no longer lets a fast ship slide.

## On the sea

A ship comes down on the sea under the same rules of speed and tilt, the water
being level (`biomes.md`, "In the sea").

- **Less than 2.4 m deep** its legs reach the bottom, and it stands there.
- **Deeper**, four floats open under its corner cells (from 15 m up) and hold
  the hull's bottom 0.3 m above the water (`ShipHull.FLOAT_HEIGHT`), so that
  the cabin's floor and the door stay dry. By its weight the starter's bare
  hull would sit 0.4 m deep, its door in the water. The screen says AFLOAT.
- In code, `ShipLimits.draft` is how far the gear goes under water, and
  `Ship.height_above()` measures from where the ship would rest. The floats
  are solid on foot while open. `exterior.gd` draws them: with
  `assets/models/ship/float.glb` (made by `art/blender/ship/landing_float.py`)
  if it is there, else as plain boxes. Legs in neighbouring cells front to back
  would make two floats overlap, each being 4 m long.

## Landed

The ship is landed when it rests on the ground, slow and level enough, without
up thrust. On a spinning body the planet turns after the ship's step. With
assist the ship moves relative to the ground and checks this before it turns
along with it. Without assist it moves at its own speed, the ground's spin
included, so it meets the ground turned ahead by that step. Either way it
never looks at ground a step of spin away (a few metres on Cradle): on slopes
that missed the ground under it by up to a metre. A good contact takes away
only the ship's speed into the ground relative to it: on a slope the spinning
ground's own speed has a part into it (tens of m/s on Cradle), and taking that
away threw unassisted ships up instead of landing them.

- It stays put: throttle, steering, cruise and down thrust are ignored.
- It settles flat on its gear.
- Up thrust takes off.
- The player can stand up, walk inside and go outside (`surface.md`).

## Help with assist on

Below 100 m, the ship levels itself while the pilot is not pitching or rolling,
once it has stopped turning in those directions.
Releasing the controls therefore also cancels a nose-up or nose-down attitude
there. Not for a ship whose thrusters are weaker than gravity: level, it would
sink, so it stays as the pilot left it, to climb nose up on its engines. Such
a ship takes off by holding Shift to leave the ground, then pitching up and
opening the throttle. Resting on the ground with the throttle closed, it still
levels, so that a tilted ship can land.

## Cruise

Cruise still stops 1 km above a planet. Lower than that, it cannot descend. The last kilometre is flown normally.

At that floor, or lower, it follows rising ground: what is left of a step's move
once the ground blocks it is made level when heading uphill (downhill it follows
the slope), in pieces of 1 m, longer for moves over 400 m, each raised to the
floor (`Ship._climb_along()`). The ship goes no further than the move was long,
climb included: a slope of 60 degrees halves its speed over the ground. The
climb is not part of its velocity, where it would be braked as drift: that
slowed the ship to a crawl on long slopes. Before this, it also hung still
wherever the slope steepened ahead, its speed still reading 100 m/s.

With the nose some 45 degrees down or more, the ship nearly stops at the floor,
even over flat ground: too little of its push is along it.

Lower than 1 km the floor is the present height above the ground. It grows as
the ground falls away, and does not come down again: over hills, the ship slowly
gains height.

Outside cruise, this does not apply: reaching the ground is a landing, good or bad.

## In Godot

- The rules are in `godot/core/ship.gd` (`landed_on`, `landing_fault`).
- `godot/ground.gd` draws the surface below 20 km of altitude (or 1% of the
  radius if more: 64 km on full-size Cradle), replacing the planet's sphere,
  whose flat faces are up to 30 m off in the small system. Rings of vertices are
  computed around the point under the ship, metres apart there and kilometres
  apart far away, and rebuilt after 40 m of travel (about 15 ms on the
  developer's PC; biomes are drawn by a shader, `biomes.md`). Colour
  patches, plants and rocks (`biomes.md`) help judge height and speed. They
  are only decoration: the ship does not collide with them.
- `ground_clearance` comes from the design's hull: the legs reach 2.7 m below
  its bottom (`ship_builder.md`).

## Later

Terrain and hills, re-entry, damage.

## Open questions

- Should a hard landing damage the ship?
- Unassisted, the rest of a move after touching the ground slides along it
  without its part into the slope, counted with the ground's spin included,
  not relative to the ground. Measured on Cradle-like slopes, grazing at up to
  60 m/s, it lifts the ship at most 8 cm (3 cm without spin): it comes down
  again and lands.
- The ground is rebuilt every 40 m near the surface. At very high unassisted
  speeds that is every few frames, which may stutter.
- The outside camera can go below the ground when the ship is nose up close to
  it.
