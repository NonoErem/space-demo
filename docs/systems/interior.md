# Ship interior

The player walks inside the ship in first person, flies it from the pilot's
seat, and works each cannon from its gunner's seat (`weapons.md`).

## Rules

- The ship has artificial gravity: 9.8 m/s^2 towards its floor, whatever the
  ship does outside. H switches it off (`cabin.md`).
- The player starts on foot in the cabin, between the seat and the door.
- Ships of several decks have ladders between them (`ship_builder.md`). With the
  gravity on, in a ladder cell one holds on instead of falling: Space climbs and
  Ctrl goes down, at 1.5 m/s, and walking steps off it. In the top ladder, which
  has no floor, one hangs on at the height one stepped in. With the gravity off,
  one floats up and down the shaft as anywhere.
- R sits down when within 1.5 m of the pilot's seat, or of a gunner's seat, on
  its deck. R stands up again, except while docked.
- Flight keys, docking and target selection work only from the pilot's seat;
  the cannons only from their own.
- On standing up, the ship keeps its throttle, cruise and assist settings, and
  the steering is released. With assist off it therefore keeps any turn it had
  (the screen says to sit down to stop it) and, with throttle on, keeps
  accelerating.
- Landed, F within 1.5 m of the door, on its deck, goes outside (`surface.md`).
- Time warp works seated or standing (`time_warp.md`).
- Seated, M shows the orbit map (`map.md`).
- On foot, Q draws a gun (`weapons.md`).
- Holding the right mouse button magnifies the view 10 times, anywhere but
  docked or on the map; looking turns as much slower. Far things are their real
  size, so a moon as ours is only half a degree wide without it.
- Seated, V switches between the cockpit window and the outside view. The choice
  is remembered. In the outside view, dragging with the left button held turns
  the view round the ship (`flight.md`).

## Controls (physical keys, QWERTY names)

| Key | On foot | Pilot's seat | Gunner's seat |
|---|---|---|---|
| W A S D | Walk | Flight controls (see `flight.md`) | Nothing |
| Space, Ctrl | On a ladder: climb, go down | Nothing | Nothing |
| Mouse | Look | Outside view, left button held: turn the view round the ship | Aim the cannon; hold the left button: fire |
| Right button, held | Zoom 10 times | Zoom 10 times | Zoom 10 times |
| R | Sit, near a seat | Stand up | Stand up |
| F | Go outside, by the door | Dock and undock | Nothing |
| E, click | Talk to crew; take, put down, throw | E rolls | Click fires |
| Q, 1, 2 | Gun: draw, choose | Q rolls | Nothing |
| B | Nothing | Target for the cannon | Target for the cannon |
| K | Nothing | Fight an enemy ship | Fight an enemy ship |
| J | Nothing | Gunners: hold fire or fire at will | Nothing |
| P | Nothing | Give the crew's pilot the helm, or take it back | Nothing |
| H | Gravity generator | Gravity generator | Gravity generator |
| V | Nothing | Cockpit or outside view | Nothing |
| Esc / click | Free / capture the mouse | Mouse is already free | Free / capture the mouse (that click does not fire) |

## In Godot

- The ship never moves or turns in the scene. `main.gd` turns the `World` node
  (planets, station, dust, sun) the opposite way to the ship's orientation. The
  interior therefore stands still, and walking in it needs no moving-platform
  tricks. Anything outside the ship must be a child of `World`.
- The cabin is the inside of the ship's design (`ship_builder.md`):
  `godot/ship_node.gd` loads `data/ships/starter.json` and keeps its layout, and
  `godot/interior.gd` builds it from boxes, in the ship's frame, with the seats,
  consoles and lamps where the layout puts them. Solid boxes that line up are
  merged: a seam between two can catch a crate pushed along it.
  `godot/character.gd` is a `CharacterBody3D`. Ladders are drawn as two rails
  and rungs, and are not solid.
- On a ladder the player moves in Godot's floating motion mode: in the grounded
  one, the rounded bottom of the capsule slides down the edge of the floor
  as one steps into a shaft.
- The player and loose objects are kept inside by the walls, and also brought
  back by the layout's `keep_inside()` if a hard push carries them through.
- The interior is on render layer 2, which the sun skips: there are no shadows,
  so it would otherwise shine through the walls.
- Cameras inside need a near distance around 0.1 m or more. At 0.05 m, with the
  2000 km far limit, nothing is drawn at all.
- The interior (two decks, each 4 m by 10 m at most, for the starter) and the hull seen from outside
  are separate shapes, both from the design. Only one is visible at a time.

Walking is movement and presentation. What is felt aboard is in `core/cabin.gd`.

## Later

Walking in stations, doors, other things to use on board,
real models.

## Open questions

- Should standing up with assist off cut the throttle?
- Should the player be able to get up while docked?
