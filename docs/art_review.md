# Art review: the hull's plain skin

Date: 2026-12-11. Against `docs/art.md` and `docs/systems/ship_builder.md`
("The outside from pieces"). Reviewed: the starter ship drawn from the 51 plain
skin models (`art/blender/ship/skin.py`), as the game puts them together.

## What was looked at

| Render | What it shows |
|---|---|
| `art/previews/starter_front.png`, `starter_back.png` | ahead-left and behind-right, from about 25 m |
| `art/previews/starter_close.png` | close up: the edges, and the notch at inside corners |
| `art/previews/review_starter_far30.png` | from 30 m (the distance `art.md` asks a part to read at), on a dark sky; the orange post is a 1.8 m person |
| `art/previews/review_starter_far150.png` | from 150 m, small: what another pilot sees first |
| `art/previews/review_starter_top.png` | straight down, no perspective: the outline |
| `art/previews/review_starter_side.png` | straight from the left, no perspective, with the person |

The special faces (window, door, windscreen, exhaust, port, vent, shell) and
the cores (engine, cannon) were not made yet when this was written: there were
no renders in the `ship-models` session's worktree or on its branch
(`claude/ship-special-models-a4fd9e`). What to check them for is at the end.

## What works

- **The pieces meet.** No gaps, no cracks, no lines in the shading where a
  face meets an edge or an edge meets a corner. The normals written by the
  script (each point's true normal, not the polygon's) do their job: joined
  cells read as one surface, not as boxes stacked. This is the hard part of
  auto-tiling, and it is right.
- **The rounding radius, 0.15 m, is the right size; keep it.** At 30 m on a
  1080p screen with a 70° field of view, one pixel is about 2 cm, so the
  rounding is about 7 pixels: it softens the outline without making the ship
  look inflated. It is also as big as it can safely be: a window is 1.6 m wide
  on a 2 m face (0.2 m spare each side) and its top is 0.3 m under the face's
  top (`ship_layout.gd`), so a radius above 0.2 m would cut into windows.
- **The off-white is the palette's** (`#e4e2dc`), and it reads clean and
  modern, as `art.md` asks.
- **Scale is honest.** Next to a 1.8 m person, a 2.6 m deck looks like a
  real deck, not a toy.
- **Triangles are cheap:** a face is 2, an edge 12 to 24, a corner about 66.
  A cell is far under its 2 000 budget, leaving room for the special faces.

## What doesn't

### 1. One colour everywhere: no colour blocks

`art.md` says a model reads "by its silhouette and colour blocks first". The
hull is a single off-white, so the only thing that reads is the outline. The
palette names three hull colours (off-white `#e4e2dc`, warm grey `#a9a7a1`,
machinery `#2e3033`) but says nothing about where each goes, so the skin used
only the first. From 30 m you cannot tell the cockpit from a tank, or a room
from an engine: "function first" is not met yet.

### 2. The starter ship's outline: a flat, symmetric, toothed slab

- **Flat:** one deck, 2.6 m high, 16 m wide and 14 m long. From the side
  (`review_starter_side.png`) it is a strip six times longer than high.
- **Wider than long, and nearly the same front and back.** From above
  (`review_starter_top.png`) it is a stepped cross; only the cannon cell
  sticking out at the front says which way it flies. From 150 m
  (`review_starter_far150.png`) it is a small white comb.
- **Teeth:** the thrusters at z = 1 and 3, with hull between them and gaps in
  front and behind, cut four deep V notches into each long side. In the
  three-quarter views they are the strongest shape on the ship, and they mean
  nothing.

This is the design's grid (`godot/data/ships/starter.json`), not the models.
The pieces show whatever is built; but the starter ship is the first ship
anyone sees, so it should follow `art.md`.

### 3. No light

"Light tells the story", says `art.md`, but nothing glows yet: no windows, no
exhaust (those faces are not made). On a dark sky the ship is lit by the sun
only, and in shadow it disappears. Light is what will tell front from back at
150 m, more than any shape.

### 4. The notch at inside corners

Where a cell stands out of the hull, the two rounded edges that meet at the
top (and bottom) of the inside corner each end with a flat closing cap. The
caps do not cover the small space where the two curves should cross, so a
dark hole about 0.15 m across shows (`starter_close.png`, at the top of each
inside corner). It is invisible past about 10 m, but players walk around the
ship on the landing pad, at 2 to 5 m: there it looks broken, and `art.md`
says "nothing broken".

### 5. Inside corners are razor sharp

Where the outline turns inwards (the V notches above), the two faces meet at a
sharp 90° crease from top to bottom. `art.md` says "nothing is razor sharp".
`ship_builder.md` lists rounded inside corners as later; that is fine, but it
is a known break of the rule, not a detail.

### 6. A painted surface marked a little metallic

`skin.py` gives the hull `Metallic` 0.1. Paint is not metal: in a physically
based renderer (Godot's standard material), metallic is 0 or 1, and values in
between only make the colour slightly dirtier. Metal variation belongs on the
machinery, not on painted panels.

## Changes, most important first

1. **Colour by function.** Keep the skin's shapes, and colour each piece by its
   cell's kind:
   - rooms, cockpit, airlock, plain hull: off-white `#e4e2dc`;
   - engine, thruster, cannon and tank cells: warm grey `#a9a7a1`;
   - every bottom face (`cap` pieces facing down) and the bottom edges: warm
     grey `#a9a7a1`, so the ship has a belly and a top even when it is flat;
   - nozzle insides, vents, barrels, the windscreen's frame: machinery
     `#2e3033`, `Metallic` 0.7, `Roughness` 0.4.

   No new models are needed: `exterior.gd` can give each placed piece a
   material by its cell's kind (`material_override` on the
   `MeshInstance3D`). Add the rule to `art.md` (see the last section).
2. **Light on.** Window glass glows warm `#ffd9a0` (emission energy about 1.5
   to 2 in Godot), always on; exhausts glow `#ffb060` at no less than 10 % at
   idle, so a parked ship still shows its back. This needs `ship_builder.md`'s
   "Glow" rule to include windows and the windscreen (today only `exhaust` and
   `vent` glow).
3. **A better starter ship** (the developer's call, as it is game design): aim
   for at least 1.5 times longer than wide, no more than two inside notches
   on each side, and one part taller than a deck. For example: thrusters next
   to each other at the wing roots (z = 2 and 3) instead of at z = 1 and 3,
   which removes the teeth; the tanks at x = -2 and 3, which makes it 12 m
   wide instead of 16; and one cell on a second deck above the cockpit or the
   first room, which gives a 5.2 m high spine and a clear front.
4. **Close the notch.** One new piece, `inside_corner`: where two closed edge
   ends meet, the part of the two quarter-cylinders (radius 0.15 m, the same 6
   steps) that each cap leaves out, so the curves meet in a clean 45° seam.
   About 2 × 6 × 6 triangles. The game places it where `pieces` already has
   two `i` ends at one point. (Cutting each `i` end at 45° instead of flat
   would also work, but then each edge piece needs to know its neighbour's
   edge, which the corner piece avoids.)
5. **Paint is not metal:** `Metallic` 0.0 on the hull in `skin.py`; keep
   `Roughness` 0.55.
6. **Bring the nose forward.** "A nose on a hull cell with outer faces on three
   sides" is on the later list; it is the cheapest way to tell front from back
   by shape. Make it with the special faces, not after.
7. **Round inside corners, later:** a concave fillet of the same 0.15 m radius
   on the vertical creases, and on the matching top and bottom.

Not to change: the radius (0.15 m; see "What works" for why it cannot grow
without narrowing windows), the six steps per quarter circle, the off-white.

## Where `art.md` is vague or contradicts itself

- **Which hull colour goes where is not said.** "Off-white panels, light warm
  grey, dark grey machinery" lists colours, not places. Add a rule like
  change 1 above.
- **Windows: "light tells the story" against the glow rule.** `art.md` gives
  windows a warm light colour; `ship_builder.md` lets only `exhaust` and
  `vent` faces glow. One of them should change (change 2 suggests the
  builder's rule).
- **No colour for glass.** Windows and the windscreen need one, by day, when
  their light is weak. Suggested: `#1c2530` (dark blue-grey),
  `Roughness` 0.1.
- **"Read from 30 m away" has no screen.** Say at what screen and field of
  view (for example 1080p, 70°: then 1 pixel is about 2 cm at 30 m, and a
  detail under about 0.2 m, 10 pixels, is too fussy).
- **"About 15 cm" should be exact**, and say where the number lives (`RADIUS`
  in `skin.py`): pieces made apart only meet if they use the very same value.
  Also say why it cannot grow: the window's 0.2 m of wall each side.
- **"Round or bevel"**: say which for the hull (rounded, as made) and leave
  bevels to small parts, or the special faces may come back bevelled.
- **"Nothing is razor sharp"** is broken today by inside corners, which are
  sharp by design until later. Say that the rule is for outside edges until
  then.
- **The player's ship and faction colours:** the ship is "neutral and clean",
  but may it carry the player's faction colour on its tenth of the surface?
  Not said.
- **Doors are orange in Hamlet's row** ("doors, trim"): does that mean every
  door, a ship's included, or Hamlet's doors? Say Hamlet's.
- **Decals carry most of the detail**, but nothing plans how decals get onto
  ship pieces (the builder has no place for them). Until then, the hull's
  detail is the colour blocks, which is one more reason for change 1.
- **"Metal variation"** in the style section, with no numbers: say painted
  panels are `Metallic` 0, bare machinery 0.6 to 0.8.

## What the special faces and cores will be checked for

When the `ship-models` session's renders are there, each piece is checked for:

- **Fit:** within its block, no more than 0.05 m out (a cannon's barrel up to
  its muzzle); the same left and right (turned, not mirrored); borders
  stopping at exactly 0.15 m where rounded and running to the block's border
  where flat, so it meets the plain faces and edges with no step or seam in
  the shading (the normals as `skin.py` writes them).
- **Read from 30 m:** each kind told apart by shape and colour, details no
  smaller than about 0.2 m. The exhaust nozzle at least 1.6 m across, open
  and dark inside; vent slats at least 0.1 m wide; the port's opening clearly
  larger than the barrel.
- **Light:** only surfaces in a material called `glow` light up; exhaust
  `#ffb060`, vents `#99bfff`, windows `#ffd9a0`; nothing else glows.
- **Colour:** only palette colours; glass dark (see above); painted parts
  `Metallic` 0, machinery 0.6 to 0.8; no faction colour on the player's
  ship's pieces.
- **Openings:** a window 1.6 m wide from 0.8 to 2.3 m above the floor, set in
  by 0.05 to 0.1 m so it casts a shadow line; the door 1.2 m by 2.2 m;
  frames rounded or bevelled by 2 to 5 cm.
- **Function first:** the engine's core reads as a nozzle through its open
  face, the cannon's as a barrel on a mount; the tank's shell as a curve
  (a cylinder inscribed in the block), meeting its neighbours' flat borders.
- **Budget:** a cell's pieces under 2 000 triangles together.

## How the extra views were made

`review_starter_*.png` come from a short script that reuses `preview.py`'s
`build()` and adds the cameras above and the person; it is not in the
repository (only this file and the renders were to change). It is kept in the
sessions' shared notes as `views.py`; if these views are wanted every time,
they belong in `preview.py`.
