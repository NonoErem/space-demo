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

## Clouds

Drawn only: they change nothing in flight or in combat.

1. [x] Clouds with thickness, one way from every height
2. [ ] Following the climate, drifting with its winds
3. [ ] From space: large bands and swirls
4. [ ] Their shadows on the ground

- **Where**: a world's `clouds` in `data/biomes.json` (`biomes.md`): the layer
  they are in and how much of the sky they hide. Cradle's are from 1.5 to 3 km
  above 0 m and hide about half. A planet without air has none.
- **How** (`godot/clouds.gdshader`, `godot/clouds.gd`): over the whole screen,
  each pixel walks along its line of sight through the layer, adding up the
  cloud it crosses (ray marching), and stops at what is drawn there already.
  There is one way from the ground, inside, above and in orbit, so nothing
  changes on the way.
  - The clouds are a repeating block of noise (96 points a side, made at the
    start) read at three sizes: 97 km (cloudier parts of the sky), 11.3 km (the
    clouds) and 2.1 km (their edges). It is turned off the planet's axes, or the
    ground would cut it along a side and show the same clouds in rows.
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
- **Cost**: at 2560 x 1080 on the developer's PC (RTX 3060 Laptop): 2 to 2.5
  ms looking at the horizon from the ground, 1.6 looking up, about 2.3 from 6
  and 30 km up. The limit aimed for is 3; looking level low in the layer (1,700
  m) it takes 2.5 to 3.4, by the way one looks. Working out the light less deep
  into each cloud saves 0.3 of it, but shows as lines in their shading.
- **Limits**
  - The layer is above 0 m, not above the ground: highlands over 3 km have
    clear skies.
  - From about 1,000 km up the block of noise shows as a pattern (step 3).
  - The sea does not reflect them, and they cast no shadow (step 4).

Tested by `tests/clouds_test.gd` and, in a window, `tests/clouds_shader_test.gd`.

## Not included

Re-entry heating, damage, wings and lift, wind, rain and storms, fog, and a hazy
look on distant ground.
