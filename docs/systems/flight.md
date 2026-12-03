# Flight

The ship has a real velocity. A **flight assist** (G) chooses how it is flown.

| | Assist on (default) | Assist off |
|---|---|---|
| Feel | Arcade: goes where the nose points | Newtonian |
| Throttle | Target speed, fraction of 100 m/s | Thrust, fraction of 25 m/s^2 |
| Zero throttle | Brakes to a stop and hovers | Coasts |
| Gravity | Cancelled by the engines | Acts fully |
| Air | Held against by the engines | Slows the ship (`atmosphere.md`) |

## State and controls

- Position (m) and velocity (m/s) in double precision, orientation (quaternion,
  single precision).
- Controls: throttle 0 to 1, and pitch, yaw, roll -1 to 1. Out-of-range values
  are clamped, NaN counts as 0.
- Steering sets a turn rate, relative to the ship, in both modes. Turning starts
  and stops instantly (rotation is not Newtonian).
- Axes follow Godot: +X right, +Y up, -Z forward.
- Negative or non-finite ship limits count as 0. A zero, negative or non-finite
  time step does nothing.
- A step that would overflow leaves the position unchanged.
- Ship state set from outside `step` must be finite, with a unit orientation.
- Paths are approximate: call `step` with a small, fixed `dt`.

## Assisted flight

- Speed along the nose moves towards the target at the ship's acceleration.
- Sideways velocity (left over from unassisted flight) is removed at that same
  acceleration, so switching assist back on in orbit takes a while to stop.
- If gravity were stronger than the engines, the ship would sink. Neither
  planet is.

## Unassisted flight

- Forward thrust and vertical thrusters only: to slow down, turn around and
  burn.
- No top speed. Orbits and slingshots work.
- Integrated with velocity Verlet, which keeps orbits stable.

## Gravity

- Each planet pulls with `surface gravity x (radius / distance)^2`, and the
  pulls add up. Values are in `godot/data/planets.json` (Cradle 9.8, Ember 6.0).
- Planets do not move, and stations are fixed in place: they do not orbit.
  Moons do move: see `moons.md`, which also explains when speeds are relative
  to a moon.
- The display shows the strongest pull, vertical and horizontal speed, and the
  speed of a circular orbit at the current distance.

## Orbit readouts and guide

While seated and airborne, the screen shows, for the planet pulling hardest:
the nose angle above the level surface, the bank angle, and the lowest and
highest points the path would reach with the engine off (that planet's gravity
only). A path staying above 1 km, and above any air, counts as being in orbit.

With assist off, a guide lists what to correct: wings (within 10 degrees), nose
(within 4), heading against the direction of travel (within 10), throttle and
the speed still needed. While the wings are off, only they are advised, since
the pitch and yaw keys turn the ship about its own axes. The advised nose angle assumes full throttle. It is the
one at which thrust holds up what sideways speed does not yet, and removes
vertical speed over about 4 s, so it starts high and ends level. Below 3 km, and
still slow, it also climbs. On a planet with air, see `atmosphere.md`. The maths is
in `godot/core/orbit_guide.gd`.

## Ground

The ship can reach the surface and land: see `landing.md`, which also covers
the vertical thrusters. The whole path of each step is checked, so it cannot
pass through a planet.

## Cruise drive

- A faster mode for travel between planets, whatever the assist setting.
  Throttle is then a fraction of cruise speed (50 km/s). Gravity is ignored.
- Above normal top speed (in cruise or just after), turn rates are reduced.
- The cruise acceleration applies when the speed or the target speed is above
  normal top speed. Near a planet, acceleration is therefore normal.
- After leaving cruise, the whole velocity slows to normal top speed at the
  cruise rate. Only then does the assist setting apply again. Tapping cruise
  twice therefore brakes from any speed.
- Leaving cruise with assist off sets the throttle to zero.
- Cruise does not go below the minimum altitude (1 km). Lower than that, it
  cannot descend at all: it holds the present altitude or climbs.
- Near a planet, cruise speed is capped at `(altitude - minimum altitude) x
  approach rate`, never below normal top speed. It is also capped near a
  station (see `docking.md`).
- The time to arrival on screen is a rough figure, shown only when heading at
  the target, in cruise or with assist on.

## In Godot

The model is `godot/core/ship.gd`. `godot/ship_node.gd` steps it on each physics
frame. The test scene `godot/main.tscn` reads the keyboard, by physical key
position (QWERTY names), while the player sits in the pilot seat (see
`interior.md`): Up/Down arrows throttle, A/D yaw, Q/E roll, S/W nose
up/down, Left Shift/Ctrl thrust up/down, Space cruise, G flight assist, X throttle off and leave cruise, T
target marker, F dock and undock, number keys choose dialogue replies.
Switching assist sets the throttle to zero and leaves cruise. Ship limits can be
tuned in the inspector on the `Ship` node.

Large distances use a floating origin: the ship stays at the centre of the
scene, never turning, and the world is drawn and turned around it. Planets beyond 200 km are drawn closer
and proportionally smaller (`godot/view_math.gd`).

The `Ship` transform is read once at start, then reset. Move the ship only
through the model. An unusable start transform is reported and replaced by the origin.

## Later

Orbiting stations and moving planets, boost, strafing, reverse, collisions
between ships. Docking is described in `docking.md`.

## Open questions

- Should turn rates ramp up and down for a heavier feel?
