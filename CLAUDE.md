# Space game (working title)

3D spaceship piloting, organisation management, politics, economy, planet
exploration, tactical combat and RPG systems. Built one small step at a time:
see `docs/roadmap.md` for what is in scope now.

## Developer

Junior software engineer who knows C++. Before a non-trivial change, propose a
plan and wait for agreement. Explain unfamiliar techniques briefly.

## Language

GDScript. Use C++ (GDExtension) only after measuring a real performance problem
that cannot be fixed in GDScript, and agree it with the developer first. So far
one is: planets' heights (`bridge/src/height_field.cpp`, agreed 2026-12-13),
a faster copy of `core/biome_map.gd`'s, which stays the truth and works
without it, only slowly. An earlier C++ core is in Git history (commit
`473620a`).

## Layout

- `godot/`: the Godot 4.6 project
  - `core/`: game rules, in plain classes (`RefCounted` or `Resource`)
  - `data/`: ships, planets, items
  - `tests/`: headless tests
  - `assets/`: models made outside Godot (`assets/models/`)
  - `tools/`: scripts run by hand, not by the game
  - everything else: scenes, rendering, input, UI
- `bridge/`: the C++ GDExtension (`src/`) and the godot-cpp submodule; it
  builds `godot/bin/space_bridge.dll`, not in Git
- `docs/`: roadmap, art direction (`docs/art.md`), and one design file per
  system in `docs/systems/`
- `art/`: what models are made from: Blender scripts and files, previews

## Rules

- `core/` has no nodes, scenes, input or UI, and never loads a file from
  outside `core/` and `data/`. Godot value types such as `Quaternion` are fine.
- Scenes send commands to the core and read state back. Game rules live in
  `core/`.
- Simulation positions are separate `float` values (double precision), not
  `Vector3` (single precision). Distances are in metres, time in seconds.
- Use static types in GDScript. Refer to scripts with `preload`, so that tests
  run on a fresh clone without opening the editor.
- New logic in `core/` comes with a test.
- Update the system's design file when its behaviour changes.
- Run the `reviewer` subagent before committing. Commit only when asked.

## Build the C++ extension

Once after cloning, and after changing `bridge/src/`. Needs Visual Studio 2022
(C++), CMake and Python; the first build compiles godot-cpp, a few minutes.
Close Godot first if the DLL is in use. Unbuilt, Godot reports at start that
`space_bridge.dll` is missing: the game and tests still run, with heights from
GDScript, slower (`tests/height_field_test.gd` fails).

```powershell
git submodule update --init
```

```powershell
cmake -S . -B build -G "Visual Studio 17 2022" -A x64
```

```powershell
cmake --build build --config Release --parallel
```

## Run the tests

Godot is installed in `D:\SDK\Godot`. Once after cloning, and after making
models, let Godot import them, or the tests fail on loading them:

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --import
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/flight_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/smoke_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/cruise_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/docking_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/dock_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/gravity_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/interior_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/landing_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/landing_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/orbit_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/moon_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/atmosphere_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/clouds_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/weather_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/rain_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/sun_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/sunlight_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/sunlight_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/spin_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/rotation_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/orbit_path_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/map_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/time_warp_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/warp_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/surface_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/surface_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/objects_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/objects_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/slope_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/cabin_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/cabin_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/weapon_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/weapon_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/cannon_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/cannon_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/full_system_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/view_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/outside_view_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/portal_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/portal_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/place_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/village_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/cistern_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/talk_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/dialogue_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/concerns_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/topics_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/trust_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/promise_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/crew_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/crew_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/combat_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/combat_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/ai_pilot_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/ai_pilot_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/ship_design_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/ship_layout_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/design_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/ship_editing_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/builder_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/ship_hull_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/exterior_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/fly_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/ladder_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/menu_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/quest_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/faction_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/looks_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/wardrobe_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/news_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/population_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/town_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/biome_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/outpost_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/airlock_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/outpost_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/biome_scatter_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/biome_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/sea_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/water_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/water_scene_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/height_field_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/heights_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --fixed-fps 60 --path godot --script res://tests/walk_heights_scene_test.gd
```

These need a graphics card, so they run in a window:

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --path godot --resolution 400x300 --script res://tests/far_trees_shader_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --path godot --resolution 400x300 --script res://tests/biome_shader_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --path godot --resolution 400x300 --script res://tests/clouds_shader_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --path godot --resolution 400x300 --script res://tests/cloud_shadows_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --path godot --resolution 400x300 --script res://tests/rain_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --path godot --resolution 400x300 --script res://tests/rainfall_test.gd
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --path godot --resolution 400x300 --script res://tests/wet_test.gd
```
