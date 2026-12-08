# Ship builder

Built one step at a time. So far: ship designs, their rules and figures, the
inside and outside a design gives, and a build screen that runs on its own. The
ship in the game is built from a design: its cabin (`interior.md`), outside,
flight figures, what shells hit and where its own leave. It is the starter, or
the design chosen with "Fly this".

## Cells

- A design is a set of cells on a grid, each 2 m wide, 2.6 m high and 2 m long:
  room for a person. Cell (i, j, k) has its middle at (2i, 2.6j, 2k) m, in ship
  axes (+X right, +Y up, -Z forward).
- Cells at the same j are a deck. Decks are joined by ladders one above the
  other (see Decks).
- Each cell is of one kind (`data/ship_cells.json`): a mass, whether one can walk
  in it, a job, and a thrust.
  - Walkable: cockpit (with the pilot's seat), room, airlock (the way out),
    ladder (up and down to a ladder above or below), cannon (a turret, with a
    gunner's seat).
  - Solid: engine (pushes forwards), thruster (turns the ship, and pushes up,
    down and sideways), tank, hull.
- Each cell faces one of the four ways on the deck, forwards if not given. An
  engine pushes the way it faces and blows the other; a cannon fires the way it
  faces, and turns from there (`weapons.md`). Only engines facing forwards count
  for now, and the cockpit must face forwards.
- Windows go in the outer walls of walkable cells, not yet in floors or ceilings.
- The airlock has one door, in one of its walls on the deck.

## Rules

A design can be built only if:

- it is in one piece;
- it has one cockpit facing forwards, one airlock, an engine facing forwards and a
  thruster, and its engines and thrusters push;
- every walkable cell, cannons included, can be walked to from the cockpit, across a deck or up and
  down ladders one above the other;
- no cell is more than 3 decks above or below the cockpit's;
- the airlock is on the bottom deck, so that its door opens onto the ground;
- nothing is anywhere in front of the cockpit, and its front has a window;
- the airlock's door is in one of its walls on the deck, opens outside and is not
  a window too;
- nothing is anywhere in an engine's exhaust, even one that does not face
  forwards (it may still cross the place outside the door), nor anywhere in
  front of a cannon;
- every window is between a walkable cell and outside;
- its thrusters can pitch, yaw and roll it (not all in one line);
- every cell is within 1,000 cells of the middle.

## Figures

- Mass: the cells' masses added up. Centre of mass: their average place,
  weighted by mass.
- Acceleration: the engines' thrust over the mass. Going up, down and sideways:
  the thrusters' thrust over the mass.
- Turning: about each axis through the centre of mass, each thruster turns the
  ship with its thrust times its distance from that axis. That is divided by the
  moment of inertia about the same axis: each cell is a solid block, and mass
  far from the centre makes the ship turn slowly.
- Top speed is 4 s of full acceleration, and top turn rates 0.5 s of full
  turning, as for the ship flown before designs.
- The ship in the game flies with these figures (`ship_node.gd` asks `fill()`
  once, when it takes the design). Cruise, how fast it climbs and how it lands
  stay settings of the ship node.
- Each thruster counts fully for every way of turning; which thrusters would
  fire for which turn is left aside, and thrusters off centre do not make the
  ship spin.
- Engines off centre do (`engine_turn()`): each pushes forwards from where it
  is, so it turns the ship about the pitch and yaw axes with its thrust times
  how far it is from the centre of mass, across or up and down; divided by the
  moment of inertia as above. Balanced engines cancel. How much of the
  thrusters' turning that takes at full thrust (`engine_share()`) is shown as
  "Off-centre engines take N% of the pitch, M% of the yaw" when it is at least
  half a percent. `flight.md` says how it flies.
- More than all of it, on pitch or yaw, is a warning (`warnings()`), not a
  problem: the design can be built and flown, but at full thrust it turns on its
  own. The builder shows "Can be built, but:" and the warnings, in yellow.

The starter design (`data/ships/starter.json`) is the ship flown so far written
as cells: 20.4 t, 24.5 m/s^2 (top speed 98 m/s), 14.7 m/s^2 upwards, turning
2.45, 2.45 and 3.96 rad/s^2 (pitch, yaw, roll). Its cannon and longer right wing
put its centre of mass 1 cm right of between its engines: they yaw it right at
0.01 rad/s^2, too little to show. Yaw is half as fast again as
the 1.6 flown before: its thrusters are as far from the yaw axis as from the
pitch axis.

## The inside (`core/ship_layout.gd`)

A design that can be built gives its inside as plain boxes and points, for a
scene to build:

- Positions are in ship axes with the centre of mass at the origin, since the
  ship turns about it. A cell's floor is 1.3 m below its middle and its ceiling
  1.3 m above, as in the cabin so far, unless another deck is above it (see
  Decks).
- Each walkable cell has a floor and a ceiling. A wall stands wherever a
  walkable cell meets anything else; walls, floors and ceilings are 0.2 m thick,
  outside the walkable space. A wall is a slab longer at an end with nothing
  walkable beside it, to close the outside corner.
- Walkable cells side by side are one open space: no inner walls or doors yet.
- A window is an opening 1.6 m wide, from 0.8 to 2.3 m above the floor. The door
  is 1.2 m wide and 2.2 m high. Walls are given whole too: windows are glazed and
  the door is closed, so nothing passes through.
- The pilot's seat is 1.4 m behind the cockpit's front wall, facing forwards.
  A gunner's seat is in each cannon cell, as far behind its wall the cannon
  faces, facing that way, with its own console (`gun_seats`, `gun_facing`,
  `gun_parts`, `gun_consoles`, in the order of `ShipDesign.cannons()`). One comes
  in 0.7 m inside the door, and steps out 1.5 m outside it.
- A lamp hangs in the cockpit and in every other walkable cell from it.
- `keep_inside()` brings a point back to where something of a given size can
  be: off the walls and inside corners, between floor and ceiling, and out of
  solid cells. Its radius must be under half a cell (1 m), and can differ along
  x and z, as for a tipped crate.
- Every seat and the console 1.1 m in front of it are solid boxes. `free_spot()`
  finds the nearest place to stand that is inside and clear of them.
- One starts on the floor midway between the seat and the door, or the nearest
  free spot to it; the loose objects start near there.
- The walls for collisions are merged where they line up, within rounding: the
  starter's, a plain 4 m by 10 m box, are one a side.

### Decks

- A walkable cell above another walkable cell shares one 0.2 m slab with it, in
  the top of the lower one: that one has 2.4 m of headroom (a person is 1.8 m).
  The slab is the lower cell's ceiling and the upper one's floor; it is listed
  with the floors. `cell_at()` counts a point in it as in the cell above.
- Ladders one above the other are open between them: a shaft, with a ceiling
  only over its top. Each ladder has rungs 0.6 m wide against the first wall,
  from the back round to the front, that its whole shaft has (`ladders`), the
  cell's whole height.
- One starts on the cockpit's floor: midway to the door if it is on the same
  deck, else just behind the seat.
- Walls stand the cell's whole height, past a shared slab, but stop under the
  floor of a walkable cell above them; so do the corner pieces that close
  outside corners, each by what is above it. Nothing drawn overlaps, where it
  would flicker. The walls one collides with still stand the whole cell, so
  that those in a line merge into one box with no seam to catch on.
- A cell with any walkable cell of the deck above it, straight up, beside or
  diagonal, has its ceiling in its top too (2.4 m of headroom): the walls up
  there stand on it.
- `cell_at()` counts a point up to 5 cm under a floor as above it, where feet
  may be. `keep_inside()` keeps something within its own deck's walls, and
  between the floor at the bottom of the shaft it is in and the ceiling at its
  top. Out of the walkable cells, it is brought to the nearest one, on its own
  deck if another is as near.
- There is no lamp in a ladder with another above it.

In the starter the door is on the left at the back, as the engines are behind
the airlock: one now steps out beside the ship rather than behind it.

## The build screen (`godot/builder.tscn`)

Opened from the main menu ("Ship builder", `menu.md`), or run on its own:

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64.exe" --path godot res://builder.tscn
```

- It opens on the starter. One deck is seen from above, front at the top, with
  the deck below it faint underneath. An arrow shows which way engines, cannons
  and the cockpit face, and two red lines how far each cannon turns; windows are
  blue edges, the door orange, the centre of mass a pink cross.
- Page Up and Page Down, or the two buttons under the tools, show the deck above
  or below; clicks act on the deck shown. A design opens on its cockpit's deck.
- Left: what a click puts, any cell kind, a window or the door. A left click puts
  it; a right click takes a cell away, or a window with the window or door tool.
  With those two a click picks the wall of the cell nearest the mouse. The door
  is moved by putting it elsewhere; it cannot be taken away alone.
- R turns the engine or cannon under the mouse a quarter clockwise, while the
  mouse is over the deck. The wheel
  zooms about the mouse; dragging with the middle button moves the view.
- Right: what is wrong with the design (`problems()`), and its figures, both kept
  up to date; then saving and loading.
- Each change is one of the design's edits:
  - `place()` puts a cell of a kind in place of any other, facing forwards.
  - `remove()` takes one away.
  - `turn()` turns an engine or cannon.
  - `toggle_window()` adds or removes a window, where one fits.
  - `set_door()` puts the door in a wall of the airlock that leads outside, in
    place of a window.

  Windows that no longer fit after a change go, among them any in a floor or
  ceiling that a design file had. The door goes with its airlock; a cell built
  outside it leaves it, shut, and `problems()` says so.
- Save writes the design under its name to `user://ships/<name>.json`, problems
  and all, in the format of `data/ships/starter.json` (`to_data()`). Names that
  differ only in capitals or spaces give the same file, which is replaced: the
  screen says so. Load reads one back: first those that come with the game
  (`data/ships/`: the starter, and "Two decks", the starter with a second deck
  over its middle and a ladder up to it), then those saved.
- Fly this saves the design, then copies it to `user://flown_ship.json`
  (`flown_design.gd`), only if it can be built. A copy, so that saving other
  designs later changes nothing.

## Flying a design

"Fly this" saves the design and copies it to `user://flown_ship.json`; a
**Play it now** button then appears, and starts the game at once. Play in the
main menu does the same with whichever design was last chosen.

The game is started by `start.gd`: it loads the full game, gives its ship the
design in `user://flown_ship.json` if there is one, then hands over. Its first
line says "Flying <name>"; if the design cannot be read or built, it says why
and the ship is the starter. Without that file, the starter, saying nothing.
Tests load the game's scenes directly, so they always fly the starter.

## The outside (`core/ship_hull.gd`)

A design that can be built gives its outside as boxes, in the same axes as the
inside:

- A block for each cell, of the cell's size, drawn in its kind's colour as on
  the build screen. For collisions they are merged where they line up.
- Landing legs under the cell farthest out each way: front left, front right,
  back left and back right (two under a ship in a line). Of cells as far out, the
  one farthest front or back of the centre of mass gets it, then the one nearest
  it sideways, so the legs do not depend on where the design sits on the grid.
  The starter stands on its left tank, its cannon and its two engines. They reach 2.7 m below
  the hull's flat bottom, which gives `ground_clearance`: 4 m for one deck.
  With several decks, the bottom is the lowest deck's, and the legs go under its
  cells only: not under a deck above that reaches out further. A bottom deck of
  one cell, or of cells in a line, stands on one leg or two.
- Panels standing just out of the outer faces: a dark one for each window, one
  for the door, a glowing exhaust where each engine blows, and a glowing panel
  on every outward face of a thruster cell (it has no one direction it pushes;
  one with cells on all four sides shows none).
  The game (`godot/exterior.gd`) dims both kinds when idle and brightens them
  with the throttle, and with the largest of pitch, yaw, roll and lift asked
  for, so thrust reads from outside as well as in the cockpit's figures.
- Behind each engine that is on, the game blows a plume of glowing particles
  the way it blows, longer with the throttle (about 1.5 m just on, 6 m at
  full). The ship node does not move (the world does), so the plume is a
  straight jet, not a trail left behind. The particles are worked out on the
  CPU (`CPUParticles3D`), which runs in the headless tests; they may move to
  the GPU one day, and all their settings are in `_plume()` and
  `_drive_plume()` for that. On the GPU (`GPUParticles3D`): the settings move
  to a `ParticleProcessMaterial`, the scale curve becomes a `CurveTexture` and
  the colour ramp a `GradientTexture1D`, and `visibility_aabb` must be set to
  cover the jet (about 0.5 m across by 7 m along it), or the whole plume
  vanishes when its default 8 m box leaves the screen.
  `GPUParticles3D.convert_from_particles()` converts a node, to check against.
- `reach`, how far the farthest corner of a block or foot is from the centre of
  mass, sets how far away the outside view is (4 times it, about 33 m for the
  starter).
- `cannons` and `cannon_facing`, where each cannon's shells leave and the way it
  faces (`weapons.md`), and the solid boxes
  are what shells hit (`combat.md`).

## In code

- `core/cell_kind.gd`, `core/cell_kind_list.gd`: the kinds of cell.
- `core/ship_design.gd`: a design, its rules (`problems()`) and its figures
  (`fill()` sets them in `ShipLimits`).
- `core/ship_layout.gd`: the inside of a design.
- `core/ship_hull.gd`: the outside of a design.
- `godot/interior.gd` and `godot/exterior.gd`: build the inside and the outside
  in the game; `godot/ship_node.gd` loads the design. `godot/outdoors.gd` makes
  the hull solid for walking outside.
- `godot/builder.gd`, `godot/design_view.gd`: the build screen, and its view of
  the deck.
- `godot/start.gd`, `godot/flown_design.gd`: what starts the game, and the
  design it flies.

## Next

Later: damage to cells (combat step 4, put off), the enemy flying a design of
its own, and stairs.
