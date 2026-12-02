# Flight

Handling is **arcade**: the ship goes where its nose points.

## Now

- State: position (m, double precision), orientation (quaternion, single
  precision), speed along the nose (m/s).
  There is no separate velocity, so there is no sideways drift.
- Controls: throttle 0 to 1, and pitch, yaw, roll -1 to 1. Out-of-range values
  are clamped, NaN counts as 0.
- Throttle sets a target speed (fraction of top speed). Speed moves towards it
  at the ship's acceleration, so zero throttle brakes to a stop.
- Steering sets a turn rate, relative to the ship. Turning starts and stops
  instantly.
- Axes follow Godot: +X right, +Y up, -Z forward.
- Negative or non-finite ship limits count as 0. A zero, negative or non-finite
  time step does nothing.
- If a step's new position would overflow, the position is left unchanged.
- Ship state set from outside `step` must be finite, with a unit orientation.
- A turning path is approximate: call `step` with a small, fixed `dt`.

## In Godot

The model is `godot/core/ship.gd`. `godot/ship_node.gd` steps it on each physics
frame. The test scene
`godot/main.tscn` reads the keyboard, by physical key position (QWERTY names):
W/S throttle up/down, X cuts it, A/D yaw, Q/E roll, Down/Up arrows nose up/down.
Ship limits can be tuned in the inspector on the `Ship` node.

The `Ship` transform is read once at start, then overwritten every physics
frame. Scale the child meshes, not `Ship`, and move the ship only through the
model. An unusable start transform is reported and replaced by the origin.

## Later

Boost, strafing, reverse, collisions.

## Open questions

- How to cross planet-to-planet distances (time acceleration, jump, scaled space).
- Should turn rates ramp up and down for a heavier feel?
