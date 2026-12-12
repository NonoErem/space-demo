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

The starter design (`data/ships/starter.json`) is Fork: two decks with four
engines at the back, and two booms reaching forward beside the cockpit, their
front ends noses and six thrusters under them, and one plain cell on the roof
at the back. 35 cells, 29.4 t, 8 m by 14 m by 7.8 m; 34.0 m/s^2 (top speed
136 m/s), 15.3 m/s^2 upwards, turning 2.19, 3.36 and 9.47 rad/s^2 (pitch, yaw,
roll). It is balanced: the centre of mass is level with the middle of the four
engines and halfway between them sideways, so they do not turn it at all
(`engine_turn` is 0), and it flies straight without assist. For that, the
booms' plain cells are on the upper deck and their thrusters on the lower, the
airlock is on the right, and the roof cell is on the right too. The right side
is light (a cannon against the cockpit, ladders against rooms), so the airlock
and the roof cell make it up, 13.8 t a side; the roof cell also gives the upper
deck the mass the lower one has more of. Without the roof cell and with the airlock on the left, the engines
pitched it at 0.15 rad/s^2 and yawed it at 0.06; with two engines on the lower
deck only, they pitched it at 0.94 rad/s^2, nearly what its thrusters had.

The starter before Fork, a one-deck cross of 20.4 t, is kept as Cross
(`data/ships/cross.json`). Tests whose figures or places are its own fly it
(`tests/old_starter.gd`).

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

In the starter the door is on the right at the back, as the engines are behind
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
  differ only in capitals, spaces or symbols give the same file. Saving again
  the design of the same name replaces it, and the screen says so; if the file
  holds a design of another name, a dialog asks before replacing it (Fly this
  too). A unique file name was not chosen instead, as the list shows file
  names. Load reads one back: first those that come with the game
  (`data/ships/`: the starter, then Cross, the starter before it, and "Two
  decks", Cross with a second deck over its middle and a ladder up to it), then
  those saved.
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
Tests load the game's scenes directly, so they fly the starter, unless they
give the ship Cross first.

## The outside (`core/ship_hull.gd`)

A design that can be built gives its outside as boxes, in the same axes as the
inside:

- A block for each cell, of the cell's size, drawn in its kind's colour as on
  the build screen. For collisions they are merged where they line up.
- Landing legs under the cell farthest out each way: front left, front right,
  back left and back right (two under a ship in a line). Of cells as far out, the
  one farthest front or back of the centre of mass gets it, then the one nearest
  it sideways, so the legs do not depend on where the design sits on the grid.
  The starter stands on its cockpit, its cannon and its two lower engines. They reach 2.7 m below
  the hull's flat bottom, which gives `ground_clearance`: 4 m for one deck, 5.3 m for the starter.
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
  mass, sets how far away the outside view is (4 times it, about 39 m for the
  starter).
- `cannons` and `cannon_facing`, where each cannon's shells leave and the way it
  faces (`weapons.md`), and the solid boxes
  are what shells hit (`combat.md`).

## The outside from pieces

The game lists the pieces, with their variants, and draws them when their
models are there. All of them are made: the plain skin (plain off-white, no
detail yet), the special faces and the cores (below, "What is made"), so
the hull is drawn from pieces only. The look is in `docs/art.md`; this is how
the game puts it together.

Instead of a coloured block per cell, the hull is made of pieces, placed and
turned by the game from the design's grid, the way 2D tile sets choose a tile
from its neighbours (auto-tiling). Joined cells then read as one hull with
rounded edges, whatever the player builds. Every model is made by a script
(`art/blender/ship/`), so a piece may have many variants: they cost a loop in
the script, not more work.

### The pieces

A cell's block has 6 faces, 12 edges and 8 corners. Only the outer ones (with
no cell beyond them) get a piece:

| Piece | Where | Variants |
|---|---|---|
| Face | each outer face | by its kind and its 4 borders: 16 each |
| Edge | where two outer faces of the cell meet | by its length and its 2 ends: 9 each |
| Corner | where three outer faces of the cell meet | one |
| Core | inside a cell of some kinds, seen through its faces | one each: `engine`, `cannon` |

- **Faces against a cell** have no piece: two cells side by side show no wall
  between them, and decks share their floors and ceilings.
- **Edges and corners are rounded** within the block, never beyond it, so the
  outline of the whole ship is smooth.

### Faces: kind and borders

A face's **kind** says what it shows:

| Kind | Where |
|---|---|
| `side`, `cap` | plain hull: on the sides (2 m by 2.6 m), on top and below (2 m by 2 m) |
| `window`, `door` | where the design has them |
| `windscreen` | the cockpit's front face, in place of the window every cockpit has there (inside, it is still that window) |
| `exhaust` | the face an engine blows from: an open nozzle, the engine's core seen inside |
| `vent` | each outer side face of a thruster |
| `port` | the face a cannon fires from: an opening with the barrel seen in it, in place of a window there |
| `shell`, `shell_cap` | each outer face of a tank: the curve of the tank inside, on the sides and on top or below |

A face's **borders** say how it meets what is around it. Each of its four
borders is either:

- **rounded** (1): the cell's face beyond that border is outer too, so an edge
  piece is there and the face stops short of it, by the edge's radius;
- **flat** (0): the face carries on into a neighbour's face (or meets a cell
  standing out of the hull, at an inside corner), so it goes right to the
  block's border.

The model's name is its kind, then its borders as four digits, in this order
in its own frame: towards +Y, +X, -Y and -X. `side_1010` is a side face rounded
above and below, carrying on left and right, as in the middle of a row.

### Edges: length and ends

An edge is `edge_upright` (2.6 m) or `edge_flat` (2 m), then its two ends, at
-Y and then +Y in its own frame, each:

- **c**, a corner: no cell beyond the end; a corner piece meets it;
- **n**, carrying on: the next cell along has the same edge, so the edge goes
  on into it;
- **i**, at an inside corner: the next cell along is there but stands out of
  one of the edge's faces, so the edge ends against that cell's face. The end
  is closed: what the rounding left out, between its curve and the block's
  square corner, is filled flat at the end, facing back along the edge.

`edge_flat_cn` is a 2 m edge with a corner at -Y and carrying on at +Y.

Where two cells touch along an edge only, each has its own rounded edge, back
to back: a groove, which is fine.

### Cores

A cell of some kinds shows what it is through its faces:

- **Engine:** the `engine` core (the nozzle and what drives it) is seen
  through its open `exhaust` face.
- **Cannon:** the `cannon` core (the mount) is seen in the `port` face,
  turned the way the cannon fires. Its barrel is a piece of its own,
  `cannon_barrel`, that the game turns where the cannon points (`turret.gd`,
  up to 45 degrees off), about a pivot 0.4 m ahead of the cell's middle; the
  barrel is 0.6 m long, so straight ahead its mouth is at the muzzle, the
  middle of the face. Shells still leave from there wherever the barrel
  points. The port is open wide enough for the barrel turned all the way.
- **Tank:** no core; its `shell` faces are the curve of the tank.

Cells of other kinds are skin only.

### Fillers and noses

- **Inside-corner filler** (`inside_corner`): where a cell A has neighbours B
  and C on two sides at right angles, the cell beyond both (A+B+C) is empty,
  and the same third side of A, B and C is outer, B and C each have an edge
  ending closed (`i`) at A's corner, and their two roundings leave a small
  notch there. A filler closes it. Its frame: at A's corner, +X towards B,
  +Z towards C, +Y the outer third side (the same piece with X and Z swapped,
  as a corner). It stays within B's and C's blocks. None goes beside a nose,
  whose back makes its own edges. Where a third cell sits
  on A too, three edges end at that corner and no filler is made yet: a small
  gap stays there.
- **Nose** (`nose`): a cell with no inside (not walkable, no job, not a tank)
  whose front, left, right, top and bottom faces are all outer, and which has
  a cell behind it, is one rounded, tapering piece instead of its faces, edges
  and corners. Its frame: the cell's middle, -Z forward, +Y up. Its back meets
  the cell behind as that cell's own faces would: the full 2 m by 2.6 m, its
  four edges rounded and carrying on. It stays within its block, so shells
  hit the block as before. It is painted off-white all over, its underside
  too, so the light grey belly stops behind it. A cockpit cannot be a nose: its inside would show
  through the taper (a cockpit's own nose is for later).

### Rules

- **Models are looks only.** The blocks, legs and feet stay what collides and
  what shells hit; every piece stays within its cell's block (and a face
  within 0.05 m out of it, as today's panels), so nothing shows where it is
  not solid. A cannon's barrel may stand out of its block, as far as the
  muzzle (`cannons`).
- **Each piece's own frame,** for whoever makes the models; the game turns
  it into place (`pieces` in `core/ship_hull.gd`):
  - a face: its middle at the origin, out along -Z, up along +Y (for a top or
    bottom face, +Y is towards the ship's front). Its look, borders aside,
    must be the same left and right: the same model serves both sides of the
    ship, turned, not mirrored;
  - an edge: its middle at the origin, along Y, the two faces it joins out
    along +X and +Z. It must look the same with X and Z swapped;
  - a corner: at the origin, its three faces out along +X, +Y and +Z, the same
    with X and Z swapped;
  - a core: the cell's middle at the origin, facing the way the cell faces
    along -Z (an engine pushes that way, a cannon fires that way).
- **Rounding:** every edge and the borders it meets use the same radius (a
  value in the scripts, about 0.15 m), so pieces made apart meet exactly.
- **Materials by name:** the game sets three of the models' materials and
  keeps the others' colours (`exterior.gd`):
  - `hull`, the paint: off-white, but light warm grey on the cells that are
    machines (engine, thruster, cannon jobs, and tanks) and on every piece that faces
    down (bottom faces, bottom edges and corners), so a ship has a belly;
  - `glass`: dark glass (`#1c2530`) lit warm from inside, always;
  - `glow`, only in `exhaust` and `vent` faces: lit by how hard they work.
    Exhausts keep a tenth of their glow when the engines are off, so a parked
    ship still shows its back; thrusters go dark.
- **Colour:** the skin is the hull's colours from `art.md`, not the build
  screen's colours, which stay on the build screen.
- **If only part of the skin is there**, the game warns once, naming what is
  missing, and draws blocks.
- **Without models** (none made, or not imported yet), the game draws
  today's blocks and panels. With all the plain skin there (`side` and `cap`
  in all their borders, every edge, the corner) it draws pieces; a special
  face with no model of its own is a plain face with today's panel on it, and
  a core with no model is left out. An open face and its core (`exhaust` and
  `engine`, `port` and `cannon`) are drawn together or not at all, the face
  plain then: no hole into an empty cell, no barrel behind a wall. Each
  panel knows its wall (`window_walls`, `door_wall`, `exhaust_walls`,
  `thruster_walls`), so only those a model covers are left out.

### What is made

Each special face is the plain face of its borders with an opening set in
it, in off-white, light grey (`trim`), dark metal (`machinery`) and dark
glass (`glass`). The window, the windscreen and the door line up with the
inside's openings (`core/ship_layout.gd`).

| Model | What it shows |
|---|---|
| `window` | dark glass 8 cm in, in a grey frame, as the inside's window: 1.6 m wide, from 0.5 m below the cell's middle height to 1.0 m above |
| `windscreen` | the same opening in a dark frame, its glass leaning back: 6 cm in at the bottom, 30 cm at the top |
| `door` | a grey door split down the middle, 5 cm in, in a dark frame, 1.2 m wide, its top 0.9 m above the cell's middle height |
| `exhaust` | a round opening 1.6 m across, a dark collar, and the `glow` disc at the nozzle's throat, 1 m in, where the `engine` core narrows to |
| `engine` | the nozzle, a bell of dull dark metal (`nozzle`), from 1.52 m across at its mouth, just inside the exhaust, to 0.6 m at its throat, in the cell's middle |
| `port` | a dark ring 4 cm out round an opening 1.2 m across, and a well 0.5 m deep: a barrel turned 45 degrees clears it by about 10 cm |
| `cannon` | the mount only: a grey ball 0.3 m across the pivot, at the back of the port's well |
| `cannon_barrel` | a dark barrel from the pivot, its mouth 0.6 m ahead; its back stays in the ball however it turns |
| `inside_corner` | each of the two edges goes from fully rounded to sharp over its last 0.6 m, meeting the square corner: a clean V where they meet |
| `nose` | from the cell behind's rounded section, level, then tapering to a rounded tip low at the front, with a small grey cap |
| `vent` | as today's panel, 1.0 m by 0.78 m: three dark slats 0.1 m high, the `glow` behind them |
| `shell`, `shell_cap` | the tank's curve in a dark well within a flat rim: upright on the sides, a dome on top and below, light grey with dark bands |

- **The door's bottom** is a sill 6 cm above the face's lower border, not at
  the floor as inside: where nothing is below, the hull's rounded edge is there.
- **The barrel** reaches only the muzzle, the middle of the port's face, as
  the rules say; it shows in the port's well, but does not stand out of the
  hull. A barrel standing out would need the muzzle (`cannons` in
  `ship_hull.gd`) to move out with it.
- **The barrel is fixed**, straight ahead: it does not follow the turret's
  aim, up to 45 degrees off (`core/turret.gd`), so shells may leave at an
  angle to it. Following it needs a barrel of its own that the game turns,
  and a wider well or a shorter barrel: turned 45 degrees, today's would cut
  the well's side.
- Every special model stays within its block (a face 0.05 m out at most);
  `sheet.py` checks it.

### In code

- `core/ship_hull.gd` lists the pieces (`pieces`): each one's kind, model
  (with its borders or ends), cell, `Transform3D` in ship axes, wall, and for
  a face the plain model with the same borders. `skin_models()` names the 51
  plain skin models, `other_models()` the special faces', the cores' and the
  extras' (`EXTRAS`: `inside_corner`, `nose`, `cannon_barrel`).
  `tests/ship_hull_test.gd`: one cell has 6
  faces, 12 edges and 8 corners; two in a row 10, 16 and 8; no floor between
  decks; nothing at an L's inside corner; every piece on its block, facing
  out; windows, the door, exhausts and vents as many as today's panels;
  borders rounded exactly where there is no cell that way; edge ends at
  corners, carrying on and at inside corners; a port per cannon, shells on
  tanks; fillers at each inside corner, a nose only on a hull cell outer all
  round but behind, a barrel per cannon at its pivot.
- `godot/exterior.gd` places `godot/assets/models/ship/<name>.glb` for each
  piece when all the plain skin is there (`models`; `tests/exterior_test.gd` points it
  at stand-ins), the exhausts and vents glowing as before; a nose in place
  of its cell's skin, fillers, and barrels that `aim` turns each frame to
  where the turrets point (from `main.gd`). The extras are drawn only when
  their models are there.
- `art/blender/ship/skin.py` makes the 51 plain skin models in a background
  Blender (`blender --background --factory-startup --python
  art/blender/ship/skin.py`), into `godot/assets/models/ship/`. The radius,
  sizes and colour are numbers at its top.
- `art/blender/ship/special.py` makes the 128 special faces and the 2 cores
  the same way, with `skin.py`'s sizes, borders and radius, so that they meet
  the plain skin exactly; the openings' main sizes and the colours are
  named numbers in it, the small ones written where they are used. `art/blender/ship/sheet.py` checks that each keeps within its
  block, and renders one of each kind with the cores (`art/previews/special_*`).
- `art/blender/ship/preview.py` puts a design's hull together from them as
  the game does and renders it (`art/previews/`); the places come from the
  game, written by `godot/tools/hull_pieces.gd`. Both commands are at the
  top of `preview.py`.
- A `.glb` must be imported by Godot (opening the editor, or `--import`)
  before the game finds it: after making models, and once after cloning.
- Known: at an inside corner, the two closed edge ends leave a small notch
  where they meet; a filling piece there is for later.

### Later

- More variants chosen by neighbours: a fairing where an engine meets the
  hull, rounded inside corners.
- A filler where three cells meet at an inside corner (`inside_corner_3`).
- A cockpit's nose: a gentler rounding on the cockpit, with its inside's
  front wall and windscreen slanted to match.
- The barrel standing out of the port, and shells leaving from its mouth.
- Fewer models: a cap face is square, so some of its borders' variants are
  others turned; the game could turn them instead.
- Levels of detail, for a ship far away.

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
