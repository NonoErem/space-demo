# Biomes

Status: all 17 steps built: the formula, planets coloured by it near the ship
and from afar, plants and rocks by biome near the ship, places that follow
their biome, mountains in the formula, heights drawn and solid, places on
terraces among them, heights set by gravity, and craters, volcanoes, canyons
and mesas on them, a climate from the sea and the winds, plants of their own for its biomes,
forests seen from the air, and a sea to float, wade and swim in. Heights are always on.

## The idea

A planet's ground is a formula, like towns (`towns.md`) and people
(`population.md`). For any point of its surface, the formula gives its height,
temperature and moisture, and from them a biome: ocean, forest, desert, snow...
Nothing is stored. The same seed always gives the same planet, and new biomes or
worlds are data, in `data/biomes.json`, with no code.

## Steps

1. [x] **The formula** (`core/biome_map.gd`, `core/biome_rules.gd`,
   `data/biomes.json`) and its test (`tests/biome_test.gd`).
2. [x] **Colours**: the ground near the ship and each planet seen from afar,
   coloured by the same formula on the graphics card (`biome.gdshaderinc`,
   tested by `tests/biome_shader_test.gd` and `tests/biome_scene_test.gd`).
3. [x] **Plants and rocks by biome** near the ship (`core/biome_scatter.gd`,
   `art/blender/plants/kit.py`, drawn by `godot/ground.gd`; tested by
   `tests/biome_scatter_test.gd` and `tests/biome_scene_test.gd`).
4. [x] **Places fit their biome.** Places depend on the biome, never the other
   way round: the formula's choice stands, and no place asks for a biome.
   Hamlet stands in grassland (on the equator, 536 m, 25 degrees C, near the
   sea), so its trees are broadleaf (`towns.md`, "Trees"; preview
   `art/previews/hamlet_grassland.png`). Until the climate
   came (step 13) its ground was desert and its trees cacti
   (`art/previews/hamlet_desert.png`): the place stayed, and follows its new
   ground. When heights moved to gradient noise,
   Cradle's seed became 154 (from 1): a whole new world, picked among those
   where Hamlet's point is flat; the formula still decides. A place knows its biome (`Place.biome`,
   at its centre); its trees are of the kinds that grow there
   (`Place.tree_kinds`), drawn with the plant kit.

Heights, made real (agreed 2026-12-13):

5. [x] **Mountains in the formula**: ranges of ridges, and hills, on land
   only ("Mountains and hills", below). Previews: `heights_<world>.png` and
   side views `profile_<world>_200km.png` (5 times taller) and `_20km.png`.
6. [x] **Draw the heights** ("Heights drawn", below).
7. [x] **Solid heights**: the ship lands on slopes (the tilt rule refuses steep
   ones), height above the ground, AI pilots, shots and shells, walking.
8. [x] **Places on the slopes**: a flat terrace at each place's height,
   blending into the ground around it ("Terraces", below).

Realistic worlds (agreed 2026-12-18):

9. [x] **Heights set by gravity** ("Gravity", below): a world's settings are
   written as under Earth's gravity, and a planet with less is taller and
   wider for it, as much as its geology builds.
10. [x] **Craters** ("Craters", below): impacts of every size, bowls when
   small, flat floors and central peaks when large, worn or fresh.
11. [x] **Shield volcanoes** ("Volcanoes", below): a few wide, gentle domes
   with a sunken top, and the lava around them.
12. [x] **Canyons and mesas** ("Canyons and mesas", below): regions of plateau
    cut by long, winding canyons with stepped walls, with flat-topped hills.
13. [x] **Climate** ("Where rain goes", below): wet coasts and dry hearts of
    continents, rain shadows behind mountains, and five more biomes on Cradle:
    sea ice, shallows, taiga, steppe and swamp.

14. [x] **Plants of the new biomes** ("The kit", below): spruces in the taiga,
    trees on roots, dead trees and reeds in the swamp, sagebrush and dry grass
    on the steppe, ferns in forests, broken ice on the frozen sea.
15. [x] **Forests from the air** ("Trees from afar", below): simple trees out
    to 5 km, and forests drawn on the ground past them, up to space.

Water (agreed 2026-12-19):

16. [x] **The sea's look** ("The sea", below): clear shallows, waves, surf, the
    sky and the sun in it.
17. [x] **How it behaves** ("In the sea", below): the ship rests on floats, or
    stands in the shallows; one wades, then swims; light things float and
    heavy ones sink.

## Heights drawn (step 6)

- **Always on.** `main.gd`'s `show_heights()` turns them on at the start: the
  ground near the ship (`ground.gd`'s `heights`), every planet's sphere, the
  solid ground and the places' terraces. Off only in tests that want plain
  spheres. (Until step 8 the L key switched them, off by default.)
- **Heights from C++.** A height costs 80 to 200 microseconds in GDScript, too
  slow for a fine mesh rebuilt as the ship flies. `bridge/src/height_field.cpp`
  is the same formula in C++, the same bit for bit (ridges squared by a
  product, not pow(), which may differ by a last digit between machines)
  (`tests/height_field_test.gd`), 2 to 4 microseconds ("Cost", below).
  `BiomeMap.heights()` uses it when it is built, GDScript otherwise.
- **The ground near the ship** (`raised_ground.gd`): a lattice fixed to the
  planet, so that a spot of the ground is drawn the same however the ship
  moves ("geometry clipmaps"). The planet is seen as a cube; each face's
  points are at equal angles from its middle, 2 m apart along the ground on
  its middle lines (down to about half that near its corners). Round the
  point under the ship, nested squares of 64 x 64 cells, each twice as coarse
  as the one inside it, out past the horizon from 20 km up and the mountains
  beyond it (17 squares on Cradle, about 54,000 points). Each point is at the
  formula's height, shapes finer than its square's spacing faded out, the sea
  flat at 0 m. As the ship moves, a square moves by whole cells: rows come and
  go at its edges, the points in between stay as they were.
  - Over the outer part of each square (from 20 cells from the ship, wholly
    from 28; its edge is 31 away at least) its heights blend into the coarser
    square's, so that nothing jumps where one gives way to the other
    ("geomorphing"). The graphics card blends them every frame by where the
    ship is (`biome.gdshader`), so that they move smoothly as it flies.
    More than 3 cells from where a square was built, the blend ahead of the
    ship is squeezed against its edge until the rebuild (the finest squares
    only, where the levels differ by centimetres; stopping it there instead
    made rebuilds jump more, 0.8 m against 0.2 m 100 m on). Normals are each
    square's own, not blended.
  - A coarser cell along a finer square's edge takes that edge's middle point
    into its triangles, so that no gap opens; its halves are cut as every
    other cell, from corner to corner, so that its ground is the same whether
    or not a finer square borders it.
  - The face is kept while the ship is within 50 degrees of its middle (the
    cube's edges are at 45): only changing face moves every point, every few
    thousand km.
  - Built on worker threads (each square's heights, then its vertices),
    swapped in when ready, with its plants; rebuilt every 40 m, or 3% of the
    height above the ground. Rebuilt, nothing moves but where finer shapes
    come in under the ship: from 11 km up (330 m flown), about 3 m half a km
    off, 0.02 degrees seen from the ship; from 1 km off, nothing
    (`biome_scene_test`). A build takes about 0.3 s of workers' time; the
    main thread is held about 5 ms (putting the mesh together).
  - Before (until 2026-12-15), the mesh was rings round the point under the
    ship, 6% of their distance apart, built afresh round the ship each time:
    every point fell somewhere new on the mountains, and their shapes changed
    at every rebuild, by 20 m 3 km off.
- **Plants and rocks** stand on the drawn mesh: the height of its triangle
  under each (`height_on()`, blended for where the ship was when they were
  found: the ground under them goes on blending, a few cm 40 m off, until
  they are found again 20 m on), not the formula's, which differs between
  the mesh's points. They show below 1000 m above the ground, not above 0 m, and
  shrink away with their distance along the ground, not counting their height
  (counted, every plant 580 m up at Hamlet, as it stood then, was shrunk to
  nothing).
- **From afar** (`biome.gdshader`): the sphere's points are raised on the
  graphics card (`raise`), and each pixel is lit by the slope under it
  (`relief`). Mountains show by their light:
  8 km on a planet 6,371 km across hardly changes its outline. The ground near
  the ship takes the pixels' slopes too where its points are more than 8 m
  apart (from about 160 m from the ship, wholly from about 450 m: each
  point's spacing is in its UV, blended as its height), and its mesh's own
  nearer, where they hold every shape (single precision makes pixels' slopes
  across a few metres noisy). It went by how much a pixel covers, at first: seen from
  above, pixels small but the mesh's points far apart, its long triangles
  showed as streaks, and a ring showed round the middle of the view where
  pixels grew past 8 m.
- **A pixel's slope** comes with its height in one pass
  (`biome_unit_height_slope()`): each layer of noise gives its slope with its
  value (by the corners' ways up and the blend's own change across the cell),
  through the octaves' turns, the ridges, the ranges' strength, the sea and the
  terraces. The same pass gives the pixel's colour, its layers finer than 8 m
  left out where the pixels' slopes take over wholly, fewer where they start
  (so the colour does not change there: edges set by height moved by metres). At first the slope came from three heights a step apart:
  three times the formula, and its colour a fourth.
  - In the outside view, low over Cradle's mountains (RTX 3060 laptop,
    2560 x 1080), the graphics card took 21.4 ms a frame, 15 of them for the
    slopes (45 frames a second); in one pass, 8.9 ms. In the cockpit, which
    hides most of the ground, about 5 ms either way.
  - `tests/biome_shader_test.gd` checks the slopes against the CPU's, from its
    heights a quarter metre either way in double precision, at 23 points of
    Cradle (plains, hills, mountains, slopes up to 53 degrees, a terrace's
    ring): about 0.45 degrees off on average with layers to 8 and 40 m, at
    most 2 (each layer adds as much slope as the next coarser, and the finest
    are least precise in single precision); 0.05 with layers to 400 m. Three
    heights a step apart were up to 10 degrees off and more.
- **Previews**, a range on Cradle in the late afternoon:
  `art/previews/mountains_ground.png` (40 m up), `_low.png` (1.5 km),
  `_high.png` (12 km), `_orbit.png` (150 km).
- **Solid** (step 7): each planet with biomes is given its
  map (`Planet.set_ground()`), and its ground is the formula's height, shapes
  finer than 2 m faded out, the sea at 0 m: within a few cm of the drawn ground
  near the ship, where its points are 2 m apart. `ground_normal()` is its slope,
  from heights 2 m apart. From C++, a few microseconds a height ("Cost", below). The ship stops
  and lands on it (`landing.md`), its height and cruise's floor are measured from
  it, and time warp and the orbit guide keep clear of the highest ground anywhere
  (`highest()`: the continents' and hills' highest, with mountains' or
  mesas' and craters' rims', or a volcano's, whichever is taller).
  Above that, nothing is looked up.
- AI pilots look ahead for rising ground (`combat.md`), shells end in
  mountainsides (`weapons.md`), and on foot the ground has the heights
  (`surface.md`).
- **Known limits.** Raising the sphere and the near ground can differ
  where the near ground takes over (20 km up, or 1% of the radius). On the
  graphics card a terrace's ring may sit some tenths of a metre off the
  game's, in single precision: a few cm of height on its slope.

## Terraces (step 8)

- Each place on a planet with heights stands on a terrace (`core/terraces.gd`,
  laid by `Place.lay_terraces()`): flat across the place's radius at its
  **level**, the formula's height at its centre (never below the sea), then
  back to its own heights over a ring around it, half the radius wide and at
  least 150 m, along a smoothstep, so no edge or kink shows. Uphill the ground
  is cut down to it, downhill built up. Hamlet's is 536 m up.
- The place stands on it: `Place.own_centre()` is raised by its level, and its
  houses, people, pad and the ship landing there with it. Plants keep out of
  it by its direction, on the sphere where they are found.
- Every height of the ground goes through it: `Planet.own_ground_height()`
  (solid ground, ships, shells, AI), the ground drawn near the ship
  (`raised_ground.gd`), the ground walked on (`core/local_ground.gd`) and the
  graphics card's (`biome_ground()`, the first 8 terraces of a planet), so all
  of them agree (`tests/heights_test.gd`, `tests/village_scene_test.gd`).
- Without heights a place's level is 0 and it has no terrace.

## The formula (`core/biome_map.gd`)

### Noise

Height, moisture and a little of the temperature come from **noise**: a smooth
field that looks random, the same every time for the same inputs.

- **The grid.** Space is cut into a grid of cubes. Each corner gets a hash
  of its place and the world's seed (lowbias32, as in `Seeded`). A point
  blends the eight corners of its cube, with a curve whose slope is zero at
  the corners (6t^5 - 15t^4 + 10t^3), so the field has no creases.
- **Gradient noise, for heights.** Each corner's hash picks a slope, one of
  Perlin's twelve directions along the cube's edges; a corner gives the point
  its height on that slope (0 at the corner itself). Times 1.49
  (`GRADIENT`, measured), so that it spreads as far as value noise and the
  worlds' settings make lands and mountains as large. It rarely passes 1
  (about 1.4 found); it never passes 2 x 1.49, as each corner's term is at
  most 2, so `highest()` counts hills at that.
- **Value noise, for the climate.** Each corner's hash is a number from -1 to
  1 (written out in the noise for speed). Cheaper, but its slope falls to
  nothing across every face of the grid. The ground is a slanted cut through
  the grid, which meets the faces in three families of straight lines: under
  a low sun, heights from value noise drew triangles all over the ground,
  most plainly from a few km up. Moisture and temperature only colour the
  ground, so they keep it, and biomes stay where they were. `biome_test`
  checks that heights' noise keeps its slope across the faces (value noise's
  is flat there, the check sees it).
- **Octaves.** Layers of noise are added, each twice as fine and half as
  strong: continents, then regions, then smaller shapes. Height takes 7,
  moisture 4, temperature 3. Each octave hashes with its own value of the
  seed, so that none repeats another, and is shifted. For heights, each
  octave's grid is also turned from the last one's (`TURN`, a fixed rotation
  by acos(1/15), about 86 degrees: no fraction of a whole turn, so that no
  two octaves' faces line up, however far apart; a quarter turn lined up
  every fourth).
- **Contrast.** Added layers mostly stay near the middle, so the sum is
  stretched by 1.7 and cut at -1 and 1: deep seas, peaks and deserts are seen.
- **Detail.** `sample()` may be given a `detail` in metres: the layers finer
  than it fade out, towards their average, 0. A layer as large as `detail` or
  more counts wholly, one half its size or less not at all, one between in
  part, along a straight line (`_share()`). Points far apart, or seen from far
  away, need no finer shapes, and cost less. Faded, not cut: cut, a layer
  stopped counting all at once at some distance from the eye, which drew a
  line on the ground there, moving as the eye moved, and shapes changed as
  the ship flew (up to 2 km of height at once, in the test).
- **Doubles.** The point is the direction from the planet's centre times the
  radius over the size of a feature. It is computed in double precision, so a
  metre stays exact on a planet thousands of kilometres across. Godot's own
  noise works in single precision.

### Height, temperature, moisture

| | From |
|---|---|
| Height (m) | noise at the size of continents (`land`), raised by `sea`, then from -1 to 1 onto `height` [lowest, highest], with 0 m at 0; plus mountains and hills on land (below) |
| Temperature (degrees C) | `poles` + (`equator` - `poles`) x cos(latitude), 6.5 x g / 9.8 colder each km above 0 m ("Gravity"), and up to 4 either way from noise |
| Moisture (0 to 1) | `wet`, plus `belts` x cos(6 x latitude) (wet at the equator and 60 degrees, dry at 30 and the poles, as winds make them), plus noise at the size of `weather` up to 0.935 either way (times the climate's `noise`), less what the sea and mountains keep from it ("Where rain goes"), cut to 0 to 1 |

Latitude is measured from the planet's spin axis. Both the cosine of the
latitude and cos(6 x latitude) are worked out with only sums, products and a
square root (32c^6 - 48c^4 + 18c^2 - 1), which give the same last digit on
every machine; sin and cos may not. So the same seed gives the same planet
everywhere, down to points on a rule's edge.

A direction of zero length has no point: it is reported, and gives 0 m,
0 degrees, dry, with no lava and no layered rock.

### Where rain goes

Rain comes from the sea and falls where the wind meets mountains. Where a world
has a `climate` (Cradle), moisture loses (`_dryness()`):

- **Far from the sea**, up to `inland`: from the coast to the continents'
  middle, by the continents' own noise (0.05 to 0.7 of it, `DRY_FROM` and
  `DRY_FULL`), which is known already and costs nothing.
- **Downwind of mountains**, up to `shadow`. Winds blow from the east up to 30
  degrees from the equator (the trade winds), from the west up to 60, and from
  the east again to the poles, still where they turn: (4c^2 - 3)(4c^2 - 1), cut
  to -1 to 1, with c the cosine of the latitude. The ranges'
  noise is looked up one point upwind, up to `reach` away (350 km; less where
  the wind is weak and near the poles, and the shadow weaker), where there is land (the continents' 3 coarsest octaves). It is one
  point, and the ranges only: not how high they really are, nor that canyon
  country has none. No map is made if `reach` is over a quarter of the planet's
  radius (reported): the way upwind is straight, and would leave the surface.

The weather's noise is cut to `noise` (0.6) of its strength, so that belts,
coasts and shadows show through it, with ragged edges. Temperatures are as
before. Without a `climate`, as on Ember and Thimble, the noise is whole and
nothing is lost.

It costs the graphics card 0.6 to 1.5 ms of a 2560 x 1080 frame on Cradle
(800 m up, the ground alone, in one run: plain 4.5 to 5.1 ms, canyon 5.9 to 6.7,
mountains 8.2 to 9.7; "Cost", below, is from another, before it), nearly all for the noise upwind, and nothing on the others. Heights do not
change, so the C++ copy has none of it.

### Mountains and hills

Two parts are added to the continents' height, only on land: each grows from
nothing at the coast to full where the continents' noise is 0.3 above the sea
(`INLAND`). So the sea, its floor and its shores are the continents' alone,
but for craters, which are added everywhere ("Craters", below), and volcanoes,
whose flanks may reach into it ("Volcanoes"). Mountains give way to plateau in
canyon country ("Canyons and mesas").

- **Mountains** (`mountains`: `height`, `ranges`, `ridges`, in m):
  - where: noise at the size of `ranges`, from 0.2 to 0.6 of it (after the
    contrast), makes a range from nothing to full;
  - shape: **ridged noise** at the spacing of `ridges`, 9 octaves. Each octave
    is (1 - |noise|)^2: it peaks where the noise crosses 0, a crest, and is
    low and round elsewhere. 1 - |noise| stops at 0 where |noise| passes 1
    (rarely): its square keeps no corner there. |noise| is rounded as sqrt(noise^2 + 0.08^2) -
    0.08 (`RIDGE_ROUND`), scaled back to 0 to 1, so that crests are rounded
    over a few hundredths of the octave's size: sharp, the crest of an octave
    km across ran nearly straight for km, a line on the ground under a low
    sun. Each octave also counts as much as the one before is high (a
    "multifractal"), by 2n - n^2 of its height n: crests are rugged, valleys
    smooth. (clamp(2n, 0, 1) had a corner at n = 0.5, which drew arcs.) No
    crease is left in the large octaves: the bend from one metre to the next
    is four times as large across 2 m (`biome_test`);
  - height: `height` x range x ridges^2, so crests are narrow and valleys wide.
- **Hills** (`hills`: `height`, `size`): plain noise from `size` down 10
  octaves (to about 6 m on Cradle), `height` either way, and up to 2.98 times it (gradient noise's most).
  At most the continents' highest / 11.2 (3.75 x 2.98), so that no land sinks
  below the sea.

Octaves faded out (finer than `detail`) fade towards their average: 0 for
plain noise, 0.565 for ridged (measured).

The settings, as written (under Earth's gravity: "Gravity", below):

| World | Continents | Mountains: height, ranges, ridges | Hills | Built |
|---|---|---|---|---|
| Cradle | -5,000 to 4,500 m | 5,000 m, 600 km, 20 km | 60 m, 3 km | 1 |
| Ember | -3,400 to 4,550 m | 4,550 m, 500 km, 30 km | 45 m, 4 km | 1 |
| Thimble | -4,000 to 4,000 m | 3,000 m, 200 km, 15 km | 40 m, 2 km | 0.3 |

Thimble's `sea` is 0.4, so that a sixth of it is below 0 m, where the ground
is flat: its maria (dark, `mare`), as the Moon's 16%.

### Gravity

Rock bears a peak only so high: the weight of the rock above presses on its
base, as height x density x gravity, until it gives. So the tallest a
mountain can stand goes as 1 / gravity: about 9 km under Earth's (Everest
8.8 km), 9.8 / 3.7 = 2.6 times that under Mars' (Olympus Mons, 22 km). Gravity
sets the ceiling; geology decides how much of it is built: Mars' volcanoes
stood over the same hot spot for billions of years, while the Moon, with no
tectonics, has only its impacts (about 11 km).

So a world's settings are written as under Earth's gravity (9.8 m/s^2), and
`BiomeMap.make()` scales a copy for its planet's (`surface_gravity`):

- heights (continents, mountains, hills) by 9.8 / g x `built`, the share of
  the ceiling the world's geology raises (1 if left out);
- ridges and hills as much wider, by 9.8 / g: on a planet with less gravity
  everything is larger, and slopes stay as steep (gentler where `built` is
  under 1);
- canyons' depth and mesas' height as heights, canyons' width and mesas'
  `spread` as ridges; their regions keep their size;
- the heights in the biomes' rules as the ground's, so that "high up" stays
  the upper part of the relief;
- the air's cooling with height, 6.5 degrees a km under Earth's gravity, by
  g / 9.8: it is gravity over the air's heat (the lapse rate), and Mars'
  measured 2.5 is what that gives.

Continents and ranges keep their size. The C++ heights and the shader are
given the scaled settings, so nothing else changes. At Earth's gravity a world
is as written, bit for bit.

Scaled, the settings must still be what the data allows, or there is no map
(reported): ridges, canyons and mesas' `spread` no finer than 5 km, hills than
1 km (heavy gravity shrinks them; finer, the graphics card's single precision cannot draw them), and no
peak above 20 km or 1% of the radius if more, where the ground near the ship
stops being drawn (`ground.gd`; very little gravity raises them without end).
A planet with biomes must have gravity (`planet_list.gd` refuses it
otherwise).

| World | Gravity | Ceiling (9 km x 9.8 / g) | Heights x | Highest found | Steepest over 100 m |
|---|---|---|---|---|---|
| Cradle | 9.8 | 9,000 m | 1 | about 9,400 m | 57 degrees |
| Ember | 3.7 | 23,800 m | 2.65 | about 23,800 m | 41 |
| Thimble | 1.6 | 55,100 m | 1.84 | about 12,800 m | 43 (crater walls) |

Highest found: climbing from the 60 highest of 100,000 points, every layer
counted but craters (with them: "Craters", below). Steepest: over 2,000
points (`biome_test`), craters included. Ember's lowest is about -9,000 m
(Mars' Hellas basin, -8,200) before craters. The ceiling is a rough one, which
Cradle's tallest pass a little (`biome_test` allows a tenth). It is for what geology
builds: craters' rims are impacts, and stand on top of it (`biome_test` leaves
them out when checking it). For now the shapes are
the same everywhere, ridges and hills, but for craters, volcanoes, canyons and
mesas.

On Cradle's land, over 100 m: half the slopes are under 1 degree, one in a
hundred over 44, the steepest about 69: steep, no cliffs (value noise's flat
faces made them gentler: 33 and 55). Mountains make
it colder (6.5 degrees a km), so peaks are snow and their slopes rock.
Ember's air cools 2.5 degrees a km: its peaks are red rock, frost only where
the poles are cold already.

### Biomes

Each world lists rules in order. A point takes the biome of the first rule it
meets. A rule may give a range for height, temperature, moisture, lava
("Volcanoes") and strata ("Canyons and mesas"), both ends included, and `null` for an end with no limit; the last gives none, so every
point has a biome.

Cradle's, in order:

| Biome | When |
|---|---|
| sea ice | below 0 m, -8 degrees or colder |
| shallows | down to 120 m below 0 m |
| ocean | below 0 m |
| beach | 0 to 30 m, above 2 degrees |
| snow | -6 degrees or colder |
| canyon rock | strata 0.5 or more |
| rock | above 2,600 m |
| tundra | 1 degree or colder |
| taiga | moisture 0.4 or more, 7 degrees or colder |
| desert | moisture 0.27 or less, 12 degrees or warmer |
| savanna | moisture 0.45 or less, 19 degrees or warmer |
| steppe | moisture 0.36 or less |
| swamp | moisture 0.6 or more, 12 degrees or warmer, up to 150 m |
| jungle | moisture 0.62 or more, 21 degrees or warmer |
| forest | moisture 0.5 or more |
| grassland | anything else |

Cradle also has lava high on its volcanoes, after snow ("Volcanoes", below).

Ember: frost at -65 degrees or colder, lava on volcanoes, pale rock in
canyons and on mesas (strata 0.5 or more), red rock high up
(2,000 m as written, 5,300 m on Ember) or where wet, red sand elsewhere. Thimble: dark rock high up
(2,500 m as written, 4,600 m on Thimble) or where wet, dust elsewhere, and
mare below 0 m, where its ground is flat.

### Craters

An impact digs a bowl and throws up a rim. Small craters are simple bowls
about a fifth as deep as they are wide (`CRATER_DEPTH`), their rim a
twenty-fifth as high (`CRATER_RIM`), their thrown-out debris thinning to
nothing at 1.5 radii (`CRATER_REACH`). Past a width the walls cannot hold
(`CRATER_TURN`, 3 km under Earth's gravity, as 1 / gravity: 18 km on the
Moon, as measured), they slump: the crater grows deeper only as the eighth
root of how far past that width it is (close to the Moon's measured depths,
4.7 km at 150 km wide), with a flat floor up to `CRATER_FLOOR` (0.6) of its
radius and a peak in the middle up to `CRATER_PEAK` (half) of its depth.

Where they are: one grid of cubes in space for each size, from the largest
down, each cube half as wide as the last; each cube holds at most one crater,
by its hash, at a point in it, kept if near the surface and moved onto it.
So each size halving has four times as many, and they take about as much
ground at every size (`biome_test`), as the Moon's. A point looks in the 8
cubes nearest it. Where craters of one size overlap, the highest rim and the
deepest bowl count, so that none is cut off. Sizes finer than the detail
fade out, as noise's layers.

Each crater is worn by its hash: the youngest stand as dug, the oldest keep
`fresh` of their depth and rim, the rest in between. Craters whose centre is
near the edge of the shell kept around the surface (the outer quarter,
`CRATER_FADE`) are shallower, down to nothing at its edge: so the graphics
card's single precision, which places them a little differently, shifts a
crater's depth slightly instead of leaving it out where the CPU has it.

| World | Craters: largest, smallest | Share of cubes | Fresh |
|---|---|---|---|
| Cradle | none (weather and life wear them away) | | |
| Ember | 100 km, 1 km | 0.5 | 0.3 |
| Thimble | 150 km, 300 m | 1 | 0.8 |

They are added to the ground everywhere, sea floor included (Thimble's maria
are flat: their craters show only above 0 m). `highest()` counts each size's
tallest rim on top. Over a whole-planet map (`biome_maps.gd`), Ember goes
from about -11,000 to 20,800 m, Thimble from -9,200 to 12,200 m.
`art/previews/closeup_<world>.png` shows 600 km of each from above.

The C++ heights and the shader have the same craters, and the shader their
exact slope: within 0.1 degree of the CPU's (`biome_shader_test`, on Thimble's
walls, rims and floors). They cost about 3 ms more of a 2560 x 1080 frame on
the graphics card where a world has them (5.5 ms to 8.8 in a test of the
ground alone). On the CPU they make a height about 1.5 times as costly in C++
(Thimble 2.4 to 3.8 microseconds, Ember 1.8 to 2.9) and twice as costly in
GDScript (89 to 201, 73 to 143).

### Volcanoes

A shield volcano is built by lava so runny that it spreads for hundreds of km
before it sets: a dome of a few degrees' slope, like Mauna Loa, or Olympus Mons
(21.9 km tall, 600 km wide, under Mars' gravity). Its top sinks when the lava
under it drains (a caldera).

By `s`, the distance from the centre in radii (`_dome()`):

- the foot starts level and steepens (`VOLCANO_FOOT`), then the flank rises
  almost evenly to the rim of the sunken top, at 0.13 (`VOLCANO_TOP`);
- the top is a flat floor, 0.14 of the height below its rim (`VOLCANO_SUNK`);
- `cliff` of the height may be a cliff round the foot, as Olympus Mons has.

`s` is first changed by up to a few percent by noise (`VOLCANO_ROUGH`), so that
no foot is a circle.

Lava buried what was there: within the foot no mountains and no craters, and
they come back by 1.3 radii (`VOLCANO_REACH`). The continent and the hills
stay, the dome on top of them.

Where they are: there are only a few, so unlike craters they need no grid.
`make()` works them out once, a list of at most 8, from the world's seed: a
direction on low land (the continents' noise from 0 to `VOLCANO_LAND`), clear of
the others. The first is the largest, the others 0.6 of it or more. C++ and the
shader are given the list. With no room for one, or one wider than the planet's
radius, there is no map (reported).

| World | Volcanoes | Largest, as written | On its planet | Tops, over 0 m |
|---|---|---|---|---|
| Cradle | 2 | 4,000 m, 150 km | the same | 4.9 and 3.1 km |
| Ember | 3, with a cliff | 7,000 m, 230 km | 18,500 m, 610 km | 21.0, 19.7 and 14.9 km |
| Thimble | none, as the Moon | | | |

Flanks are at most about 5 degrees (`biome_test`). Ember's largest is 9 degrees
from its pole, so under frost; the other two are bare lava.

Lava is a fourth thing a biome's rule may ask for, beside height, temperature
and moisture: 1 on a volcano, falling to 0 at 1.3 radii. Ember's is `lava`
where over half, after frost. Cradle's is so old that life covers its lower
slopes: `lava` only above 1,500 m, snow higher up.

`art/previews/volcano_<world>.png` shows each world's largest from above. The
shader's slopes are within 0.1 degree of the CPU's (`biome_shader_test`, on the
wall of the top, flanks, cliff and edge of the lava). They cost up to 0.15 ms of
a 2560 x 1080 frame away from one (6.2 ms to 6.3 in a test of the ground
alone), and the ground on one is cheaper than without it, mountains and craters
being skipped (Ember 7.7 ms to 6.2).

### Canyons and mesas

Where rivers, or the ground pulling apart, cut a plateau of layered rock, hard
layers stand as cliffs and soft ones crumble to slopes: the Grand Canyon (1.8 km
deep, up to 29 km wide), or Valles Marineris on Mars (7 km, 200 km). What is
left standing of an upper layer is a mesa.

- **Where** (`regions`): a noise of that size, after the contrast, makes a
  region from nothing at 0.25 to full at 0.55 (`REGION_FROM`, `REGION_FULL`),
  on land only, as mountains. In a region the mountains fade out: it is a
  plateau, with its hills and craters.
- **Canyons** (`depth`, `width`) follow the lines where a noise 8 widths across
  (`CANYON_SPAN`), 5 octaves, crosses 0: such lines wind, branch round islands
  and never end but at the region's edge. |noise| / 0.06 (`CANYON_HALF`) is `q`,
  how far across a point is: a flat floor up to 0.35, then the wall, to the rim
  at 1. The wall climbs in 4 steps (`STRATA`), half of each an even slope and
  half a cliff (`STRATA_SLOPE`).
- **Dry floors.** A canyon never cuts more than 0.8 (`CANYON_DEEPEST`) of the
  land's height above 0 m, the continents' alone: near the lesser of that and
  `depth`, and under both (d x m / sqrt(d^2 + m^2)). Hills on its floor are
  lower by as much. So no floor is sea, but for craters.
- **Mesas** (`mesas`: their height, `spread`: the size of groups of them) stand
  where another noise, 4 octaves, passes 0.4, with one step of rock as their
  side. Canyons cut through them.
- A canyon's noise may be no larger than the planet's radius (8 widths), or
  there is no map (reported): it would hardly leave 0.
- **Lava** fills canyons and buries mesas, as it does mountains.

| World | Canyons, as written | On its planet | Deepest found | Widths, most | Mesas |
|---|---|---|---|---|---|
| Cradle | 2,200 m, 16 km | the same | 1,900 m | 8 to 22 km | 300 m |
| Ember | 4,000 m, 40 km | 10,600 m, 106 km | 6,600 m | 45 to 147 km | 800 m |
| Thimble | none, as the Moon | | | | |

About an eighth of the land is well inside a region, and there a fifth (Cradle)
or a seventh (Ember) is canyon and a sixth mesa. Walls: half are under 13
degrees on Cradle and 8 on Ember, one in a hundred over 55 and 39, the steepest
63 and 46; mesas' sides reach 63 and 46 (craters and hills included).

Strata is a fifth thing a biome's rule may ask for: 1 in a canyon, falling to 0
a little past its rim (`CANYON_EDGE`), and on mesas; 0 elsewhere. It is as much
less as the region is fading out: below half, canyons keep the biome around. Cradle's is
`canyon_rock`, after snow, Ember's `pale_rock`, after frost and lava. The
nearest to Hamlet is about 200 km off.

The C++ heights and the shader have the same canyons (`height_field_test`,
`biome_shader_test`: slopes within 0.3 degrees of the CPU's on walls, floors,
mesas and regions' edges). On the graphics card they cost 2.3 to 3 ms more of a
2560 x 1080 frame in canyon country (Cradle 6 ms to 9, Ember 8.5 to 11, the
ground alone) and about 1 ms away from it; the dearest view measured, in
Cradle's mountains, went from 11.4 ms to 12.7. `art/previews/canyon_<world>.png`
shows one of each world's deepest from above.

### What it gives

Shares of each world, over 3,000 points spread evenly (`biome_test.gd`):

| World | Biomes |
|---|---|
| Cradle | ocean 33%, snow 12%, steppe 9%, forest 8%, rock 8%, desert 6%, grassland 5%, tundra 4%, savanna 3%, taiga 3%, shallows 2%, canyon rock 2%, jungle 2%, sea ice 1%, beach and swamp under 1% |
| Ember | red sand 75%, red rock 16%, frost 6%, pale rock 2%, lava under 1% |
| Thimble | dust 42%, dark rock 42%, mare 16% |

`godot/tools/biome_maps.gd` draws each world on a whole-planet map,
`art/previews/biomes_<world>.png`, its heights shaded
(`heights_<world>.png`), side views across its highest mountains
(`profile_<world>_200km.png`, heights 5 times taller, and `_20km.png`, to
scale), 600 km of it from above (`closeup_<world>.png`), its largest volcano
(`volcano_<world>.png`) and one of its deepest canyons
(`canyon_<world>.png`). Its maps spin about another axis than the game's
planets, so their frost, snow and belts lie elsewhere.

Each biome also says which plants and rocks stand on it, and how many on a
hectare (step 3, below).

### Cost

A height, all layers, on the developer's PC (measured 2026-12-19, over 3,000
points in GDScript and 100,000 in C++ (`BiomeMap.heights()`), spread evenly;
less with detail, which leaves out the finest layers):

| World | GDScript (microseconds) | C++ (microseconds) |
|---|---|---|
| Cradle | 105 | 2.5 |
| Ember | 143 | 3.1 |
| Thimble | 201 | 3.6 |

Craters are most of the difference between worlds ("Craters", above). The
game uses the C++ heights; GDScript only when the extension is not built.

On the graphics card, each pixel works it out for itself ("Drawing", below).
Each pixel's sample adds 22 octaves for mountains and hills: from
400 km up, a frame took 1.70 ms against 1.62 without them (measured before
gravity scaling and craters; craters add about 3 ms more, and canyons and mesas
1 to 3: above).

Nearly all of the ground's time is that formula, for the pixels lit by their own
slope. Each gradient noise picks a direction at the 8 corners of its cube, up to
50 noises a pixel, 6 of them the rain shadows' on Cradle (the climate's 7 are value noise and pick none). Reading it
from a table (`BIOME_WAYS`), not choosing it by `if`s, takes 20 to 40% off the
ground's time and draws the same picture. The ground alone, 2560 x 1080, 800 m up, on
the developer's PC (RTX 3060 Laptop, 2026-12-19); this document's other times on
the graphics card are from before the table:

| View | By `if`s | From the table |
|---|---|---|
| Cradle: plain, mountains, canyon | 8.6, 13.4, 10.0 ms | 5.5, 8.9, 6.5 ms |
| Ember: plain, mountains, canyon | 10.4, 13.3, 13.5 ms | 7.6, 9.6, 9.5 ms |
| Thimble: plain, mountains | 11.4, 14.7 ms | 9.1, 10.6 ms |

Of what is left, craters take 3 to 5 ms on Ember and Thimble, continents up to 2
and the climate about 1. Fading fine shapes out sooner saves almost nothing, nor
does skipping the craters' empty cubes.

## Drawing (step 2)

- **Planets name their world**: `"biomes": "cradle"` in the planets' data
  (`orbits.md`). A planet without one is drawn in its one colour, as before.
- **On the graphics card** (`godot/biome.gdshaderinc`): the same formula,
  written again as a shader, the small program the graphics card runs for each
  pixel. Every pixel works out its own biome, so edges stay sharp at any
  height, with no wait.
  - `BiomeMap.shader_values()` gives it the seed's values, the world's settings
    and the rules, as plain numbers; `godot/biome_look.gd` makes the material.
    At most 24 rules a world (`biome_test.gd` checks the data): with more, the
    first 23 and the last, which meets everything, are drawn, and it is
    reported.
  - The hash is the same bit for bit (32-bit sums and products on both). The
    rest is in single precision, so a point exactly on an edge may tip the
    other way. `tests/biome_shader_test.gd` compares the graphics card with the
    CPU, pixel by pixel. It needs a graphics card, so it runs in a window.
    - Each world's whole map, about a tilted axis, with all layers and with
      100 and 400 km of detail: at most 2 of 64,800 pixels differ.
    - A sphere placed as planets are (`biome_own`, `biome_detail`: turned,
      anchored, detail from the pixels): under 1% differ, on edges, as the
      mesh is flat between vertices; turned the wrong way, 77% would.
  - On the ground, the anchor (6,371 km from the centre) is in single
    precision, so biome edges there fall on a grid of about half a metre, and
    may shift by that much when the ground is rebuilt. Biomes are tens of km
    across, so it does not show.
  - The CPU formula stays the truth for game rules (plants, step 3); the
    shader only draws.
  - Shapes finer than about two pixels are faded out (`detail`), or they would
    flicker.
- **Patches**: lighter and darker patches in the vertex colours shade the
  biomes, stored at half their light (a mesh keeps colours from 0 to 1 only)
  and doubled by the shader.
- **From afar** (`godot/biome.gdshader` on the planet's sphere): patches at 0.6
  of a plain planet's. The sphere is
  drawn turned so that its poles are on the spin axis, on the polar ice, where
  its vertices bunch.
- **Near the ship** (`godot/ground.gd`): the same shader on the ground's rings,
  anchored at the point under the ship; the vertex colours give the patches.
  A rebuild takes about 15 ms, as plain ground.
- Before the shader (in `6019f33`), the CPU coloured the sphere's vertices,
  78 km apart on Cradle, on another thread for about 5 s: from a few hundred
  km up, biome edges showed as steps.

## Plants and rocks (step 3)

### The kit (`art/blender/plants/kit.py`)

Twenty kinds, made from numbers in a Blender script, exported as `.glb` to
`godot/assets/models/plants/`, with a preview (`art/previews/plants_kit.png`):

- trees: conifer (12 m), broadleaf (10 m), palm (9 m), acacia (6 m), cactus
  (3.5 m), spruce (14 m, narrow, for taiga), swamp tree (11 m, its foot spread
  on roots, moss hanging from its crown), dead tree (7 m, bare);
- small plants: shrub, bush (low, for cold ground), grass (a tuft), dry grass
  (straw-coloured), sagebrush (grey-green), reeds (1.8 m), fern;
- rocks: boulder, slab, spire, pebbles; and ice block (broken, tilted slabs),
  which takes half its ground's colour as they do.

Six trees also have a simple model, `<kind>_far` (5 to 16 triangles), for
"Trees from afar".

Each is low-poly and faceted, 7 to 128 triangles, in flat colours
(`docs/art.md`): the game draws thousands of each. Materials are named, `bark`,
`leaves`, `cactus`, `sage`, `rock`, `ice`, and, seen from both sides, `blade`,
`straw` and `reed`. The origin is at the
foot; parts go a little below the ground, so that a leaning copy does not float.

### The formula (`core/biome_scatter.gd`)

Nothing is stored: the same things stand in the same places every time.

- **Cells.** The ground is cut into cells about 50 m across, on a "cube
  sphere": each direction from the centre belongs to one of the six faces of a
  cube round the planet, and on each face the two angles across it are cut into
  equal steps. Cells are nearly square everywhere, with no pole where they
  bunch.
- **A cell's things.** From the cell's own seed (the world's seed, the cell, the
  biome and the kind, through `Seeded`), a random number generator draws how
  many of each kind stand there (the biome's number per hectare times the
  cell's true area, the fraction by chance), then for each thing where it
  stands, its size, turn, lean and shade. Every number is drawn whether the
  thing is kept or not, so one thing's fate never changes the next's. Trees of
  5 m or more are found another way ("Trees from afar").
- **Where biomes meet.** Biomes are sampled at the cells' corners only (one
  sample of the formula each, about 170 for a rebuild). A thing takes one
  corner's biome by chance, the nearer corner the likelier; so edges blend
  over a cell instead of showing its square.
- **Places**: nothing stands inside them (`places.md`).
- `near(x, y, z, avoid)` gives everything within its kind's reach of the point
  of the ground under (x, y, z), by kind, as numbers in double precision.

### Drawing (`godot/ground.gd`)

- One MultiMesh for each kind: one node draws all the copies of a model, each
  placed by its own transform, with its own colour.
- Below 1000 m only; once shown, they go above 1100 m, so that hovering at
  1000 m does not flicker. Each kind is drawn within its `reach` (grass and pebbles
  80 m, shrubs 120 m, trees and rocks 300 m), and shrinks to nothing over the
  last quarter of it, so that the edge does not show as a ring; but for trees
  also drawn from afar, which stay whole.
- Found again after 20 m of travel, on a worker thread (`WorkerThreadPool`):
  that takes up to 60 ms in a jungle, 13,500 things. The old ones stay shown
  until the new are ready; a search no longer wanted (the ship climbed, or
  changed planet) is not waited for, its finds dropped. Models are loaded on the main thread, when the
  planet changes, as a worker may not load files.
- Plants keep their model's colours, lighter or darker by up to 15%. Rocks take
  half their ground's colour, so that they are red on Ember.
- Small kinds (reach under 150 m) cast no shadow.
- Frame time on the developer's PC: 60 frames a second everywhere, flying at
  120 m/s at 6 m over the jungle included.
- Plain planets (without biomes) have no plants or rocks.
- Plants and rocks are decoration: one walks and lands through them.
- **At the shore**: biomes for plants come from cell corners 50 m apart, so in
  a cell with a corner in the sea, each thing's own place is checked and those
  in the water are left out. Trees of the far kinds, near or far, do not grow
  in such a cell at all, as the far ones know nothing of the shore between
  corners: none within up to 50 m of the sea (100 m seen from over 1 km).

Previews (6 m up): `art/previews/plants_<biome>.png` for desert, savanna,
forest, jungle, swamp, taiga, steppe and sea_ice.

### Trees from afar (`godot/far_trees.gd`, step 15)

Trees of 5 m or more are drawn from where the plants end (300 m) out to 5 km,
and past that the ground itself is drawn with forests on it (below). Finding
each tree that far would take seconds, so cells are found instead, and the
graphics card spreads the trees in them:

- **Cells** (`BiomeScatter.far()`): the plants' own 50 m cells, each with how
  full of each kind its four corners are, by their biomes. Between the corners
  the share changes evenly, so forests thin out over a cell, as plants do. A
  place's cells, and those touching it, have none.
- **Three rings** (`RINGS`): cells of 50 m, then 100 m and 200 m, with as many
  trees in each, larger: as much green for a quarter of the trees. Each ring
  takes over gradually (600 to 1000 m, then 1500 to 2600 m), and the last is gone
  from 2600 to 5000 m. Distances are straight from the ship, so from higher up
  only the larger trees are drawn; never among the plants, while those are.
- **One copy a cell** (`far_trees.gdshader`): each kind has one mesh holding a
  full cell of simple trees (`BiomeScatter.clump()`). The shader moves, mirrors,
  turns and resizes them by four numbers of the cell's own, and hides those past
  how many the spot should have. Larger trees are lit as if they were not
  flattened, or their ring would show paler.
- **The same trees as the plants**: near the ship, `near()` stands trees of
  these kinds from the same clumps and numbers, in double precision, so each is
  in the same place, as big and turned the same: coming nearer, a tree only
  gains detail. The simple ones start just before the true ones end, both at
  full size. That is measured from where the plants shown were found, not from
  the ship, which at 120 m/s is up to 80 m further on. Coming down, they stay
  under the ship until its plants are there.
- **No holes at speed.** Each ring's cells are found all the way in, and a ring
  is drawn wherever the finer one is not, so when a fast ship leaves the small
  cells behind the larger ones show, then the ground's own forest. Cells are
  found ahead of the ship, by how far it went during the last search. (At first
  a bare circle opened under the ship from about 1000 m/s.)
- Found on a worker thread, again after 150 m: 2 to 2.6 s the first time,
  0.5 s plus the new corners after. No shadows.
- Above 1000 m, where the plants go, these trees stand right under the ship too.
- **On the ground as drawn.** Cells are found at 0 m; the shader then raises
  each tree to the raised ground's surface at that moment, blends between its
  levels included. It reads the heights that ground was built with, a small
  picture for each level (65 x 65 points). (At first trees stood on a surface
  stretched between their cell's corners, up to 200 m apart: on steep ground
  whole ridges were left bare as the ship came nearer, their trees underground.)
- **Known limit**: far cells touching a place have no trees, so within about 70
  m of its edge they come in with the plants, at 300 m.

### Forests on the ground (`godot/canopy.gdshaderinc`)

Where no trees are drawn, up to space, `biome.gdshader` draws the forest as a
texture on the ground. Each pixel works out its own, so it is there at any
height and any speed.

- **Treetops** from noise 9 m across, groves of 36 m, and thicker and thinner
  parts of 700 m. Trees hide as much ground as their crowns' areas say, more at
  a slant, whether few or many (the noise's level is set for it); the gaps
  show the biome's own colour.
- **Light**: one sees the sides of crowns that face the eye, so a forest is
  darker looking towards the sun, as its trees are.
- Layers too fine for a pixel are left out, so it does not flicker; from space
  only the trees' mean colour is left.
- Treetops stay in place as the ground is rebuilt: the finest layers repeat
  every 9216 m, and where the anchor is in them is worked out in double precision.
- Never within 150 m of the ship (wholly from 400 m).
- **Known limit**: these are not the trees that are drawn nearer: they blend
  from one to the other. The thicker and thinner parts are only in the texture.
- **Known limit**: it is up to a fifth darker than the trees over the jungle.
- **Known limit**: from more than 5 km, a place in a forest has no clearing: the
  ground does not know of it.

**Cost** (RTX 3060 Laptop, 2560x1080): the texture up to 1 ms a frame where it
fills the view, the trees up to 3 ms more. A whole frame over forests takes 6
to 12 ms.

Tested by `tests/far_trees_shader_test.gd` as well, in a window. Previews:
`art/previews/plants_forest_high.png`, `forest_from_2000.png`,
`forest_from_6000.png`.

## The sea (step 16)

A biome with `"water": true` (Cradle's ocean and shallows; not sea ice) is
drawn as water by the ground's own shader (`biome.gdshader`, with
`water.gdshaderinc`). The drawn surface stays flat at 0 m: the rest is colour
and light. Ember and Thimble have none.

- **Depth.** The formula still knows the true seabed under each pixel. Its sand
  shows through, dimmed by the water's depth, red first: sand, then turquoise,
  then the ocean's colour. Cradle's coasts are gentle (10 m deep some 1 to 5 km
  out), so clear water goes far. The shallows' own colour is only for maps.
- **Waves** (`godot/sea.gd`): 12 plane waves, 1.8 to 71 m long, whose ways are
  spread all round in the planet's own coordinates: any ground on the planet
  has about as many, with no seam. Each runs at its speed on deep water. They
  only tilt the light. Where each one is at the ground's anchor is worked out
  in double precision, so that they stay in place when the ground is rebuilt.
  Waves too short for a pixel are left out, and widen the sun's glint instead.
- **Sky and sun**: the surface sends back the sky's colour (2% straight down,
  nearly all at a slant, less on a rough sea), dark at night; and the sun, half
  as bright as real water would, which burns out the picture.
- **Surf**: foam washes in and out at the edge, and faint lines run in over the
  last 1.2 m of depth. Its edges are soft, as the depth in single precision
  is only good to about half a centimetre.
- **From space** the planet's sphere has the same colours and glint, no waves.
- A place's terrace built out over the sea is sand, not water.
- **Cost**: none that could be measured on the developer's PC (2560 x 1080,
  up to 0.8 ms either way between runs).
- **Limits**: waves have no height, so none stand out against the horizon;
  nothing is seen under the surface but the sand's colour.

Tested by `tests/sea_test.gd` and `tests/biome_scatter_test.gd`. Previews:
`art/previews/sea_shore.png`, `sea_coast.png`, `sea_space.png`.

## In the sea (step 17)

- **Where**: where the formula's ground is below 0 m, its biome is water (not
  sea ice, which is solid at 0 m) and no place's terrace is built over it.
  `Planet.water_depth()` says how deep it is there. `Planet.ground_height()`
  still stops at 0 m: AI pilots, cannon shells and cruise treat the sea as
  ground.
- **The ship** rests on floats or stands on the bottom: `landing.md`.
- **On foot** (`surface.md`): around a landed ship, the ground one walks on
  (`core/local_ground.gd`) goes down to the seabed, with `water_at()` above
  it. Water or ice is told apart every 128 m there.
- **Things** float or sink by their own weight and size: `surface.md`.
- **Limits**: the sea is flat and still, so nothing rocks. What is under the
  surface is not drawn: the legs end at it, and a sunken block disappears.
  There is no diving and no splash.

Tested by `tests/water_test.gd` and `tests/water_scene_test.gd`. Previews:
`art/previews/sea_afloat.png`, `sea_swim.png`, `sea_shallows.png`,
`sea_objects.png`.

## Data (`data/biomes.json`, checked by `core/biome_rules.gd`)

- `biomes`: each biome's `colour`, and `plants`: each kind that stands on it,
  and how many on a hectare (at most 2000); optionally `water`: true for the
  sea ("The sea", above), only where the rules' `height` ends at 0 m or below.
- `kinds`: each kind's `reach` (m, how far from the ship it is drawn, at most
  2000), `size` [smallest, largest] (times its model's), `lean` (degrees at
  most, up to 45), `ground` (true: takes its ground's colour, as rocks),
  `height` (m, its model's) and `trunk` (m, its trunk's radius in its model; 0
  for none). A kind with a trunk is a tree: towns plant it too (a dead tree is
  given none, so they do not), and one of 5 m or more needs a `<kind>_far` model
  as well. Each kind is a model, `godot/assets/models/plants/<kind>.glb`.
- `worlds`: each world's `seed`, `land` and `weather` (m, the sizes of
  continents and of wet and dry regions), `height` [lowest, highest] (m, of
  the continents), `mountains` {`height` (0 to 20,000 m), `ranges` (at least
  10 km), `ridges` (at least 5 km)}, `hills` {`height` (0 m up to a quarter
  of the highest), `size` (at least 1 km)}. Finer sizes would be past what the
  graphics card's single precision can draw,
  `sea` (-1 to 1, raises the land), `equator` and `poles` (degrees C at 0 m),
  `wet` (0 to 1), `belts` (0 to 0.5), optionally `built` (above 0 to 1, 1 if
  left out), optionally `craters` {`largest` and `smallest` (m, the widest
  crater of the largest size and of the finest, each size's craters half to
  all as wide as its widest: `smallest` at least 200, `largest` at most
  500,000 and the planet's radius, at most 10 sizes halving from one to the
  other), `share` (0 to 1, of cubes holding one), `fresh` (0 to 1)}, optionally
  `volcanoes` {`count` (1 to 8), `height` (above 0 to 20,000 m) and `width` (at
  least 10 km and 10 times the height), the largest's, `cliff` (0 to 0.3, the
  share of the height that is a cliff round the foot)}, optionally `badlands`
  {`regions` (m, the size of canyon country, at least 10 km), canyons' `depth`
  (above 0 to a quarter of their width) and `width` (at least 5 km), `mesas`
  (m, their height, 0 to 0.015 of `spread`) and `spread` (at least 5 km)},
  optionally `climate` {`noise`, `inland` and `shadow` (0 to 1) and `reach` (0 to
  2,000,000 m): "Where rain goes"}, optionally `clouds` {`base` and `top` (m
  above the land's broad height, whatever the gravity, `top` at least 200 above `base` and at most
  20,000), `cover` ([driest, wettest], 0 to 1,
  how much of the sky)} (`atmosphere.md`, "Clouds"),
  and `rules`, each with a `biome` and optionally `height`, `temperature`,
  `moisture`, `lava` and `strata`.
  Heights and sizes are as under Earth's gravity ("Gravity").

Each world's seed is 0 to 4294967295. A biome named twice is read once (JSON
keeps the last). The rules keep their own copy of the data.

A planet names its world with `"biomes"` in the planets' data.
