# Ship builder

Built one step at a time. So far, with no screen yet: ship designs, their rules
and figures, and the inside a design gives. The ship's cabin in the game is the
starter's inside (`interior.md`); its outside and flight figures are not from the
design yet.

## Cells

- A design is a set of cells on a grid, each 2 m wide, 2.6 m high and 2 m long:
  room for a person. Cell (i, j, k) has its middle at (2i, 2.6j, 2k) m, in ship
  axes (+X right, +Y up, -Z forward).
- One deck for now: every cell at j = 0. Cells keep a height so that decks can
  come later without redoing designs.
- Each cell is of one kind (`data/ship_cells.json`): a mass, whether one can walk
  in it, a job, and a thrust.
  - Walkable: cockpit (with the seat), room, airlock (the way out).
  - Solid: engine (pushes forwards), thruster (turns the ship, and pushes up,
    down and sideways), cannon, tank, hull.
- Each cell faces one of the four ways on the deck, forwards if not given. An
  engine pushes the way it faces and blows the other; a cannon will fire the way
  it faces. Only engines facing forwards count for now, and the cockpit must
  face forwards.
- Windows go in the outer walls of walkable cells, not yet in floors or ceilings.
- The airlock has one door, in one of its walls on the deck.

## Rules

A design can be built only if:

- it is in one piece;
- it has one cockpit facing forwards, one airlock, an engine facing forwards and a
  thruster, and its engines and thrusters push;
- every walkable cell can be walked to from the cockpit;
- nothing is anywhere in front of the cockpit, and its front has a window;
- the airlock's door is in one of its walls on the deck, opens outside and is not
  a window too;
- nothing is anywhere in an engine's exhaust, even one that does not face
  forwards (it may still cross the place outside the door);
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
  turning, as for the ship flown so far.
- Each thruster counts fully for every way of turning; which thrusters would
  fire for which turn is left aside, and nothing off centre makes the ship spin.

The starter design (`data/ships/starter.json`) is the ship flown so far written
as cells: 20.4 t, 24.5 m/s^2, 14.7 m/s^2 upwards, turning 2.45, 2.45 and 3.96
rad/s^2 (pitch, yaw, roll). Yaw is half as fast again as the 1.6 flown now:
its thrusters are as far from the yaw axis as from the pitch axis.

## The inside (`core/ship_layout.gd`)

A design that can be built gives its inside as plain boxes and points, for a
scene to build:

- Positions are in ship axes with the centre of mass at the origin, since the
  ship turns about it. On one deck the floor is 1.3 m below the middle and the
  ceiling 1.3 m above, as in the cabin so far.
- Each walkable cell has a floor and a ceiling. A wall stands wherever a
  walkable cell meets anything else; walls, floors and ceilings are 0.2 m thick,
  outside the walkable space. A wall is a slab longer at an end with nothing
  walkable beside it, to close the outside corner.
- Walkable cells side by side are one open space: no inner walls or doors yet.
- A window is an opening 1.6 m wide, from 0.8 to 2.3 m above the floor. The door
  is 1.2 m wide and 2.2 m high. Walls are given whole too: windows are glazed and
  the door is closed, so nothing passes through.
- The seat is 1.4 m behind the cockpit's front wall, facing forwards. One comes
  in 0.7 m inside the door, and steps out 1.5 m outside it.
- A lamp hangs in the cockpit and in every other walkable cell from it.
- `keep_inside()` brings a point back to where something of a given size can
  be: off the walls and inside corners, between floor and ceiling, and out of
  solid cells. Its radius must be under half a cell (1 m), and can differ along
  x and z, as for a tipped crate.
- The seat and the console 1.1 m in front of it are solid boxes. `free_spot()`
  finds the nearest place to stand that is inside and clear of them.
- One starts on the floor midway between the seat and the door, or the nearest
  free spot to it; the loose objects start near there.
- The walls for collisions are merged where they line up, within rounding: the
  starter's, a plain 4 m by 10 m box, are one a side.

In the starter the door is on the left at the back, as the engines are behind
the airlock: one now steps out beside the ship rather than behind it.

## In code

- `core/cell_kind.gd`, `core/cell_kind_list.gd`: the kinds of cell.
- `core/ship_design.gd`: a design, its rules (`problems()`) and its figures
  (`fill()` sets them in `ShipLimits`).
- `core/ship_layout.gd`: the inside of a design.
- `godot/interior.gd`: builds that inside in the game; `godot/ship_node.gd`
  loads the design.

## Next

3. A build screen.
4. The outside and flight from a design; hits on its real shape.
