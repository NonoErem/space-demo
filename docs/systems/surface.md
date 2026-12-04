# On the surface

Landed, the player can leave the ship and walk around it under the planet's
gravity.

## Going out and back

- F at the back of the cabin steps out behind the ship, once it has landed and
  settled level (within 0.002 rad).
- F within 12 m of the ship's centre gets back in.
- While the player is out, the ship cannot take off, time stays normal, and the
  flight keys, seat, docking and map are not available.

## Moving

| | Value |
|---|---|
| Walking speed | 3 m/s |
| Grip: change of speed on the ground | 0.8 x gravity |
| Jump (Space) | 3 m/s upwards |
| Farthest from the ship | 200 m |

Nothing steers in mid-air. The same legs therefore give:

| Body | Gravity | Jump height | Time off the ground | To full walking speed |
|---|---|---|---|---|
| Cradle | 9.8 m/s^2 | 0.46 m | 0.6 s | 0.4 s |
| Ember | 6.0 m/s^2 | 0.75 m | 1.0 s | 0.6 s |
| Thimble | 1.6 m/s^2 | 2.8 m | 3.8 s | 2.3 s |

The screen shows gravity, air, the last jump and the distance to the ship. Air
does not affect the player, and the planet's spin is not felt.

## In code

- `godot/core/surface.gd`: the rules and values.
- A landed ship and its ground stand still in the ship's frame, so Godot's
  physics works there directly, with down along -Y. `godot/outdoors.gd` gives it
  the ground, as a height map that follows the planet's curve, and the ship's
  hull, wings and legs. They are on their own physics layer, apart from the
  cabin's walls.
- The space under the back of the hull, between and including the rear feet, is
  closed off: there the headroom is about the player's height or less, and one
  could jam.
- Walking into something aslant slides along it. Speed that goes nowhere is
  mostly lost (at most 0.6 m/s is kept).
- `godot/ground.gd` draws the ground. Its rocks are decoration: one walks
  through them.

## Later

Objects to pick up, drop and throw, with air drag on Cradle (next). Then
perhaps shadows, solid rocks, hills, a spacesuit and oxygen, and walking
farther.
