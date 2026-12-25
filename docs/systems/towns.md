# Towns from a formula

Status: built. Hamlet, on Cradle, is the first town made this way, and
Cistern, in Cradle's desert, and Firn, in its snow, came after (`places.md`). Being made more realistic and futuristic, step by step
("Realistic and futuristic", below): steps 1 to 4 built.

## The idea

A town is a formula, as people are (`population.md`). A short description and
the game's seed give the same streets, buildings and trees every time, so
nothing is stored. The town and its people come from one formula: its homes
say how many live there, and its workplaces what jobs there are.

A place describes its town in `places_full.json`:

```json
"town": {"people": 2000, "purpose": "spaceport", "culture": "hamlet"}
```

Cistern is a spaceport too, of 600 people, with its own culture: sand-coloured
walls, pale roofs, a teal trim, and streets that bend more. Its site was chosen
where the formula makes flat desert (within 1.1 km, at most 14 m above
or below its centre), so the place follows the biome, not the other way round.
Firn is a mining town of 400, in strong colours that can be found in a storm,
with a yellow trim, on snow level to 16 m within 500 m of its centre.

- `people`: how many should live there. The town grows ring by ring until its
  homes have beds for them, then stops, so it has a few more beds. Its people
  are as many as its beds, or as its jobs if there are more (some live
  outside it).
- `purpose`: what the town is for. It says its landmark, the buildings it
  needs, which kinds are common in each district, and its services
  (`spaceport`, `farming`, `mining`).
- `culture`: its look and its layout: colours, how far apart its ring streets
  are, how much its streets bend, how many trees.

What these mean is data, in `data/towns.json` (`core/town_rules.gd`, checked
when loaded): building kinds, purposes, services, cultures, and climates
("Climates" below). A new kind,
purpose or culture needs no code. A new service needs code only for what
stands in its yard (`service_looks.gd`).

## The rules, from the centre out (`core/town_plan.gd`)

1. **The heart.** The pad is at the centre, with a square around it. The
   purpose's landmark (the control tower for a spaceport) stands on the
   square, facing the pad.
2. **Main streets** (12 m wide) run out from the square: 4 to 8, more for more
   people. They are spread round, with some freedom, and turn a little from
   one ring to the next: up to 0.25 rad times the culture's `bend` (0.3 for
   Hamlet, so about 0.075 rad).
3. **Ring streets** (8 m) cross them, about a block apart (the culture's
   `block`, 60 m for Hamlet; 70% of that in the core). Each waves in and out a
   little: up to 35% of a block times `bend` (about 10% for Hamlet).
4. **Lanes** (6 m) cross each block between main streets, about a block apart
   (half that in the core).
5. **Districts, by ring.** The core is the first ring, plus one for every
   2,500 people. Then a mix of homes and workplaces, as many rings as the
   core. Then homes. Each district picks kinds by the purpose's weights.
   Hamlet has one ring of core and one of mix.
6. **What the town needs.** The purpose's `needs` (a spaceport's town hall,
   clinic, market and bar) are built first in the core, one of each, whatever
   the weights. A needed kind that does not fit a plot gives way there, once.
7. **Plots** follow each street, on both sides, a gap of 3 to 8 m apart. Each
   building faces its street, set back 2 m from its edge, its door in the
   middle of its front. Buildings never overlap, nor touch a street, with 1 m
   to spare. All of a block's streets are laid before its plots, so no
   building stands where a street comes later.
8. **Height.** Each kind has a height range. Buildings get lower further out:
   at the edge of the place, the highest they may be is 30% of the way up the
   range.
9. **Parks.** Past the core, one arc of a block in ten is a park, with trees
   in loose rows instead of buildings.
10. **Where it stops.** Arcs are filled in an order from the formula, so the
   last ring of homes is only partly built. Its streets with nothing along
   them are taken away.
11. **The edge.** The trade (hangars and warehouses for a spaceport, farms for
   farming) lines the main streets out of town, 1.5 blocks beyond the last
   ring. Kinds with beds are built there only while beds are still short.
12. **Trees** stand round the square, along the main streets, behind half the
   houses, and in groves beyond the town, never on a street or a building.
   They follow the ground's biome (`biomes.md`, step 4): each is one of the
   kinds of tree that grow there, chosen as often as it grows there, as tall
   as that kind grows. The culture's number is scaled by how green the biome
   is, √(its trees a hectare / 50), at most 1 (the square's ring and parks are
   thinned by as much): a forest town has all of them,
   Hamlet in grassland (broadleaf, 4 a hectare) over a quarter, a town on snow or rock
   none. On a planet without biomes they are broadleaf, as before.
13. **The square** is paved, from the pad to the ring street round it
   (`square`, that street's middle, 51.8 m from the centre in Hamlet).
14. **Pavements** (`pavements`) line both sides of the town's streets, 2 m
   wide: from the street's edge to the buildings' fronts, which stand that far
   back. The roads out to the trade at the edge have none. Each is cut where
   its middle line comes within half a pavement of another street's edge, then
   lengthened back by as much (less where the streets meet slantwise, so as
   not to reach onto it): at a junction it ends at the other street's edge,
   and the corner is paved by both. Where a street bends, the pavement round
   the outside of the bend is lengthened to meet the next piece's. A ring
   street is made of straight pieces, inside its curve, so its pavement on
   the outside is widened by as much as the curve bulges out from the piece
   (its length² / 8 x its distance from the centre), to still reach the
   buildings along the curve.
15. **Street lamps** (`lamps`) stand along every street, about 30 m apart,
   on its two sides in turn: on the pavement 0.5 m from the edge, or 1 m
   beside a road out of town. Only where there is pavement (not across a
   junction), and clear of buildings and other streets (0.5 m), of the
   1.2 m in front of a building's front where its steps are, of trees
   (2.5 m) and of each other (12 m, where streets meet). Each faces its street:
   its arm reaches out over it.
16. **Services** (`yards`, "Services" below): each in a yard along one road
   out of town, lengthened for them.
17. **Round the pad** (`blast_walls`): low walls, 1.2 m high, 3 m from the
   pad's edge, in lengths of 3 m, to shield the town from a ship's exhaust.
   They leave a way through at every main street, 1 m wider than it on each
   side, and at the landmark. A pad under 15 m in radius has none: they
   would be where people stand.
18. **The fuel point** (`fuel_point`), if the town has a fuel depot and its
   pad is 15 m in radius or more: inside the walls, beside the way to the main street the depot is on. The pipe between
   them runs under that street, so it crosses none in the open.
19. **Cabinets** (`cabinets`) for the cables, all of which run underground: one
   on each main street between two ring streets, just off the pavement in the
   first gap between buildings, if there is one.

20. **Shade sails** (`sails`), in a climate that has them: over the town's
   narrower streets (not the main ones, nor the one round the square), 6 m
   long, 7 m apart, three in a row and then as much open street. Each goes from
   pavement to pavement, its four posts 0.5 m from the street's edge, clear of
   lamps, trees, buildings, their steps and people by their doors, other
   streets and each other. Cistern has 33.

Rules 13 to 20 take no number from the formula, so adding them moved nothing
else in the town. (A tree standing where a yard comes is left out.)

## Climates

How a town is built follows its ground's biome, whatever its culture, so any
town put there later is built for it without being told. `towns.json`:

```json
"hot_dry": {"biomes": ["desert", "savanna", "canyon_rock"],
  "flat": ["house", "bar", "hall", "farm"], "units": {"water": 3}, "sails": true}
```

- `biomes`: where. A biome is in one climate at most. In none (grassland,
  forest...) towns are built as the rest of this file says, as Hamlet is.
- `flat`: kinds with pitched roofs elsewhere that have flat ones here. Their
  walls are 0.8 m higher, for the low wall round the roof.
- `units`: services with so many times the units. Cistern has three water tanks.
- `sails`: shade sails over the streets (rule 20).
- `pitched`: kinds with flat roofs elsewhere that have pitched ones here; their
  walls are 0.8 m lower, as there is no low wall.
- `raised`: kinds whose ground floor is so much higher, and their walls with it.

Streets, buildings and people come out the same in any climate: it takes no
number from the formula. Only the road to the yards is as long as they need.

What its buildings are made of is `CLIMATES` in `town_looks.gd`: pieces that
stand in for others, parts left out, and what changes for a kind. For
**hot, dry** places (`art/previews/town_hot_dry.png`):

- thick walls: corners that lean out towards their foot, a rounded low wall
  round the roof, a deep frame round the door, all in the walls' own colour;
  no bands nor panel joints;
- small windows, deep in the wall, under wooden slats above head height; a
  hall's are tall slits; flats have wooden lattices in place of balconies;
- on flat roofs, a water tank, and on houses and bars solar panels on posts,
  to sit under in the shade;
- hangars, warehouses and workshops stay as they are, hangars with their
  barrel roofs.

For **cold, snowy** places, `snow` and `tundra`
(`art/previews/town_cold_snowy.png`):

- steep roofs, about 36°, on every kind people live in or visit but the
  market, with snow on them that has slid off along the eaves, and lies in
  drifts along the walls below, away from the door in the gable's end;
  windows in the attics of houses, flats and the hall;
- floors 0.75 m up (0.45 to 0.5 m for shops, bars and the market), on steeper
  steps; a little roof over the doors of houses;
- small windows in wide pale surrounds; tall slits for the hall; no awnings,
  balconies nor solar panels;
- a heat unit on the back wall, 2.25 m up, where there is room between two
  windows, and a flue on the roof;
- snow on flat roofs and their low walls, and over the middle of hangars' roofs;
- twice the reactors, for heating.

The snow is there all year: it does not follow the weather.

## Services

What a town runs on, sized by its people. `towns.json` gives each service's
yard, and each purpose lists its own, the most important first:

```json
"water": {"ends": 2, "unit": 12, "depth": 14, "people": 2000, "most": 6}
```

One unit (a tank, a reactor...) serves `people`; a town has as many as it
needs, at most `most`. The yard is `ends` + `unit` x units metres along the
road, and `depth` away from it. The sizes are estimates, not measured from
real towns: about 1 kW and 150 litres of water a day for each person.

| Service | Yard for 2,000 people | One unit serves | What stands there |
|---|---|---|---|
| power | 26 x 20 m | 2,500 | a reactor of about 2 MW under a dome, with its cooling fins and three containers of batteries; a transformer |
| water | 14 x 14 m | 2,000 | a raised tank of 300 m³, 18 m high, about a day's water |
| fuel | 30 x 22 m | 1,000 | a tank 9 m across, all of them inside a low wall that would hold a leak; pumps |
| cargo | 40 x 26 m | 1,000 | a bay of ten containers; a crane on rails over them all, a hut |
| mast | 12 x 12 m | any town | a mast 40 m high with red lights, a hut |

- **Which road**: the one out of town whose trade covers the most ground (its
  hangars and warehouses). It is lengthened past the trade by as much as the
  yards need: 70 m in Hamlet, whose yards reach 438 m from the centre.
- **Where**: on both sides of it, 2 m from its edge, 4 m apart, each in turn
  on the side with less in it so far. Each has a fence round it and a gate,
  5 m wide, open onto the road; no lamp stands before a gate.
- **No room**: the most important are placed first. At the first that would
  reach past the place's radius, or onto something else, it and the rest are
  left out: a narrow place keeps its power and water and loses the rest. A
  town that fills its place, with no road out, has none.
- A farming town has no fuel depot, so no fuel point at its pad.
- **Looks only, for now**: no one works there, and nothing is bought, used or
  broken. Jobs there would change which people hold the town's other jobs.

The plan is made in one order. Each number it takes from the formula is the
next one counted from the seed and the place's id (`Seeded.step`), so the
same inputs always give the same town. Another place id gives another town
from the same description.

### Finding what is near

Each building and street piece is entered in a grid of 40 m cells. To know if
a new building fits, the plan looks only at the cells it covers, so a town of
a thousand buildings costs no more per building than one of ten.

Two shapes are tested:
- **Building against building:** the separating axis test. Two turned
  rectangles are apart if, along one of their four edge directions, their
  shadows do not overlap.
- **Building against street:** the street's line is clipped against the
  building's rectangle grown by half the street's width.

### Cost

About 130 ms for Hamlet's 2,000 people (361 buildings, 207 street pieces, 323
trees, 444 pavements, 202 lamps), once when the game loads: pavements take
about 37 ms of it, lamps 22 ms. Cistern and Firn take about 60 ms each; shade
sails would take about 18 ms in a desert town as large as Hamlet.
`town_test.gd` fails above 200 ms.

## Building kinds

| Kind | Size (m) | Homes or jobs | Visit |
|---|---|---|---|
| house | 7–10 wide, 3–5 high, pitched roof | 2–6 beds | |
| flats | 14–22 wide, 9–16 high | 16–36 beds | |
| shop | 8–12 | 2 shopkeepers | Shop |
| bar | 10–14, pitched | barkeeper, cook | Bar |
| market | 20–26 | 4 traders | Market |
| clinic | 12–16 | doctor, 2 nurses | Clinic |
| hall | 16–20, 8–11 high, pitched | 3 clerks | Town hall |
| workshop | 10–16 | 2 mechanics | |
| warehouse | 20–30 | 3 loaders | |
| hangar | 24–30, 10–13 high, pitched | 3 mechanics | |
| farm | 9–13, pitched | 2 farmers | |
| tower | 8–9 wide, 26–32 high | 2 controllers | Control tower |

## People and jobs

- The town's beds give its people's `count`. The place's `people` part gives no
  count when it has a town.
- Jobs: those in `people` first, which work on the pad (Hamlet's pad warden,
  gunners and pilot, still persons 0 to 3), then the town's, by kind, in the
  order buildings were placed from the centre out. A job may not be in both:
  such a place is refused.
- A place too small for its town's square, landmark and first block is
  refused, with the least radius it needs (`TownPlan.least_radius`).
- The k-th holder of a job works in the k-th place that job was given out
  (`TownPlan.workplace`, `Place.workplace_of`). Two shopkeepers of a shop are
  numbered one after the other.
- **Who is shown** (`Place.show_people`, at most 12): those on the pad, then
  up to four the player would look for (`population.md`), then, in turn, someone who works in the town and anyone. Workers stand by their
  door; others by a home. Only those within 150 m of the centre are taken, so
  the player who lands sees them; one looked for who lives further off waits by
  the door of a place to visit near the pad.

## Places to visit

Kinds with `visit` are places to visit: a sign in the culture's trim colour
hangs over their door. On foot, the help line names the nearest one, how far,
and which way: "Nearest place to visit: Bar, 40 m to your left". At its door,
"Here: Bar". Nothing can be done inside yet.

## Drawing (`village_view.gd`, `town_looks.gd`, `service_looks.gd`, `village_solid.gd`)

Buildings are put together from a kit of models (`assets/models/town/`, made
by `art/blender/town/kit.py`), so that they read by kind from 30 m. A
building's size varies, so no model is a whole building
(`town_looks.gd` says which piece goes where):

- **Walls**: one box scaled to the building, in its wall colour.
- **A base**: the ground floor stands on a concrete base, 0.08 m out of the
  walls: 0.45 m under a house or the hall, 0.3 m under flats, the clinic and
  the tower, 0.1 m under a shop, bar or market, which open level with the
  pavement; none under workshops, warehouses, hangars and farms, whose doors
  let vehicles in, nor under walls too low for a storey on it. In town a pavement 0.12 m high reaches the front, so steps of at most
  0.18 m, 0.3 m deep, go up to the door from there (1.6 m wide, 2.8 m for
  glass doors), the highest by the wall: one or two, up to 0.68 m out. Where
  there is no pavement, the lowest is a 0.12 m step up from the ground.
  Doors, windows and storeys start on the base.
- **Kept at their size**: windows (1.6 m wide, 0.8 to 2.3 m above their
  floor, set back in a light surround 0.14 m deep), doors, shutters,
  balconies and signs. They are spaced along each
  wall, a bay apart (about 3 m), one row per storey (3 to 4 m by kind), clear
  of the corners and of the door in the middle of the front. Height left over
  is plain wall.
- **Stretched only along their length**: bands between storeys, bands of high
  windows, shop fronts, awnings, the low walls round flat roofs, corner posts,
  a hangar door's panels.
- **Roofs** are metal, dark, with standing seams down their slopes; pitched
  ones are scaled as much up as along their slope, so that it is lit right:
  - houses and bars: one way (`roof_shed`), about 8°, up to the front, whose
    wall rises with it (`gable_shed`); it overhangs by 4% of the width at the
    sides and 5% of the depth at the front and back (0.4 m on a house 8 m
    deep);
  - the hall and farms: a low gable (`roof_gable`), about 10°, its ridge from
    front to back, its walls' triangles at both ends;
  - hangars: a ribbed barrel, as high as 35% of the width, as wide as the
    walls and 6% longer.
  Roofs are drawn as metal (roughness 0.6, a little metallic), flat ones too.
  Corner posts go up to a one-way roof's underside, higher at the front.
  A flat roof sits 0.7 m down inside a low wall, its top the building's height.
- **On roofs**: solar panels (`solar`, 1 m by 1.6 m) laid on a house's roof,
  a row of up to 6 across its middle, and down the right-hand slope of the
  hall's; rows of four on frames tilted 15° to the front (`solar_row`, 4.2 m
  long, 2.4 m apart) on the flat roofs of flats, the market, workshops and
  warehouses, from the back, behind what else stands there, to 0.6 m inside
  the low wall; what cools a building (`plant`: a unit with two fans and a
  vent pipe) in the back left corner of shops, the clinic, the market and
  workshops.
- **Walls**: joints between prefab panels (`seam`) on flats, between windows
  (on the front above the ground floor), and every 3 m on the sides and back
  of workshops, warehouses and hangars; a darker foot 0.4 m high (`foot`)
  along the walls of workshops, warehouses, hangars and farms, which stand on
  no base.

| Kind | Looks |
|---|---|
| house | windows, an orange door under a canopy, a one-way roof with solar panels, corner posts |
| flats | windows, a small balcony on every other upper bay of the front, bands between storeys, panel joints, a stair house and solar panels on the roof |
| shop, bar, market | glass fronts with orange awnings, glass doors; plant on a shop's and a market's flat roof, a market's sides with high windows and solar panels on its roof; a bar's roof one way |
| clinic | a glass front, upper windows, a stair house and plant on the roof |
| hall | tall windows, bands, a low gable roof with solar panels |
| workshop, warehouse | roller shutters (several along a warehouse), bands of high windows, panel joints, a dark foot, solar panels on the roof (and plant on a workshop's) |
| hangar | a panelled door across most of its front, high windows, panel joints, a dark foot, barrel roof |
| farm | a wooden barn door, windows on its other sides, a dark foot, a low gable roof |
| tower | a shaft 70% as wide as its box under a glass cab as wide as it, a mast and a beacon |

A kind with no look of its own is drawn as a house, and so is every building
of a place with no town (in its old wall colour, under a dark roof).

- **Materials** are named in the models and set in the game: `wall` and
  `roof` in each building's own colour, `trim` in the culture's (doors,
  awnings, signs), dark frames, light grey metal, wood, glass lit warm from
  inside, the beacon's glow, solar cells (`#1f2c45`) and the walls' foot
  (`#4a4c50`).
- **Cost**: one MultiMesh for each model, 33 in all, with a colour per copy
  where it has walls or a roof. Hamlet's buildings take about 12,600 pieces
  and 460,000 triangles (half of them windows): 1,339 solar panels, 631 rows
  of them, 940 joints, 132 feet and 44 units of plant among them; and 444
  pavements and 202 lamps (about 25,000 triangles). Windows, doors, pavements,
  lamps and other small pieces are not drawn farther than 3 km from the
  camera; walls and roofs are. Making the views takes about 220 ms for Hamlet
  and about 65 ms for Cistern and for Firn, once when the game loads: about 125 ms of the first is
  reading the models, which are kept for every town after it. Measured on the developer's machine at 1280x720,
  with shadows: 5.2 to 5.5 ms of GPU a frame over and in the town, 0.2 to
  0.4 ms more than before the roofs' panels and plant, the joints and the
  windows' surrounds (step 2 below).
- **Streets** are dark strips just above the ground (their top 5 cm up);
  trees as before.
- **Pavements** are light concrete (`#b5b1a8`), 0.12 m high, so their kerb
  shows; the square is paved in the same colour, 2 cm up, under the streets
  and the pad.
- **Street lamps** (`lamp`): a dark post 6 m tall on a base, an arm 1.35 m
  out over the street, the head lit warm underneath (`#ffd9a0`).
- **The pad** (`pad`, 1 m in radius, scaled across to the pad's, not up): 4 cm
  high, dark grey (`#5a5c61`), a ring in the town's colour at 80 to 86% of its
  radius, a light edge, a cross where ships set down. Lights set in its edge
  (`pad_light`), about 6 m apart, glow orange-white.
- **Service yards** (`service_looks.gd` says which piece goes where, and which
  box or cylinder of each is solid): a concrete slab 0.1 m high, a fence 2.2 m
  high of bars in lengths of about 2.5 m, a gate standing open, a lamp, and
  the units side by side at the back, with 4 m behind the gate kept clear.
  Tanks and vessels are pale with a ring in the town's colour, the crane is
  in the town's colour, containers in muted freight colours. The mast and the
  water tanks carry red lights (`warning`, `#ff3b2a`). A service with no look
  of its own is an empty yard.
- **Cost of the services**: 16 more models, one MultiMesh each (named `yard_`
  and the model); about 290 pieces and 33,000 triangles in Hamlet. No
  difference in GPU time could be measured with and without them, in six
  views at 1280x720.
- **Shade sails** (`sail`, `sail_post`): one sheet of cloth, two opposite
  corners 5.5 m up and two 4.3 m, seen from both sides, with some of the sun's
  light coming through. Two in four are pale, one ochre, one in the town's
  colour. Godot lights the slopes of a stretched copy wrongly, so the cloth's
  normals, and those of a hot, dry town's corners, are made in `kit.py` for
  their stretch (`STRETCHED`). Their posts are solid; the cloth is not: a ship goes through it.
- **Snow** (`#eef2f5`) is part of the models. Drifts are not solid, as steps
  are not: one's feet sink into them. Nor are heat units, over one's head, the
  roofs over doors, nor flues.
- **Solid on foot**: two shapes a building, as drawn: its walls, and a
  pitched roof (`TownLooks.roof_points`: one way, gable, steep or barrel, panels
  and seams a few cm proud of it), a flat roof's low wall (the roof inside it as high as drawn,
  0.7 m under the top) or the tower's cab (on a shaft as narrow as drawn); and
  tree trunks, and lamp posts (0.21 m round, as their base, 6 m tall; not
  their arms), and what stands in a service yard, its fence and gate, the
  blast walls, the fuel point and the cabinets.
  Streets, pavements, bases and steps are not solid: one's feet sink 0.12 m
  into a pavement, and one walks through steps. The models fit these shapes: nothing
  stands out but what `docs/art.md` allows (awnings, balconies, signs, the
  tower's mast, what stands on a flat roof), checked for every building and
  for each kind at its smallest and largest, in every climate
  (`village_scene_test.gd`); the slats over a hot, dry town's windows stand
  0.45 m out, above one's head. A
  hangar's barrel roof is solid as drawn, its curve in 14 straight pieces.
  The models' heights are checked too: solar panels lying on their roofs,
  what stands on a flat roof on it, and a pitched roof's top as high as its
  solid (so that `kit.py` and `town_looks.gd` agree).
- **A sign** hangs over its door, or on the low wall of a flat roof when the
  building is too low for it there (a low shop).
- **Small buildings** (a place with no town may have any size): a door
  wider than the front or taller than the walls is left out, and so are
  ground-floor windows taller than the walls.
- **The tower's door spot** (`TownPlan.by_door`, where its people stand and
  "Here: Control tower" is said) is 2 m in front of its box, so about 3 m in
  front of the door drawn on its narrower shaft, under the cab.
- **Previews**: `godot/tools/town_pieces.gd` writes one building of each kind
  as the game puts it together, and `art/blender/town/preview.py` renders them
  (`art/previews/building_*.png`, put side by side by hand in
  `building_kinds.png`). Hamlet in the game: `art/previews/town_buildings_*.png`,
  screenshots taken by hand.

## Sealed outposts

Where there is no air, a place has an outpost instead of a town
(`core/outpost_plan.gd`, `core/outpost_rules.gd`, `data/outposts.json`),
from a formula of its own: no streets, no houses. A place asks for one with
`"outpost": {"people": 40}`; it is refused on a body with air. The first is
**Bobbin**, on Thimble (`places.md`). A preview: `art/previews/outpost.png`.

The layout, round the hub:

1. The pad is at the place's centre and the **hub** 150 m from it, any way:
   with no air to stop it, the dust a ship kicks up flies far. Banks of soil
   stand round the pad's near side.
2. The hub is a round hall under a dome, its **airlock** facing the pad.
3. Up to five **arms**, 60° apart, each a tube and a module, and a second of
   both past five modules: ten at most. Every arm ends in an airlock, so that
   nobody is cut off.
4. The **modules**, in an order from the seed: one of each kind in `needs`
   (greenhouse, workshop, laboratory, stores) and as many habitats of 8 beds as
   its people need, so 48 people at most. Each kind brings its jobs.
5. A **path** with lights leads from the pad to the hub's airlock, and another
   goes round the arms' ends and to each way out.
6. **Yards** outside that ring, away from the arms, on one side or the other:
   the mast and a dish, three tanks, solar panels, and, farthest from the pad,
   the reactor behind banks of soil, but for the side away from the base, with
   the radiators that shed its heat.

The look (`outpost_looks.gd`, models from `art/blender/town/outpost.py`):

- modules lie under soil of the ground's own colour, against radiation, held
  by a wall at each end; windows reach out through it. The greenhouse alone is
  glass, its lamps always on;
- doors and stripes are in the colour of its people's faction;
- the panels face the sun as it is when the game starts, and the dish the body
  the moon goes round. They do not turn.

Everything but the lights along the paths is solid, as drawn but for small
things (pipes, rims). Soil is up to 0.2 m lower than its solid.

**Inside** (all of it can be walked through):

- Walking in is walking outside: under the planet's gravity, in the landed
  ship's frame. Everything is hollow, made of many convex solids (the hub about
  130, a module 10 to 42), with a floor 0.1 m above the ground and a ramp up to
  it at each airlock.
- The hub has six doorways without doors: one to its airlock, five to the arms.
  A module's room is 5.6 m wide, 13 m long and 3.3 m high, a doorway at each
  end, its windows at the end of niches through the soil. The readouts say
  which room one is in (`OutpostPlan.module_at()`).
- Each arm's airlock works, on its own. An airlock (`core/airlock.gd`) has two
  doors, never open together: a door shuts, the pumps run, the other opens,
  about 4 s in all. F, by a door, asks for that side; in the chamber, for the
  other one. It stays as it was left. A door does not shut on the player or on
  anything loose: it waits, and says so.
- The plan says where there is air (`OutpostPlan.is_indoors()`,
  `in_airlock()`) and who can work an airlock (`near_airlock()`);
  `village_solid.gd` runs the airlocks near a landed ship. In air, the
  readouts say so and "helmet on" goes.
- Insides are models of their own (`hub_in`, `tube_in`, `airlock_in`,
  `module_in` and, with one or two windows on a side, `module_in_1` and
  `module_in_2`, `greenhouse_in`), on the render layer of the ship's inside,
  which the sun does not light. Their lamps also light who and what is brought
  in, but not the ground outside. They cast no shadows. Insides are not drawn
  beyond 400 m, and their lamps are off beyond 120 m.
- Windows and the greenhouse's glass are drawn from outside only: from inside,
  one sees out through them.

**Furniture** (`room_looks.gd`, models from `art/blender/town/outpost_rooms.py`),
all of it solid, the same in every room of a kind but for its colours:

- habitat: four double bunks, desks under two windows, a table, lockers;
- laboratory: benches under the windows, a glove box, shelves of rocks;
- workshop: two workbenches with their tools, a machine that prints parts;
- stores: racks of boxes on both sides, a desk;
- greenhouse: tomatoes on wires and lettuces, in troughs, a way between them;
- hub: by the airlock the pressure suits, then round the wall the kitchen, the
  consoles the outpost is run from, two sickbeds and sofas; four round tables.

The way from door to door stays clear, 1.9 m wide, and nothing is across a
window. A module of a kind with no layout there would be bare.

**People**: everyone is shown, unlike in a town. One has a job on the pad and
four workers are outside, by the hub's airlock and the yards; which four
changes with the hour. The others are inside, at fixed spots (`POSTS` and
`HUB_POSTS` in `outpost_plan.gd`, kept clear of furniture by
`outpost_test.gd`): those with a job where it is done, the rest at home, a
household in one module if it has room, or about a third of them in the hub,
as the hour has it. They are chosen when the ship lands, and do not walk
about. Walls stop news: those inside witness only what is done inside, those
outside only what is done outside. Outside, they wear pressure suits, with a
band in their faction's colour. The player's readouts say "helmet on" where
there is no air: nothing else comes of it yet, as air and suits are not in the
game.

**Its life**: a faction of its own, Bobbin, violet, an ally of Lantern, which
supplies it (`characters.md`). Everyone there has something of Bobbin's to say,
by their job (`dialogue.md`), and its storekeeper an errand to Firn
(`quests.md`).

**Cost**: Bobbin's plan takes 0.3 ms and its view 22 ms, more with
reading its models, once when the game loads: 292 pieces of 42 models, 55,000
triangles. Its 990 solids take 8 ms, once after landing near it. Inside, a
picture takes 2 to 5 ms of the graphics card (RTX 3060 laptop, 1280 x 720).

## Realistic and futuristic (agreed 2026-12-20)

Buildings that read as real (structure, how they meet the ground, the
services around them) and of a near future (prefab, solar, a spaceport that
looks like one), varying with the planet. Concepts:
`art/previews/concept_buildings.png` (the two pictures `art/blender/town/concept.py`
renders, one above the other), against
Hamlet before: `art/previews/town_before.png`.

1. [x] **Meeting the ground**: bases and steps, the square paved, pavements,
   street lamps, the pad's markings and lights (rules 13 to 15, "Drawing").
   In the game: `art/previews/town_square.png`. Blast walls round the pad
   came with step 3.
2. [x] **A modern prefab kit**: low metal roofs, all of them (agreed
   2026-12-20), with solar panels, joints between wall panels, deep
   windows, plant on flat roofs, a darker foot ("Drawing"). In the game:
   `art/previews/town_roofs.png`.
3. [x] **Services**: power yard, fuel depot with a pipe to the pad, water
   tank, mast, cargo yard, sized by people ("Services", rules 16 to 19), and
   blast walls round the pad. The models: `art/previews/yard_kinds.png`. In
   the game: `art/previews/town_services.png`.
4. [x] **Climate by biome**: the look follows the place's biome, never the
   other way round. In three parts (agreed 2026-12-23):
   - [x] a second town, in the desert: Cistern;
   - [x] a look for hot, dry places (flat pale roofs, thick walls, small deep
     windows, shade): "Climates". Hamlet stays as it is;
   - [x] a small town in the snow, Firn, with a look for cold, snowy places (steep
     roofs, raised floors, small windows, snow): "Climates".
5. [x] **Sealed outposts** where the air cannot be breathed: "Sealed
   outposts". In three parts (agreed 2026-12-23):
   - [x] the outside: the layout, the models, what is solid, and Bobbin, on
     Thimble;
   - [x] the inside: airlocks, rooms to walk through, their furniture, and most
     of its people;
   - [x] its life: a faction and conversations of its own, an errand to a town.

## Not yet

- Going inside buildings; doing anything at a place to visit.
- Vehicles: a step of their own, as they need to move to look right.
- Services that matter: people working there, fuel to buy, power to lose.
- People walking about through the day.
- Hills: a town is laid on flat ground.
- A town larger than the walking range of 1 km, which would need its
  collision shapes made near the player only (`places.md`).
