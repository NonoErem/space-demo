# Data

Definitions of ships, planets and items (JSON or CSV).

`planets.json`: the sun, planets and moons, in metres; orbits and rules in
`docs/systems/orbits.md`. When exporting the game, add `*.json` to the export
filters, or these files are left out.

`stations.json`: station names, the body each travels with and its offset in
metres (or a fixed `position`), and the character aboard.
`planets_full.json` and `stations_full.json`: the full-size system.
`planets_ruby.json`: the second system. `systems_full.json`: the systems and the
portals between them (`docs/systems/portals.md`).

`places_full.json`: villages and the like on planets (`docs/systems/places.md`).

`characters.json`: the notables, written by hand: name, faction, role, traits,
ties (`core/cast.gd`). Everyone else comes from a formula, from each place's
`people` (`docs/systems/population.md`). `factions.json`: the factions and their ties
(`core/factions.gd`). `outfits.json`: the clothes in the wardrobe aboard
(`core/wardrobe.gd`). All in `docs/systems/characters.md`.

`names.json`: syllable tables that names are made from, by culture
(`core/population.gd`, `docs/systems/population.md`).

`dialogue/`: conversations, each named after its id: a notable's own, or a
template with `"for"`, for people from the formula who fit it; see
`core/dialogue.gd`.

`concerns.json`: what is on people's minds, and whom each concern fits
(`core/concerns.gd`). `manners.json`: how people put things, by trait
(`core/manners.gd`). `topics.json`: what people say of places and of each other
(`core/topics.gd`). All in `docs/systems/interaction.md`.

`ship_cells.json`: the kinds of cell ships are built from; `ships/`: ship
designs (`docs/systems/ship_builder.md`).

`weapons.json` and `ship_weapons.json`: the hand guns and the ship's cannon;
fields in `docs/systems/weapons.md`.
