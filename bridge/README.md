# Bridge

GDExtension code that exposes `core/` to Godot. This is the only place that may
include both Godot and core headers. It holds no game rules.

- `src/ship_node.*`: `ShipNode`, a `Node3D` driven by the core flight model
- `src/register_types.cpp`: registers the classes with Godot
- `godot-cpp/`: official C++ bindings (Git submodule, tag 10.0.0-stable)

The build writes `godot/bin/space_bridge.dll`. Only Windows debug builds are set
up; exporting a release needs more entries in `godot/space_bridge.gdextension`.
Build commands are in `CLAUDE.md`.
