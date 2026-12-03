# Data

Definitions of ships, planets and items (JSON or CSV).

`planets.json`: the sun, planets and moons, in metres; orbits and rules in
`docs/systems/orbits.md`. When exporting the game, add `*.json` to the export
filters, or these files are left out.

`stations.json`: station names, the body each travels with and its offset in
metres (or a fixed `position`), and their dialogue file.
`dialogue/`: one conversation per character; see `core/dialogue.gd`.
