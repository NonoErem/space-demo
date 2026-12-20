# On the surface

Landed, the player can leave the ship and walk around it under the planet's
gravity.

## Going out and back

- F by the door steps out 1.5 m outside it, once the ship has landed and
  settled level (within 0.0002 rad). The starter's door is on its right, at the
  back.
- F within 3 m of that place gets back in, by the door.
- While the player is out, the ship cannot take off, time stays normal, and the
  flight keys, seat, docking and map are not available.

## Moving

| | Value |
|---|---|
| Walking speed | 3 m/s |
| Grip: change of speed on the ground | 0.8 x gravity |
| Jump (Space) | 3 m/s upwards |
| Farthest from the ship | 1 km |

Nothing steers in mid-air. The same legs therefore give:

| Body | Gravity | Jump height | Time off the ground | To full walking speed |
|---|---|---|---|---|
| Cradle | 9.8 m/s^2 | 0.46 m | 0.6 s | 0.4 s |
| Ember | 6.0 m/s^2 | 0.75 m | 1.0 s | 0.6 s |
| Thimble | 1.6 m/s^2 | 2.8 m | 3.8 s | 2.3 s |

The screen shows gravity, air, the last jump and the distance to the ship. Air
does not affect the player, and the planet's spin is not felt.

## In water

| | Value |
|---|---|
| Wading | from 3 m/s at the edge to 1 m/s, 1.4 m deep |
| Swimming, where it is deeper | 1.2 m/s, the head out |
| Jumping | only up to 0.8 m deep |

- Swimming needs the hands: what is held is let go and the gun put away.
- F by the door gets back in, from the water too.
- There is no diving. One cannot pass under a ship on its floats.

## Talking

E talks to somebody within reach: see [dialogue.md](dialogue.md).

## Objects

Going out puts a rack beside the ship, to the right of where one comes out.

| Object | Mass | Fastest fall on Cradle | Thrown at | Notes |
|---|---|---|---|---|
| Ball | 0.43 kg | 20 m/s | 15 m/s | Bounces and rolls |
| Crate | 10 kg | 25 m/s | 5.5 m/s | Stacks |
| Heavy block | 50 kg | 93 m/s | 2.4 m/s | Hardly moves when pushed |
| Sheet | 0.2 kg | 3.2 m/s | 15 m/s | Falls slowly in air |

- E on a stand takes a new one; E on an object picks it up; E again puts it
  down. A click throws it where the player looks (the first click after Esc only
  takes the mouse back).
- In the sea the ball, the crate and the sheet float and the heavy block sinks:
  each is lifted by the weight of the water it takes the place of, from its
  own size and mass, and slowed by it. Light ones move some of the water with
  them, or they would shoot up.
- The rack and the targets are put out only on dry ground: land by the shore to
  throw things in.
- A held object touches nothing and weighs nothing to carry.
- It is let go from the hands' place, or else straight ahead. Where neither is
  free (nose against the ship), it stays held and the screen says so. Getting
  back in then removes it.
- The same arm everywhere: at most 15 m/s, and 150 J for heavier things.
  Gravity and air change what happens next.
- Without air (Ember, Thimble) everything falls alike.
- The player pushes objects by walking into them, no harder than their grip,
  so less in low gravity, and not in mid-air. They can be stood on; the
  player's weight does not press on them.
- At most 20 objects; taking another removes the oldest. Objects farther than
  1.1 km are removed, and all of them, with the rack, when the ship takes off.

Simplifications: air drag is the same whichever way an object faces, so the
sheet does not glide or flutter. A thrown object does not push the thrower back.

## Gun

Q draws a gun, and targets stand behind where one comes out (`weapons.md`).

## In code

- `godot/core/surface.gd`: the rules and values.
- A landed ship and its ground stand still in the ship's frame, so Godot's
  physics works there directly, with down along -Y. `godot/outdoors.gd` gives it
  the ground, as a height map 2.2 km across, and the ship's
  hull, legs and feet, as boxes from its design (`ship_builder.md`). They are on
  their own physics layer, apart from the cabin's walls.
- The hull stands 2.7 m above the ground on its legs: one can walk under it, and
  only the feet are in the way. A high jump reaches it.
- Walking into something aslant slides along it. Speed that goes nowhere is
  mostly lost (at most 0.6 m/s is kept).
- `godot/core/object_kind.gd`: the objects' drag, throwing and pushing rules;
  values in `godot/data/objects.json`.
- `godot/loose_body.gd` is a Godot `RigidBody3D`, which falls, bounces, slides,
  tumbles and stacks; `godot/loose_objects.gd` is the rack and the hands.
- Objects and the rack's stand are drawn with the models in
  `godot/assets/models/objects/`, or as plain shapes where one is missing. A
  model fills its collision shape exactly. `art/blender/objects/kit.py` makes
  them (previews: `art/previews/objects.png`, `rack.png`), taking sizes and main
  colours from `objects.json`: run it again, then
  Godot's import, after changing one there.
- Godot's continuous collision detection stops all bouncing, so the ball goes
  without it and is bounced off the ground by the game when it comes in fast.
- Anything else whose middle gets below the ground is lifted back, by as much
  as its deepest corner is under the ground at that corner: the thin sheet
  otherwise often fell through. Less deep, the physics pushes it out itself.
  So is anything with a corner more than 5 cm in, deeper than the physics
  lets a lone object sink: a sheet thrown edge first otherwise stayed stuck. (Lifted
  whenever its lowest point was below the ground under its middle, anything
  lying on a slope seemed sunk, was lifted every step and slid away:
  `tests/slope_scene_test.gd`.)
- Air drag is left out below 0.1 m/s, where it does not matter: setting a
  body's velocity keeps it awake, and nothing ever came to rest.
- A box touching only the ground or the ship that moved less than 2 cm and
  turned less than 3 degrees in half a second is put to rest (touching
  nothing, it may be at the top of a throw). On a point of the ground's
  grid, where six of its triangles meet, one jitters too fast for Godot's own
  resting, and crept down slopes for ever. Boxes touching each other are left
  to rest together as Godot does: one put to rest alone lost its grip on the
  other, and both slid.
- Known limit: a heavy block (50 kg) resting on a sheet (0.2 kg) creeps down a
  slope, up to about 15 cm in 10 s at 5 or 20 degrees. Godot's own physics
  copes badly with such different masses touching; Jolt held the block but let
  the sheet slide out, and would change all the game's physics.
- Known limit: on a point of the ground's grid, a box on a slope close to
  what its friction holds still slides some way before resting: at 30 degrees
  a crate about 0.5 m, a heavy block about 1 m. It jitters faster there than
  the 2 cm in half a second it must keep under to be put to rest.
- **The ground's shape** (`core/local_ground.gd`), made on first stepping out
  after landing: the planet's curve; or, on a planet with heights (`biomes.md`), the
  planet's heights in the ship's frame, every 4 m, out to 1,024 m either way,
  worked out on worker threads (about 0.2 s from C++, several seconds without
  it). The ship stands level on a slope (`landing.md`), so down on foot is
  still the ship's down. The height map, the player, loose objects, the
  targets and shots all use it, on the same two triangles a cell as the
  physics engine. Between its heights it is up to about 0.2 m off the
  planet's own, and from the drawn ground, whose points near the ship are 2 m
  apart. Its points are aimed from the ship's centre, so they land a little
  aside, by distance x height under the ship / radius: under 1 m on Cradle,
  more on a small moon with high mountains.
- Heights switched by a test (`show_heights()`) take away what was put out
  beside a landed ship (the rack, the targets), as taking off does.
- `godot/ground.gd` draws the ground. Its plants and rocks, by biome
  (`biomes.md`), are decoration: one walks through them. They appear only
  within 300 m of the ship, below 1000 m.
- On a village, see `places.md`.

## Down on small bodies

"Down" on foot is the ship's down, the same everywhere around it, while real down
points to the planet's centre. The ground therefore acts as a slope falling away
from the ship, of about distance / radius: 0.6 degrees at 200 m on the 20 km
Thimble of the small system and 2.9 degrees at 1 km, next to nothing on full-size
bodies. The drawn ground also parts from the solid one out there, since its
triangles grow with distance: by up to some 20 cm at 1 km on that Thimble. It
would matter for
long walks on very small bodies such as Whirl, and the fix then is to point
gravity at the planet's centre, separately for the player, loose objects and
bullets.

## Later

Perhaps shadows, solid rocks, hills, a spacesuit and oxygen.
