# Art direction

Status: agreed in outline; details below will grow with the first models.

What the game looks like, and the rules for anyone making a model, a texture or
a colour for it. Systems have their design in `docs/systems/`; this file is the
look of all of them.

## The world it shows

**A near future where space travel works well, but most people never leave
their world.** Ships are uncommon and worth looking at; a landing pad is the
busiest spot of a town; a station is where the few who travel meet. The player
is one of those few.

**Each world, system and faction has its own culture, and it shows**: in its
buildings, colours, clothes and the shapes of what it makes. Two places should
never be mistaken for each other.

### Inspirations

The game draws on the mood of three kinds of science fiction, to make
something of its own:

- **Grounded, built by engineers:** believable ships and stations whose parts
  have a purpose, as in Starfield.
- **Clean, hopeful, distinct cultures:** bright modern spaces and peoples you
  tell apart at a glance, as in Mass Effect.
- **Maybe, in places, a used and patched frontier**, as in Star Wars.

Inspiration is a mood, never a copy: no shapes, logos, ships, characters,
palettes or names taken from these or any other game or film.

## The feel, for now

**Modern and clean.** Built places are recent, kept up, made of manufactured
panels, glass and painted metal, with crisp lines and good light. Wear is
slight: scuffs where hands and boots go, nothing broken.

Each place will get its own feel later; until then, the places we have keep
the outlines below, made modern.

- **Function first.** A shape says what it does: a tank is round because it
  holds pressure, an engine is open at the back, a cannon has a barrel. If a
  part cannot be read from 30 m away, it is too fussy.
- **Light tells the story.** Space is dark and the sun is hard; windows, signs,
  exhaust and the pad's lamps light the scene.

## Style

**Stylised realism, flat colours.** Real proportions and scale, simple forms,
flat colours with a little roughness and metal variation, no photo textures. A
model reads by its silhouette and colour blocks first, its details second.

- Round or bevel hard edges; nothing is razor sharp. Small parts by 2 to
  5 cm; a ship's hull, where cells meet the outside, by about 15 cm
  (`ship_builder.md`).
- Panel lines and small details only where they help read size; a 2 m cell
  has at most a few.
- Decals (numbers, stripes, faction marks, signs) carry most of the detail.

## Colour

Faction colours come from `godot/data/factions.json` and stay the source:

| Who | Colour | Used for |
|---|---|---|
| Hamlet | `#e8800d` warm orange | doors, trim, the pad's lamps, clothes |
| Lantern Authority | `#2f6fd6` blue | station stripes, uniforms, signs |
| Cistern | `#1f8a8c` teal | doors, trim, the pad's ring, clothes |
| Firn | `#f0c419` yellow | doors, trim, the pad's ring, clothes |
| Bobbin | `#8e5bd0` violet | doors, stripes, bands on suits, clothes |
| Raiders | `#b3261e` red | marks of paint on their hulls |

Around them, a clean, light base so the faction colours stand out:

- **Ships and stations:** off-white panels (`#e4e2dc`), light warm grey
  (`#a9a7a1`), dark grey machinery (`#2e3033`), dark glass (`#1c2530`). A
  faction colour on at most a tenth of the surface. On a ship: off-white on
  rooms, cockpit, airlock and plain hull; light warm grey on machines'
  cells (engines, thrusters, cannons, tanks) and on everything facing down;
  machinery inside openings (nozzles, barrels, vents, frames). Windows are
  lit warm from inside, always.
- **Hamlet:** pale walls (`#e6e0d4`), dark metal roofs (`#3a3d42`, `#4a4f55`, `#3e4a46`), wood accents
  (`#8a6a4a`), green (`#215a2b`) where planted. Concrete bases and steps
  (`#9a968e`), light concrete pavements and square (`#b5b1a8`), a dark grey
  pad (`#5a5c61`) with markings (`#e4e2dc`) and a ring in the town's colour.
- **Sealed outposts:** soil in the ground's own colour, off-white shells
  (`#e4e2dc`), grey ribs, printed walls in concrete, greenhouse glass lit pale
  green (`#c4e09a`), doors and stripes in the faction's colour. Suits are
  off-white with a band of it, the visor dark gold (`#3a2c12`).
- **Freight:** containers in muted colours (`#a9a7a1`, `#4a5f73`, `#e4e2dc`,
  `#7d3b2e`, `#4a4f55`, `#3e5a4c`) and the town's orange.
- **Light:** exhaust orange-white (`#ffb060`, also the pad's lights),
  thrusters cold blue (`#99bfff`), windows and street lamps warm (`#ffd9a0`),
  warning lights on masts and tall tanks red (`#ff3b2a`).

The build screen's cell colours (`cell_colors.gd`) are a tool, not the art:
they can stay bright there.

## Places and factions, for now

Working names and outlines, kept until each place is designed properly.

- **Hamlet (Cradle):** a small modern town on a quiet world. Low prefab
  houses of pale panels with dark roofs and large windows, a clean landing
  pad with lamp posts as its centre, planted trees. Warm orange on doors and
  trim.
- **Lantern Authority (Lantern Station, above Ember):** orderly and modular.
  Repeated rectangles, rows of identical windows, blue stripes, signs and
  numbers everywhere. Built to a standard.
- **Raiders:** the one exception to clean: asymmetric, parts from different
  ships, plates over old damage, red marks on top, weapons too big for the
  hull.
- **The player's ship:** neutral and clean, made of the builder's cells, so it
  looks like whatever the player builds.

## Ship cells: a look from their neighbours

A cell looks different by what is next to it, as tiles do in 2D games that pick
a tile from their neighbours (auto-tiling). The ship's outside is made of
pieces, not of one model per cell:

- **A face for each outer face only:** a face against another cell has none,
  so cells joined together read as one hull, not as boxes stacked. A face
  shows what its cell is: the cockpit's windscreen, an engine's open nozzle,
  a cannon's port, a tank's curved shell, windows, the door, vents.
- **Edges and corners** where two or three outer faces meet are rounded, so
  the outline of the whole ship is smooth; a face is shaped by which of its
  borders meet an edge.
- **Cores** inside the engine and the cannon, seen through their open faces:
  the nozzle's insides, the barrel.

The game chooses the pieces from the design's grid when it draws the outside
(`exterior.gd`); the boxes for collisions stay as they are (`ship_hull.gd`).
How, and every piece's frame and name, is in `ship_builder.md` ("The outside
from pieces"). Later: a nose on a hull cell with outer faces on three sides,
fairings, rounded inside corners.

## Town buildings: a kit, not a model each

A town's buildings vary in size, so they are put together from pieces, as the
ship is (`towns.md`, "Drawing"): a box for the walls in the building's colour,
and on it windows, doors, shutters, signs and balconies at their real size,
spaced a bay apart and a storey up; bands, shop fronts and awnings stretched
along their length only; roofs scaled so their slopes stay right. Each kind
has its own pieces, so it reads from 30 m: a house its orange door and
one-way roof, flats their rows of windows and balconies, a shop its glass front and
awnings, a hangar its barrel roof and big door, the control tower its glass
cab over a slimmer shaft. Glass is dark and lit warm from inside, always.

Buildings are of a near future: prefab panels with their joints showing,
low metal roofs (one way on houses and bars, a low gable on the hall and
farms; none pitched steeply), solar panels on roofs, plant on flat ones,
windows set back in deep surrounds.

Buildings suit their climate, whatever their town's colours (`towns.md`,
"Climates"). Where it is hot and dry: thick, plain walls that lean out at the
foot, flat pale roofs with a rounded edge, small deep windows under wooden
slats, lattices, solar panels to sit under, water tanks on roofs, and cloth
sails that shade the streets. Where it is cold and snowy: steep roofs under
snow, raised floors, small windows in wide pale surrounds, heat units and
flues, drifts along the walls, and houses painted in strong colours (Firn's
red, blue, green and ochre are its own, `towns.json`).

Buildings meet the ground as real ones do: the ground floor on a concrete
base, steps up to the door, pavements between them and the street, lamps
along it. Kinds whose doors let vehicles in stand on the ground.

What a town runs on is seen too, in fenced yards at its edge (`towns.md`,
"Services"): a reactor, water and fuel tanks, freight under a crane, a mast.
They are pale and clean, as ships are, with a ring in the town's colour; what
stands high carries a red light. Each has its own outline, so that it reads
from the air. Cables and pipes run underground.

## People

**Basic for now.** One simple body with a head, a torso, arms and legs,
standing and walking. Clothes are coloured by faction and outfit
(`outfits.json`); no faces to speak of. Better people come later.

## Scale (all in metres)

Everything is built at its real size, in metres, as the game is
(`CLAUDE.md`).

- A person is 1.8 m tall. Doors are 1.2 m wide and 2.2 m high, windows 1.6 m
  wide from 0.8 to 2.3 m above the floor (`ship_builder.md`).
- A ship cell is 2 m wide, 2.6 m high and 2 m long; walls, floors and ceilings
  are 0.2 m thick; a deck has 2.4 m of headroom.
- Hamlet: a town of about 360 buildings and a landing pad of 30 m radius
  within 800 m (`towns.md`). A house is 7 to 10 m across, a door 1.2 m by
  2.1 m.

## Rules for models

- **What they replace.** Models are looks only. The game's rules keep their
  boxes (`core/`): collisions, what shells hit, where people stand. A model
  must fit its box: no part may stick out where something would pass through
  it, apart from small details allowed for each kind (a ship's face 0.05 m
  out, a cannon's barrel to its muzzle: `ship_builder.md`). A town's
  building: 0.15 m all round (sills, frames, corner posts, its base); at its
  front, awnings and canopies up to 1.1 m out over the door's height, steps
  up to its door up to 1.1 m out at its foot, balconies 0.34 m, signs 0.34 m; above it, the control tower's mast and a stair house
  on a flat roof, panels and plant (up to 2.1 m over it); solar panels and
  seams a few cm proud of a pitched roof.
- **Format:** glTF binary (`.glb`), in metres, +Y up, facing -Z (Godot's
  forward). The origin is where the game places it: a ship piece's own point
  (`ship_builder.md`), a house's floor centre, a person's feet. A town's
  pieces face +Z, as a building's front does in the town plan: a piece on a
  wall has its origin on the wall's face at its bottom middle, a piece on a
  building at the middle of its walls' top (`art/blender/town/kit.py`).
- **Where:** sources in `art/` (Blender scripts and `.blend` files), exported
  models in `godot/assets/models/<kind>/`, a preview picture of each in
  `art/previews/`.
- **Budget:** a ship cell's pieces up to 2 000 triangles together, a house
  3 000 (about 600 from the town's kit; a large block of flats about 5 500),
  a person 2 000, a station module 10 000.
- **Materials:** Godot standard materials, mostly colour, roughness and
  metallic per part. Textures only for decals, at most 1024 px.
- **Names:** one word per part, lowercase with underscores, as the game's data
  (`engine`, `pad_lamp`).
- **Made by script:** a Blender Python script per model or family, kept in
  `art/blender/`, so a model can be made again after a change of rule.

## First models

In the order they would change the game's look most:

1. **Ship cells:** the cores, face panels, edges and corners, with the game's
   choice of pieces by neighbours.
2. **Hamlet:** every kind of building, from a kit (done); the landing pad and
   its lamps, a tree.
3. **People:** the basic body, in clothes colours.
4. **Lantern Station:** a hub and modules.
5. **A raider ship.**

## Open questions

- Each world and system's own culture, as places are designed.
- Whether the raiders' patched look stays, or they get a culture of their own.
