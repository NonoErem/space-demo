# Test report

Branch `claude/tester-report-90ba26` (code as on `feature/hull-pieces`), 2026-12-11.
Nothing in the game was changed; this file is the only edit.

## Summary

- Import, then all 60 test commands in `CLAUDE.md`: **all pass**, none printed
  `FAIL`, no leaked-resource warnings.
- Every `ERROR:` line in the test output comes from a test that feeds bad data
  on purpose (bad places, dialogue, systems, designs). One engine warning,
  `Exponent too high`, comes from `cruise_test` (an `inf` planet value being
  read); expected.
- No serious bug found. Three small real bugs, a few rough edges, and some
  things the tests cannot see yet (below).
- How I looked: read `core/` rules against `docs/systems/`, and wrote
  throw-away headless probes (not in the repo): 300 random ship designs through
  `ShipHull`, household and tie checks on random places, malformed design
  files, a time-warp drop, and the 51 skin models' sizes and triangle winding.

Ranked by severity. "Confirmed" means I reproduced it with a probe.

## 1. Households can be smaller than the data's minimum (latent)

- **Where:** `godot/core/population.gd:205-219` (`household_of`); the data check
  `population.gd:90-94` lets such data through.
- **Reproduce:** a place with `"household": [6, 7]` (or `[5, 8]`, `[4, 5]`,
  `[3, 4]`...) and a count over about 90. Probe: 400 random places, 243 had
  households below the minimum in the middle of the place, e.g. `[82, 2]` for
  min 6, max 7. Any `[1, n]` place is fine, so the shipped Hamlet (`[1, 5]`) is
  not hit.
- **What happens:** a block is split greedily. When 2 x max is cut into a first
  household of min..max, the rest can be too big for one household yet too
  small to split into two that reach min (14 = 6 + 8, and 8 cannot be 6 + 2).
  `largest - household_min + 1` goes zero or negative, `_pick` returns 0, and
  the household gets min people, leaving 2.
- **Should be:** the doc (comment at the top of `population.gd`, and
  `population.md`) says only the last household of the place may be smaller than
  `household[0]`.
- **Confirmed:** yes. Fix idea: choose a size that leaves a rest which can still
  be split (or is a single household within min..max), or make `problem()`
  refuse ranges where `2 * max` cannot always be split.

## 2. Game clock runs ahead of the simulation when time warp drops mid-frame

- **Where:** `godot/core/time_warp.gd:134-135` (`elapsed += total` before the
  steps) with the early returns at `:151-153` (portal) and `:155-156`
  (`_drop_if_blocked`).
- **Reproduce:** level 3 (x1000), ship falling at 100 m/s toward a planet with
  about 2100 m of room above the safety margin, one 1/60 s frame. Probe result:
  `elapsed` grew by 16.67 s, the ship moved 156 m (about 1.5 s of flight), time
  dropped to x1.
- **What happens:** `elapsed` counts the whole frame, but the loop stopped
  early, so the ship and planets did less. `elapsed` is what the news spread
  (`main.gd:870`, 7200 s per hop) and the hour that picks who is shown in a
  village (`main.gd:885`) run on, so they get up to one frame's worth of extra
  time (16.7 s at x1000; more after a long frame) each time warp is cut short.
- **Should be:** `elapsed` equals the time simulated. Fix idea: add `step` to
  `elapsed` inside the loop, not `total` before it.
- **Confirmed:** yes. Effect is small (once per drop), so low severity.

## 3. Recoil and shell impulses ignore the flown design's mass

- **Where:** `godot/core/gunnery.gd:143`, `godot/core/enemy.gd:105`,
  `godot/main.gd:1537` all use the fixed `Ship.MASS` (20 000 kg).
- **Reproduce:** fly `two_decks` (25 600 kg by its cells; the starter is
  20 400 kg) and fire. The kick is still worked out for 20 t.
- **What happens:** a bigger built ship recoils and is pushed by hits as if it
  were 20 t. For a design of 100 t it would be 5 times too much.
- **Should be:** `docs/systems/weapons.md:69` and `combat.md:117` say "the ship
  masses 20 t", true only of the starter. Either use the design's `mass()` or
  say in the docs that momentum uses 20 t on purpose.
- **Confirmed:** by reading the code and the cell masses (`ship_cells.json`);
  I did not fire a built ship.

## 4. Builder: names that differ only by case, spaces or symbols overwrite each other

- **Where:** `godot/builder.gd:211-212` (`save_path`), `:163-167` (`save`).
- **Reproduce:** save a design as "My Ship", then another as "my_ship" (or
  "my ship"): same file `my_ship.json`.
- **What happens:** the second replaces the first; the status line says
  "Replaced my_ship.json", with no question first. A name made only of
  characters `validate_filename()` rewrites is also saved under underscores.
- **Should be:** at least ask before replacing a design other than the one
  loaded; reserved Windows names (`con`, `nul`) fail with the "Could not save"
  message, which is fine.
- **Confirmed:** by reading only.

## 5. Skin models: one missing model silently turns the whole ship back to boxes

- **Where:** `godot/exterior.gd:56-60, 78-91`.
- **Reproduce:** delete or fail to import any one of the 51 skin `.glb` files
  (for example, clone and forget `--import`); fly.
- **What happens:** `drawn_with_models()` is all-or-nothing, so every ship is
  drawn as coloured blocks, with no message. Easy to mistake for "the models
  are not working" when only one is missing, and it matters now that another
  session is adding models.
- **Should be:** at least `push_warning` naming the missing skin models when
  some, but not all, are there. (It is documented in `ship_builder.md`; this is
  about telling the developer.)
- **Confirmed:** by reading. Also: `_load_models()` calls
  `ResourceLoader.exists` for about 180 names on every `build()`; harmless
  today, but it runs for each ship drawn.

## 6. Roadmap is behind the code

- **Where:** `docs/roadmap.md:37-38`.
- **What:** steps 33 (characters react to you) and 34 (people from a formula) are
  still `[ ]`, but `news.gd`, `relations.gd`, `population.gd` exist, their tests
  pass, and PRs #1 and #2 are merged. Check whether they are meant to stay open
  and tick or reword them.
- **Confirmed:** yes (docs only).

## 7. Importing dirties the working tree on Windows

- **Where:** 51 files `godot/assets/models/ship/*.glb.import`.
- **Reproduce:** fresh checkout, `--import`, `git status`.
- **What happens:** Godot writes them with LF, Git here has `core.autocrlf=true`,
  so all 51 show as modified, with no content change (`git diff
  --ignore-cr-at-eol` is empty). They are noise in `git status` and may end up
  in a commit by accident. Fix idea: a `.gitattributes` line such as
  `*.import text eol=lf`.
- **Confirmed:** yes. I restored them with `git checkout`.

## Checked and fine (no issue found)

- **Hull pieces:** 300 random designs: every piece has an orthonormal basis with
  determinant +1, every model name exists in `skin_models()` or
  `other_models()`, no face is drawn into a neighbour. Edge and corner
  orientations match the doc. (Exhaust panels inside blocks only showed up for
  random designs `problems()` rejects, which `ShipHull.of()` refuses.)
- **Skin models:** all 51 load; sizes match their borders (a rounded border
  shortens the face by 0.15 m, as the doc says); the triangles' winding and
  normals agree, so faces show from outside with back-face culling on (a face
  is a single flat plane, so it is invisible from inside the hull).
- **Design loading:** non-integer, huge, repeated, wrong-typed and unknown
  cells, windows, doors and facings are all refused with one error, no crash;
  a far-off cell (1000, 1000, 1000) gives clear problems.
- **Population:** ties symmetric, `person()`/`number_of()` agree, a place of
  1 000 000 000 people works, out-of-range numbers give `null`.
- **News, relations, crew, quests:** read through; no way found to reach a
  missing key or a null.

## Not testable yet / needs a look in the game

- **Special faces and cores have no models yet** (windows, door, windscreen,
  exhaust, port, vent, shells, `engine`, `cannon`). `exterior_test.gd` uses
  stand-ins, so the real path is untested: whether the Blender material named
  `glow` arrives in Godot with `resource_name == "glow"` (`exterior.gd:129`),
  and whether an exhaust model and its engine core line up. Check when the
  other session delivers them.
- Nothing here was looked at on screen (headless only): lighting, the seam
  where a flat face meets an edge piece, the noted inside-corner notch.
