# Atmosphere

Cradle has air. Ember and Thimble do not.

| | Cradle |
|---|---|
| Top | 12 km above the surface |
| `terminal_speed` | 130 m/s |
| Fall from high up, near the ground | about 150 m/s |

Values are in `godot/data/planets.json`: `atmosphere_height` and
`terminal_speed`, given together, on a body with gravity. An orbiting body's air
must fit inside its influence (`orbits.md`).

## Rules

- Density is `(1 - altitude / height)^2`: 1 at the ground, 0.25 half way up, 0
  from the top.
- Unassisted flight is slowed by `drag x density x speed^2`, against the
  velocity, with `drag = surface gravity / terminal_speed^2`.
- The air turns with the planet, and drag is against the speed through it.
- Assist and cruise are not affected: the engines hold their speed.
- At orbit speed the drag is large, so a path dipping well into the air does
  not stay an orbit.

## Orbit guide

- It climbs towards 3 km over the top at any speed (up to 400 m/s), easing off
  as it gets there. At rest in the air that means nose 60 degrees up.
- It advises starting above 14 km, and says when the ship is still in the air.
- Reaching orbit speed with the low point still in the air, it carries on, up to
  1.25 times that speed, before saying the path dips too low.
- Resuming it when already near orbit speed in or just above the air can still
  fail; climb higher with assist and start again.
- A path counts as an orbit only if it stays above the air.
- The lowest and highest points ignore drag; ends inside the air are marked.

## Display

Inside the air the sky turns blue on the way down, darker where the sun is
below the horizon. From outside, a haze rings the planet
(`godot/haze.gdshader`). It is bright on the sunlit side and fades out on the
way down, as the sky fades in. The screen shows the air density as a percentage.

## Sunlight and night

The sun's light would pass through planets, and shine on walls from below the horizon.
`godot/core/sunlight.gd` works out how much of it reaches the ship, 0 to 1, and `main.gd`
dims the sun by it, together with the clouds' `shade` (below).

- **When it sets**: by the sun's height over the horizon, that of a sphere through the ground
  under the ship: level on the ground, lower from higher up (20 degrees from 400 km over
  Cradle).
- **Without air** it goes while the sun's disc sets, about half a degree on Thimble.
- **In air** a low sun is weaker: all of its light from 4 degrees over the horizon, none once
  it has set. Less so higher up; at the top of the air it is as without.
- Every planet and moon counts, so there are eclipses. One that looks smaller than the sun
  hides only its share of it.
- **Planets and moons** seen from the night side stay lit: their spheres are on render layer
  4 (`FAR_LAYER`), which a second light with the sun's direction and colour, never dimmed,
  has to itself. A sphere's own night side comes from its shape. The planet whose air the
  ship is in is lit as what is near the ship: all one sees of it from the night is dark too.
- Limits: mountains and buildings keep no sun off. All that is near the ship is in the ship's
  light, also a peak still in the sun; so is a station, however far. The light left at night is
  the same everywhere (`main.tscn`'s ambient light).

Tested by `tests/sunlight_test.gd` and `tests/sunlight_scene_test.gd`.

## Clouds

Drawn only: they change nothing in flight or in combat.

1. [x] Clouds with thickness, one way from every height
2. [x] Following the climate, drifting with its winds
3. [x] From space: large bands and swirls
4. [x] Their shadows on the ground

- **Where**: a world's `clouds` in `data/biomes.json` (`biomes.md`): the layer
  they are in and how much of the sky they hide where it is driest and wettest.
  Cradle's are from 1.5 to 3 km above the sea or the land's broad height and
  hide from about a fifth of the sky over deserts to three quarters over the
  wettest land and sea. A planet without air has none.
- **Over the land**: the layer rises and falls with the land's broad height: at
  each point of a coarse map, the middle one of it and the eight round it, 156
  km apart; up to 5.9 km on Cradle. Above 0 m instead, 48% of the land would be
  in the clouds or over them; so, about 1.5% is. Single mountains and volcanoes,
  which the broad height leaves out, stand up through them.
- **Climate**: as cloudy as `biome_map.gd` makes it moist.
- **Their map**: the broad height and the moisture are worked out once, 64 x 64
  points on each of a cube's six faces (156 km apart on Cradle), by a worker
  thread. The heights take 0.1 s, or some seconds without the C++ extension,
  with no clouds until then; the moisture and the first weather systems 5 to 8 s, with
  clouds as over middling land until then, which fade to the climate's in 2 s.
- **Weather systems** (`godot/cloud_systems.gd`): the largest shapes, hundreds
  to thousands of kilometres across, which make it cloudy or clear for hours to
  days on the ground. Bands of noise drawn out along the winds, and storms with
  the clouds wound round them, clear in the middle. They turn against the clock
  north of the equator, with it south. Each wind has its own, which turn with
  it. They change nothing where there are never or always clouds.
  - **Storms** (`godot/core/weather.gd`) form, grow, last and fade, in 2 to 6
    game days, each followed by another elsewhere in the same part of the sky, so
    that no two are ever over one another. There is room for 8 small ones 9 to 20
    degrees from the equator (320 to 510 km from the middle to where they fade)
    and 16 large ones at 36 to 57 degrees (570 to 1,080 km), once grown: they form at half that size. On average two
    thirds of their full strength is there.
  - **The bands** change shape too, wholly in about 6 days.
  - All of it comes from the world's seed and the time alone: the same moment
    always has the same weather, and nothing is saved.
  - They are drawn from a map of 256 x 256 points a face (39 km apart), which
    takes a worker thread about 1.5 s. It holds two moments 3 game hours apart,
    and the clouds go smoothly from one to the other; the map after is made
    meanwhile. At x1000 the moments are 10.8 s apart, so it keeps up. If time
    jumps farther, the clouds change to the new weather over a few seconds.
- **Winds**: the climate's (`biomes.md`, "Where rain goes"): from the east up to
  30 degrees from the equator, from the west to 60, from the east again to the
  poles; 12 m/s at the equator, less farther from it. In game time, so fast
  time drives them faster.
  - Each wind turns its own clouds round the planet's axis as one. With a speed
    for each latitude instead, they would be drawn out into streaks, more every
    hour.
  - Where two winds meet, over about 460 km, both winds' clouds count and pass
    through each other, each by the square root of its share: by the plain share
    there would be half as many (measured).
  - The three sizes of noise slide over one another at 1.5 to 2.7 m/s, so clouds
    change shape: their edges in some 13 minutes, wholly in about two hours.
- **Shadows**: on the land, the sea, plants and rocks near and far, and the
  planet seen from space. What stands in one keeps about 40% of its light: the
  sky's, and a third of the sun's, for clouds glow.
  - Where clouds are is worked out by the same code for them and their shadows
    (`godot/cloud_cover.gdshaderinc`), so the two match closely. Each pixel of the
    ground looks once at where its way to the sun crosses the thick of the layer.
  - They fall away from the sun, longer as it sets, and drift with the clouds.
    Mountains over the clouds have none, nor what faces away from the sun.
  - `clouds.gd` gives the clouds' values to the materials of the planet they are
    on, and turns the shadows off in those it leaves.
  - Near plants and rocks have a shader of their own (`godot/plant.gdshaderinc`)
    that looks as their models' material does. With that one they stayed bright
    in a dark forest, in a disc 290 m round the ship.
- **How** (`godot/clouds.gdshader`, `godot/clouds.gd`): over the whole screen,
  each pixel walks along its line of sight through the layer, adding up the
  cloud it crosses (ray marching), and stops at what is drawn there already.
  It is the same from the ground, inside, above and in low orbit, so nothing
  changes on the way.
  - From space, where a pixel is wider than the clouds are thick (from 0.7 km
    wide, wholly from 1.8 km: about 500 to 1,300 km up), they are drawn flat
    instead: one point for each pixel, hiding as much of it as the noise too fine
    to see is likely to. As many clouds as walked through (measured in the
    test), without specks, and nearly free.
  - The largest noise fades out as a pixel gets 2 to 7 km wide, leaving the
    weather systems alone: it repeats, and showed as a weave.
  - Towards the planet's edge they fade into the haze, as one looks through more
    air.
  - The clouds are a repeating block of noise (96 points a side, made at the
    start) read at three sizes: 97 km (cloudier parts of the sky), 11.3 km (the
    clouds) and 2.1 km (their edges). It is turned off the planet's axes, or the
    ground would cut it along a side and show the same clouds in rows.
  - Outside the layer, a step is as long as the layer cannot be nearer than,
    from the height left and how steeply the line of sight and the land's broad
    height go; where it gets in, the walk goes back to the layer's edge. It ends
    once the line cannot meet the layer again.
  - Steps are long in clear air and short near and in a cloud, longer farther
    away, and never over a twelfth of the way through the layer: from 30 km up
    they jumped right over it. On entering a cloud the walk goes back to its
    side and steps on from there; from wherever the steps fell, they showed as
    lines across it.
  - It starts with the cloud the eye is in, if any, and its last step ends right
    on what is seen, so that near things fade evenly in a cloud.
  - A line of sight that dips under the layer and over the horizon goes on into
    it again on the far side.
  - Light: how much cloud is 150 and 550 m towards the sun.
  - A planet's radius is too long for the graphics card's single precision, so
    heights are worked out from the ship's own, in double precision
    (`clouds_test.gd`).
  - Far planets are drawn nearer and smaller (`view_math.gd`); the walk is at
    true distances, so what it stops at is scaled back.
  - Drawn after the stars and the haze, before anything else one sees through
    (engines' flames, portals), by `render_priority`.
- **Cost**: at 2560 x 1080 on the developer's PC (RTX 3060 Laptop): 2 to 2.5 ms
  looking at the horizon from the ground, 2.5 looking up, 2.6 to 3 from 6 and 30
  km up (about 3.5 where two winds meet). The limit aimed for is 3; looking
  level in the layer it takes 2.5 to 4.6, by the way one looks and how cloudy it
  is. The climate and the winds are 0.1 to 0.2 of it, following the land 0.3 to
  0.6, the weather systems up to 0.3, the shadows up to 0.5. From space it falls: 3.4 from 400 km, 1.5
  from 1,000, 0.3 from 1,500 and higher. Working out the light less deep into
  each cloud saves 0.3 of it, but shows as lines in their shading.
- **Limits**
  - Far clouds show faint level lines through the zoom, from the steps' length.
  - Storms go round the planet with their wind, and lie over whatever land it
    takes them to: land neither feeds nor weakens them.
  - They come from noise, not weather: none gathers against a mountain or over
    a coast by itself, and the climate they follow is 156 km coarse.
  - The sea does not reflect them.
  - Buildings, towns' trees, people and ships are all in the shade that is over
    the ship, not each in its own (Weather, below).
  - The shadow darkens a material's colour, so the sky's light on it too. If the
    sun is one day made to cast shadows, what is already in one would get too
    dark under a cloud.

Tested by `tests/weather_test.gd`, `tests/clouds_test.gd`,
`tests/rain_scene_test.gd` and, in a window, `tests/clouds_shader_test.gd`,
`tests/cloud_shadows_test.gd`, `tests/rain_test.gd`,
`tests/rainfall_test.gd` and `tests/wet_test.gd`.

## Weather

Worked out from the seed and the time, like the clouds. It changes only how
things look, not flying or fighting.

1. [x] Storms that form, grow and fade (above)
2. [x] Rain clouds: one rule for where it rains, darker clouds, and curtains of
   rain under them seen from far away
3. [x] Being in it: rain or snow round the player, not indoors, with dimmer light
   and a shorter view, also for the ship, people and buildings
4. [x] Wet ground, darker and shinier, which dries

**Where it rains** (`rain_at()` in `godot/clouds.gd`, `cloud_rain()` in
`godot/cloud_cover.gdshaderinc`: the same formula twice, for the processor and the
graphics card): where it is cloudiest, by the noise that makes the clouds, the
climate's moisture and the weather systems. A single cloud counts a third as much
as how cloudy it is all round, or rain would stop and start every few minutes as
clouds pass. Showers last some 17 minutes. Measured: about 9% of the time in Hamlet
(over 30 days), 2% where the climate is driest, 21% where it is wettest.

**How it is drawn** (`godot/clouds.gdshader`):

- Rain clouds are up to 72% darker, but for their tops: from space they look like
  the rest.
- Below them, curtains to the ground, in streaks, trailing behind their cloud with
  the wind. They hide half of what is behind 1.7 km of the hardest rain. None is
  drawn farther than 70 km from the ship.
- Each frame a small map of the rain round the ship is drawn first
  (`godot/rain_map.gdshader`, 256 x 256 points, 550 m apart), and each pixel looks
  up to 40 points of it along its line of sight, in 8 steps. Working out the rain for each of
  them instead cost 1.3 to 1.8 ms; this costs about 0.4 (2560 x 1080, RTX 3060
  Laptop).
- Limits: above the clouds' layer between two parts of it, on the way past the
  horizon, there is none. Near and far it is all as much rain or snow as at the ship.

**Being in it.** Ten times a second `clouds.gd` works out the weather at the ship
(`_look_up()`, 0.15 ms), and follows it within a second or so:

- `raining`: how hard, by `rain_at()`, from where the drops left their cloud.
- `snowing`: how much of it is snow: all under 0 degrees C, none over 3, by the
  climate's temperature there.
- `shade`: how much of the sun's light the clouds keep off, by `shade_at()`, which
  is `cloud_shadow()` in `cloud_cover.gdshaderinc` for the processor: up to 65%, and
  78% where it rains hard.

`main.gd` dims the sun itself by `shade`, for what has no shadow of the clouds of
its own: the ship, people, buildings. Land, sea and plants do have one, for each
pixel: `cloud_kept()` allows for what is already taken (`cloud_dimmed`), so they are
no darker for it, and still in full sun where there is a gap in the clouds. It also knows
how much sun there is at all (`cloud_sunlit`), for clouds to cast no shadows at night. The view
is shorter by the curtains, which begin at the eye.

**Drops and flakes** (`rainfall.gd`, `rainfall.gdshader`): 24,000 at most, in a box
of 24 m round the camera that repeats, all worked out on the graphics card. They
stay over the ground as the ship moves, streak past in flight, and fade from 150 to
500 m/s, too fast to see. None falls through the ship's hull (its solid boxes; the
48 largest, with a warning if there are more; the starter has 16): it is dry inside and under
it. They lean forward with the wind, while the curtains trail behind their cloud,
as in reality: lower drops left it earlier.

- Limits: everything near the ship is in the ship's shade, also a building a street
  away in a gap in the clouds. Stations are dimmed with the sun. Trees,
  roofs and awnings keep no rain off.

**Wet ground** is worked out from the rain of the last 100 minutes, in 30 moments 200 s
apart: each lets the ground dry, then wets it where it rained then. So, like the
weather, it is the same whenever one comes back to a moment, and nothing is saved.
The hardest rain soaks it in some 4 minutes; half an hour after, a third of that is
left.

- `godot/wet_map.gdshader` draws it on a map round the ship, 256 x 256 points 1.1 km
  apart, made again every 20 s of game time or every km flown, at most four times a
  second. Showers leave trails on it, along the wind, which can be seen from the air.
  `wet_over()` in `clouds.gd` is the same for one place, on the processor.
- Land keeps 62% of its colour when soaked, plants and rocks 85%, and land shines a
  little at a slant. Not where it freezes: snow wets nothing.
- A town is as wet as its middle (`village_view.gd`, `WETS`): streets, pavements, the
  pad and roofs get darker and smoother, and `godot/wet_film.gdshader` adds the sky
  seen in them, most of it in puddles. The sky is only a colour, mostly the clouds'
  grey: nothing else is reflected.
- Cost: up to 0.2 ms at 2560 x 1080 (RTX 3060 Laptop), and 0.2 ms more in a frame that
  makes the map, with 2 to 3 ms of the processor's time.
- Limits: known up to 140 km from the ship, and not shown from space. Dry ground
  under the ship, trees and awnings gets wet too. Walls, towns' trees, the ship and
  people do not.
  Plants and towns go by the cold at the ship, land by its own. Nothing gets slippery.

Not planned: lightning, snow that settles, rivers that fill, sound.

## Not included

Re-entry heating, damage, wings and lift, wind that pushes, fog, and a hazy
look on distant ground.
