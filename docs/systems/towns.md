# Towns from a formula

Status: built. Hamlet, on Cradle, is the first town made this way
(`places.md`).

## The idea

A town is a formula, as people are (`population.md`). A short description and
the game's seed give the same streets, buildings and trees every time, so
nothing is stored. The town and its people come from one formula: its homes
say how many live there, and its workplaces what jobs there are.

A place describes its town in `places_full.json`:

```json
"town": {"people": 2000, "purpose": "spaceport", "culture": "hamlet"}
```

- `people`: how many should live there. The town grows ring by ring until its
  homes have beds for them, then stops, so it has a few more beds. Its people
  are as many as its beds, or as its jobs if there are more (some live
  outside it).
- `purpose`: what the town is for. It says its landmark, the buildings it
  needs, and which kinds are common in each district (`spaceport`,
  `farming`).
- `culture`: its look and its layout: colours, how far apart its ring streets
  are, how much its streets bend, how many trees.

What these mean is data, in `data/towns.json` (`core/town_rules.gd`, checked
when loaded): building kinds, purposes and cultures. A new kind, purpose or
culture needs no code.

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

About 45 ms for Hamlet's 2,000 people (361 buildings, 206 street pieces, 299
trees), once when the game loads. `town_test.gd` fails above 200 ms.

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
- **Who is shown** (`Place.show_people`, at most 12): those on the pad, then,
  in turn, someone who works in the town and anyone. Workers stand by their
  door; others by a home. Only those within 150 m of the centre are taken, so
  the player who lands sees them.

## Places to visit

Kinds with `visit` are places to visit: a sign in the culture's trim colour
hangs over their door. On foot, the help line names the nearest one, how far,
and which way: "Nearest place to visit: Bar, 40 m to your left". At its door,
"Here: Bar". Nothing can be done inside yet.

## Drawing (`village_view.gd`, `village_solid.gd`)

- Walls in each building's colour, pitched or flat roofs, a dark door on each
  front, signs, and streets as dark strips just above the ground. One
  MultiMesh each, with a colour per copy where they differ.
- Solid on foot: walls, roofs (pitched or flat) and tree trunks. Streets are
  not.

## Not yet

- Going inside buildings; doing anything at a place to visit.
- People walking about through the day.
- Hills: a town is laid on flat ground.
- A town larger than the walking range of 1 km, which would need its
  collision shapes made near the player only (`places.md`).
- Other towns, and other cultures to tell them apart.
