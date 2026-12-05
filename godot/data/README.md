# Data

Definitions of ships, planets and items (JSON or CSV).

`planets.json`: the sun, planets and moons, in metres; orbits and rules in
`docs/systems/orbits.md`. When exporting the game, add `*.json` to the export
filters, or these files are left out.

`stations.json`: station names, the body each travels with and its offset in
metres (or a fixed `position`), and their dialogue file.
`planets_full.json` and `stations_full.json`: the full-size system.
`planets_ruby.json`: the second system. `systems_full.json`: the systems and the
portals between them (`docs/systems/portals.md`).

`places_full.json`: villages and the like on planets (`docs/systems/places.md`).

`dialogue/`: one conversation per character; see `core/dialogue.gd`.

`ship_cells.json`: the kinds of cell ships are built from; `ships/`: ship
designs (`docs/systems/ship_builder.md`).

`weapons.json` and `ship_weapons.json`: the hand guns and the ship's cannon;
fields in `docs/systems/weapons.md`.
