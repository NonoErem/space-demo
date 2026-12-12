# Biomes

Status: step 1 of 4 built: the formula and its test. Nothing in the game uses it
yet: planets are still drawn in one colour each.

## The idea

A planet's ground is a formula, like towns (`towns.md`) and people
(`population.md`). For any point of its surface, the formula gives its height,
temperature and moisture, and from them a biome: ocean, forest, desert, snow...
Nothing is stored. The same seed always gives the same planet, and new biomes or
worlds are data, in `data/biomes.json`, with no code.

## Steps

1. [x] **The formula** (`core/biome_map.gd`, `core/biome_rules.gd`,
   `data/biomes.json`) and its test (`tests/biome_test.gd`).
2. [ ] **Colours**: the ground near the ship coloured by biome, with soft edges;
   each planet seen from orbit drawn with a map from the same formula.
3. [ ] **Plants and rocks by biome** near the ship.
4. [ ] **Hamlet**: the town must stand on fitting ground. Today it falls in
   desert (on the equator, 440 m, 26 degrees C, dry): either a place may ask
   for a biome around it, or the formula's choice stands.

Not planned yet: real hills and water. They change the solid ground, landing
and flat towns; heights are colours and plants only until then.

## The formula (`core/biome_map.gd`)

### Noise

Height, moisture and a little of the temperature come from **noise**: a smooth
field that looks random, the same every time for the same inputs.

- **Value noise.** Space is cut into a grid of cubes. Each corner gets a number
  from -1 to 1 from a hash of its place and the world's seed (`Seeded.mix`).
  A point blends the eight corners of its cube, with a curve whose slope is
  zero at the corners (6t^5 - 15t^4 + 10t^3), so the field has no creases.
- **Octaves.** Layers of noise are added, each twice as fine and half as
  strong: continents, then regions, then smaller shapes. Height takes 7,
  moisture 4, temperature 3. Each octave hashes with its own value of the
  seed, so that none repeats another.
- **Contrast.** Added layers mostly stay near the middle, so the sum is
  stretched by 1.7 and cut at -1 and 1: deep seas, peaks and deserts are seen.
- **Doubles.** The point is the direction from the planet's centre times the
  radius over the size of a feature. It is computed in double precision, so a
  metre stays exact on a planet thousands of kilometres across. Godot's own
  noise works in single precision.

### Height, temperature, moisture

| | From |
|---|---|
| Height (m) | noise at the size of continents (`land`), raised by `sea`, then from -1 to 1 onto `height` [lowest, highest], with 0 m at 0 |
| Temperature (degrees C) | `poles` + (`equator` - `poles`) x cos(latitude), 6.5 colder each km above 0 m, and up to 4 either way from noise |
| Moisture (0 to 1) | `wet`, plus `belts` x cos(6 x latitude) (wet at the equator and 60 degrees, dry at 30 and the poles, as winds make them), plus noise at the size of `weather` up to 0.935 either way, cut to 0 to 1 |

Latitude is measured from the planet's spin axis. Both the cosine of the
latitude and cos(6 x latitude) are worked out with only sums, products and a
square root (32c^6 - 48c^4 + 18c^2 - 1), which give the same last digit on
every machine; sin and cos may not. So the same seed gives the same planet
everywhere, down to points on a rule's edge.

A direction of zero length has no point: it is reported, and gives 0 m,
0 degrees and dry.

### Biomes

Each world lists rules in order. A point takes the biome of the first rule it
meets. A rule may give a range for height, temperature and moisture, both ends
included, and `null` for an end with no limit; the last gives none, so every
point has a biome.

Cradle's, in order:

| Biome | When |
|---|---|
| ocean | below 0 m |
| beach | 0 to 30 m, above 2 degrees |
| snow | -6 degrees or colder |
| rock | above 2,600 m |
| tundra | 1 degree or colder |
| desert | moisture 0.28 or less, 16 degrees or warmer |
| savanna | moisture 0.42 or less, 21 degrees or warmer |
| jungle | moisture 0.62 or more, 22 degrees or warmer |
| forest | moisture 0.52 or more |
| grassland | anything else |

Ember: frost at -65 degrees or colder, red rock high up or where wet, red sand
elsewhere. Thimble: dark rock high up or where wet, dust elsewhere.

### What it gives

Shares of each world, over 3,000 points spread evenly (`biome_test.gd`):

| World | Biomes |
|---|---|
| Cradle | ocean 37%, grassland 20%, forest 15%, rock 10%, snow 8%, desert 3%, tundra 3%, jungle 2%, savanna 1%, beach under 1% |
| Ember | red sand 77%, red rock 14%, frost 8% |
| Thimble | dust 47%, dark rock 53% |

`godot/tools/biome_maps.gd` draws each world on a whole-planet map,
`art/previews/biomes_<world>.png`.

Each biome also says how many trees and rocks stand on a hectare, for step 3.

### Cost

About 85 microseconds a point. A map of a whole planet of 360 by 180 points
takes about 5 s, so step 2 must sample a coarse grid, keep what it made, or work
in the background.

## Data (`data/biomes.json`, checked by `core/biome_rules.gd`)

- `biomes`: each biome's `colour`, `trees` and `rocks` per hectare.
- `worlds`: each world's `seed`, `land` and `weather` (m, the sizes of
  continents and of wet and dry regions), `height` [lowest, highest] (m),
  `sea` (-1 to 1, raises the land), `equator` and `poles` (degrees C at 0 m),
  `wet` (0 to 1), `belts` (0 to 0.5), and `rules`.

Each world's seed is 0 to 4294967295. A biome named twice is read once (JSON
keeps the last). The rules keep their own copy of the data.

A planet does not name its world yet: step 2 adds that to the planets' data.
