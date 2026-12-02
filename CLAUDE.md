# Space game (working title)

3D spaceship piloting, organisation management, politics, economy, planet
exploration, tactical combat and RPG systems. Built one small step at a time:
see `docs/roadmap.md` for what is in scope now.

## Developer

Junior software engineer who knows C++. Before a non-trivial change, propose a
plan and wait for agreement. Explain unfamiliar techniques briefly.

## Layout

- `core/`: game simulation in plain C++17 (standard library only)
- `tests/`: tests for `core/`, run without the engine
- `godot/`: Godot project (rendering, input, UI)
- `bridge/`: GDExtension code connecting `core/` to Godot, plus the `godot-cpp` submodule
- `data/`: ships, planets, items
- `docs/`: roadmap, and one design file per system in `docs/systems/`

## Rules

- `core/` never includes a Godot header or depends on `godot/` or `bridge/`.
  This keeps a later move to another engine possible.
- The engine sends commands to the core and reads state back. Game rules live
  in `core/`, not in scripts.
- Simulation positions use `double`, in metres. Time is in seconds.
- GDScript is only for UI and engine glue.
- New logic in `core/` comes with a test.
- Update the system's design file when its behaviour changes.
- Run the `reviewer` subagent before committing. Commit only when asked.

## Build and test

```powershell
cmake -S . -B build
```

```powershell
cmake --build build --config Debug
```

```powershell
ctest --test-dir build -C Debug --output-on-failure
```

### Godot extension

Godot 4.6, installed in `D:\SDK\Godot`. Close Godot before rebuilding if the DLL
is locked. The build needs Python (to generate bindings). The first build compiles
`godot-cpp` and takes several minutes. On a fresh clone, open the project in the
editor once before running the game.

```powershell
git submodule update --init
```

```powershell
cmake -S . -B build -DBUILD_GODOT_BRIDGE=ON
```

```powershell
cmake --build build --config Debug --parallel
```

```powershell
& "D:\SDK\Godot\Godot_v4.6-stable_win64_console.exe" --headless --path godot --script res://tests/smoke_test.gd
```

Known issue: `--headless --import` crashes (signal 11) on a project with no
`godot/.godot` folder. Opening the editor normally works.
