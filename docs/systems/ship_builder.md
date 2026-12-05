# Ship builder

Built one step at a time. Step 1: ship designs and their rules, in `core/`, with
no screen yet. The ship flown in the game is not built from one yet.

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
- Windows go in the outer walls of walkable cells, on any side. The walls,
  floors and ceilings will come from the cells (step 2), so they are not stored.

## Rules

A design can be built only if:

- it is in one piece;
- it has one cockpit, one airlock, at least one engine and one thruster, and
  engines and thrusters that push;
- every walkable cell can be walked to from the cockpit;
- nothing is anywhere in front of the cockpit, and its front has a window;
- the airlock has an outside wall beside it on the deck, to go out by;
- nothing is anywhere behind an engine, in its exhaust;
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

## Not yet

- The airlock's door is not chosen: any outside wall beside it will do.
- Cells do not face any way: engines push forwards, the cannon fires forwards
  and the seat looks forwards, wherever they are.
- Walkable cells side by side are one open space: no inner walls or doors.

## In code

- `core/cell_kind.gd`, `core/cell_kind_list.gd`: the kinds of cell.
- `core/ship_design.gd`: a design, its rules (`problems()`) and its figures
  (`fill()` sets them in `ShipLimits`).

## Next

2. Walk inside a design: its interior made from its cells.
3. A build screen.
4. The outside and flight from a design; hits on its real shape.
