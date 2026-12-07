# Crew

Built one step at a time. So far: villagers who can be talked into joining your
crew, and who then stand aboard your ship. They do not work it yet.

## Who would join

| Character | Role | Where |
|---|---|---|
| Ana Velko | gunner | Hamlet, on full-size Cradle |
| Bram Okafor | pilot | Hamlet |
| Sefa Lind | gunner | Hamlet |

- Each stands near the landing pad and is talked to like anyone else (E, see
  `dialogue.md`).
- None signs on with a stranger: the reply that asks them to join is offered
  only once they think well of you (opinion 1 or more). Asking them about
  themselves does it.
- There is room for one crew member for each of the ship's seats but the
  player's: one per cannon, whatever their role. The starter has one cannon, so
  room for one. With no room, they say so and stay. Step 2 will need a rule that
  keeps a pilot from taking a gunner's place.

## Aboard

- Someone who joins leaves the village and stands in the cabin, on the floor of
  a room, clear of the seats, of the door and of each other
  (`ShipLayout.standing_spots`). They are seen, but not solid. Beyond the last
  spot, they are not shown.
- E beside them talks to them, aboard as on foot. One reply lets them go: they
  are back in the village at once, wherever the ship is.
- The readouts list the crew, with their roles.
- The crew is not saved when the game closes, like opinions and facts.

## Data

A resident in the places data (`places.md`) may have a `role`, `"gunner"` or
`"pilot"`: only those can join. Their conversation offers joining and leaving
with replies marked `join` and `leave` (`dialogue.md`).

## In code

- `core/crew.gd`: who has joined, the room there is, and where each lives.
- `core/conversation.gd`: the `join` and `leave` replies.
- `core/ship_layout.gd`: `standing_spots()`, where crew stand aboard.
- `crew_view.gd`: draws the crew aboard, and says who is near enough to talk to.
- `village_view.gd`: draws again who is left in a village.

## Next

The crew work the ship: a gunner sits at a free cannon and works it in place of
the cannon working on its own, and a pilot flies it in place of the AI pilot.
