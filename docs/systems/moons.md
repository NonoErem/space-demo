# Moons

A moon is a small planet that moves. There is one: Thimble, around Cradle.

| | Thimble |
|---|---|
| Radius | 20 km |
| Surface gravity | 1.6 m/s^2 |
| Distance from Cradle's centre | 600 km |
| Speed, and time to go round | about 400 m/s, 2 h 36 min |
| Influence | about 78 km from its centre |

Values are in `godot/data/planets.json`. A moon entry has `parent`,
`orbit_distance` and `orbit_angle` (degrees, from +X towards -Z) instead of
`position`. A moon is rejected if its influence reaches its parent or the parent's air, or
is less than twice its radius (too weak to hold a landed ship).

## Motion

A moon follows a fixed circle in the horizontal (XZ) plane, at the speed the
parent's gravity requires. It does not pull its parent and does not spin.

## Flying near it

Within its influence (`orbit distance x (moon mu / (3 x parent mu))^(1/3)`),
everything is measured relative to the moon:

- assist holds speeds relative to it, so zero throttle hovers over it;
- cruise, touchdown limits, instruments and the orbit guide do the same;
- a landed ship travels with it.

Unassisted flight feels the pull of every body. In the moon's frame the pull on
the moon itself is subtracted, which leaves the parent's tide. Slingshots and
passing from one body to the other need no special handling. Crossing the edge
changes nothing physically; only what the speeds are measured against.

With assist on, entering the influence makes the engines match the moon's speed,
which takes up to about 20 s.

**Known problem:** the moon is faster than assisted top speed. Flying out of the
front of its influence (the way it is going) with assist on, the ship brakes, the
moon catches it again, and this repeats about every 8 s. Cruise or unassisted
flight gets away. How to handle it is not decided.

An orbit reaching beyond the influence is shown as an escape.

## In code

- `godot/core/planet.gd`: `orbit()`, `advance(dt)`, `motion(dt)`.
- `godot/core/ship.gd` flies each step in the moon's frame, then adds the moon's
  movement. `vx, vy, vz` are world velocities; `relative_velocity()` is what the
  pilot sees.
- The caller advances moons after stepping the ship (`ship_node.gd`).

## Later

Moons of other planets, spinning bodies, elliptical orbits, stations that orbit.
