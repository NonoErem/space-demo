# Flight

The ship has a real velocity. A **flight assist** (G) chooses how it is flown.

| | Assist on (default) | Assist off |
|---|---|---|
| Feel | Arcade: goes where the nose points | Newtonian |
| Throttle | Target speed, fraction of the top speed | Thrust, fraction of full thrust |
| Zero throttle | Brakes to a stop and hovers | Coasts |
| Gravity | Held: along the nose by the engines, across it by the thrusters | Acts fully |
| Air | Held against by the engines | Slows the ship (`atmosphere.md`) |

## State and controls

- Position (m) and velocity (m/s) in double precision, orientation (quaternion,
  single precision).
- Controls: throttle 0 to 1, pitch, yaw, roll -1 to 1, and "stop turning".
  Out-of-range values are clamped, NaN counts as 0.
- The ship has an angular velocity, relative to itself: see Turning.
- Axes follow Godot: +X right, +Y up, -Z forward.
- Negative or non-finite ship limits count as 0. A zero, negative or non-finite
  time step does nothing.
- A step that would overflow leaves the position unchanged.
- Ship state set from outside `step` must be finite, with a unit orientation.
- Paths are approximate: call `step` with a small, fixed `dt`.

## Turning

Thrusters change the turn rate at a limited angular acceleration, up to a
highest rate, both from the ship's design (`ship_builder.md`): for the starter,
pitch 2.19, yaw 3.36, roll 9.47 rad/s^2, up to 1.09, 1.68 and 4.73 rad/s. An
acceleration of 0 means that axis starts and stops instantly.

| | Assist on, or cruise | Assist off |
|---|---|---|
| Steering held | Sets the turn rate | Raises it, up to the highest rate |
| Released | The ship stops turning | The ship keeps turning |
| Stop key (C) | Stops all turning | Stops all turning |

- Switching assist on, or cruising, brakes a spin at the same acceleration.
- Landing, docking and the first contact of a hard landing end all turning. A
  landed ship does not turn.
- Self-levelling near the ground waits until pitch and roll have stopped.
- The three axes are independent. A real body's axes disturb each other,
  depending on how its mass is spread.
- Engines off centre turn the ship as they push (`ShipLimits.engine_turn`, from
  the design; `ship_builder.md`), by how hard they pushed in the step before:
  - With assist, they push to speed up and to hold gravity along the nose, not
    to brake, nor resting on the ground. The thrusters hold the nose against
    them, and steer with what is left, either way: while the engines push,
    turning and stopping a turn are slower. Where the engines turn it harder
    than the thrusters can hold, the rest turns it, so at full thrust it
    drifts round.
  - Without assist, they push with the throttle, and nothing holds them: the
    ship spins up unless steered against. The stop key holds them as assist
    does.
  - Not cruising (the cruise drive pushes from the middle), nor landed. Where
    an axis turns instantly (acceleration 0), the thrusters hold anything.
- The screen shows the turn rate with assist off above 1 degree per second.

## Assisted flight

- Speed along the nose moves towards the target at the ship's acceleration.
- Gravity is split: the part along the nose is held by the engines, the part
  across it by the thrusters. With assist the thrusters push any way across the
  nose, up to their thrust over the mass; without it, only along the ship's up.
- Holding gravity, they also move the velocity across the nose towards what
  Shift and Ctrl ask for (none when released). How fast depends on the way:
  their thrust less gravity straight up, `sqrt(thrust^2 - gravity^2)` sideways,
  thrust plus gravity down. Sideways velocity left over from unassisted flight
  is removed that way, so switching assist back on in orbit takes a while to
  stop.
- Where gravity across the nose is stronger than the thrusters, the ship sinks
  and Shift cannot lift it: a design too heavy for its thrusters takes off nose
  up, on its engines.
- Not yet honest: gravity along the nose. The speed along the nose is held at
  the target as if gravity did not pull that way, so a nose-up ship whose
  engines are weaker than gravity still hovers, and a nose-down one is held
  with zero throttle, though the engines only push forward.
- In cruise the drive does all of this, at its own acceleration.

## Unassisted flight

- Forward thrust and vertical thrusters only: to slow down, turn around and
  burn.
- No top speed. Orbits and slingshots work.
- Integrated with velocity Verlet, which keeps orbits stable.

## Gravity

- Each planet pulls with `surface gravity x (radius / distance)^2`, and the
  pulls add up. Values are in `godot/data/planets.json` (Cradle 9.8, Ember 6.0).
- Planets orbit the sun, the moon orbits Cradle, and all three spin: see
  `orbits.md`, which also explains what speeds are relative to.
- The display shows the strongest pull, vertical and horizontal speed, and the
  speed of a circular orbit at the current distance.

## Orbit readouts and guide

While seated and airborne, the screen shows, for the planet pulling hardest:
the nose angle above the level surface, the bank angle, and the lowest and
highest points the path would reach with the engine off (that planet's gravity
only). A path staying above 1 km, and above any air, counts as being in orbit.

With assist off, a guide lists what to correct: wings (within 10 degrees), nose
(within 4), heading against the direction of travel, spin aside (within 10), throttle and
the speed still needed. A roll, nose or
heading correction ends with C, since the ship would otherwise keep turning. While the wings are off, only they are advised, since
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
  Throttle is then a fraction of cruise speed (500 km/s). Gravity is ignored.
- Above normal top speed (in cruise or just after), turn rates are reduced.
- The cruise acceleration applies when the speed or the target speed is above
  normal top speed. Near a planet, acceleration is therefore normal.
- After leaving cruise, the whole velocity slows to normal top speed at the
  cruise rate. Only then does the assist setting apply again. Tapping cruise
  twice therefore brakes from any speed.
- Leaving cruise with assist off sets the throttle to zero.
- Cruise does not go below the minimum altitude (1 km). Lower than that, it
  cannot descend at all: it holds the present altitude or climbs.
- Where the ground rises ahead, it climbs with it and keeps advancing. The climb
  counts as part of the way, so steep ground slows it and never throws it up
  (`landing.md`).
- Near a planet, cruise speed is capped at `(altitude - minimum altitude) x
  approach rate`, never below normal top speed. It is also capped near a
  station (see `docking.md`) or a portal (see `portals.md`).
- The time to arrival on screen is a rough figure, shown only when heading at
  the target, in cruise or with assist on.

## In Godot

The model is `godot/core/ship.gd`. `godot/ship_node.gd` steps it on each physics
frame. The test scene `godot/main.tscn` reads the keyboard, by physical key
position (QWERTY names), while the player sits in the pilot seat (see
`interior.md`): Up/Down arrows throttle, A/D yaw, Q/E roll, S/W nose
up/down, C stop turning, Left Shift/Ctrl thrust up/down, Space cruise, G flight assist, X throttle off and leave cruise, T
target marker, M the orbit map (`map.md`), comma/period time warp (`time_warp.md`), H gravity aboard (`cabin.md`), F dock and undock, number keys choose dialogue replies.
Switching assist sets the throttle to zero and leaves cruise. Ship limits can be
tuned in the inspector on the `Ship` node.

V switches the pilot between the cockpit and the outside view (`interior.md`).
In the outside view, dragging the mouse with the left button held turns the view
round the ship, as if the ship were pulled round under it: right brings the view
round to the ship's left, down brings it higher. It goes all the way round, and
up or down to 80 degrees from level. It stays at the same distance, looking at
the ship's centre of mass, turned with the ship. The angle is kept while
outside; going back to the cockpit with V puts it behind again. Holding the right
button still zooms. Only the seated pilot can turn it: not at a cannon, nor on
foot. The angle's rules are `godot/core/outside_view.gd`; `main.gd` turns the
camera from `main.tscn`'s resting place and facing by it.

Large distances use a floating origin: the ship stays at the centre of the
scene, never turning, and the world is drawn and turned around it. Planets beyond 100 km are drawn closer
and proportionally smaller (`godot/view_math.gd`).

The `Ship` transform is read once at start, then reset. Move the ship only
through the model. An unusable start transform is reported and replaced by the origin.

## Later

Stations in orbit, boost, strafing, reverse, collisions
between ships. Docking is described in `docking.md`.

## Open questions

- Is holding an attitude by hand with assist off too hard? An attitude hold
  switch would help.
