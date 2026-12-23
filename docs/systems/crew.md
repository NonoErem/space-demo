# Crew

Built one step at a time. So far: villagers who can be talked into joining your
crew, and who then work your ship: gunners at the cannons, a pilot at the helm.

## Who would join

Hamlet, on full-size Cradle, has two gunners and a pilot, and Cistern and
Firn one of each, from the formula (`population.md`). A gunner talks as `gunner.json` says, or `proud_gunner.json`
if proud; a pilot as `pilot.json`, or `cistern_pilot.json` in Cistern
and `firn_pilot.json` in Firn.

- Each stands on the landing pad and is talked to like anyone else (E, see
  `dialogue.md`).
- None signs on with a stranger: the reply that asks them to join is offered
  only once their attitude to you is friendly (`attitude >= 1`, see
  `characters.md`). Asking them about themselves does it, and so does a good
  standing with Hamlet.
- There is room for one pilot, and for one gunner per cannon. The starter has
  one cannon: a pilot and a gunner, but not two gunners. With no room for their
  role, they say so and stay.

## Aboard

- Someone who joins leaves the village and comes aboard. They are seen, but not
  solid.
- Those not at a post stand in the cabin, on the floor of a room, clear of the
  seats, of the door and of each other (`ShipLayout.standing_spots`). Beyond the
  last spot, they are not shown.

## At their posts (`Crew.posts`)

Without crew nothing on the ship works on its own: alone, you either fly or
shoot.

- The gunners, in the order they joined, sit at the cannons in order, leaving
  out the one you sit at: there they move along to the next, or stand by if
  there is none. A cannon with a gunner at it fires on its own (`combat.md`,
  Auto gunners).
- J from the pilot's seat tells them to hold fire or to fire at will (as they
  start). With no gunner aboard, J says so.
- The pilot flies the ship for you (`combat.md`, AI pilot): P from the pilot's
  seat gives them the helm, and again takes it back. With no pilot aboard, P
  says so. They sit in the pilot's seat while they have the helm and you are
  not in it; otherwise they stand by.
- The readouts name the pilot and what they are doing, whether the gunners fire,
  and who is at each cannon.
- E beside them talks to them, aboard as on foot. One reply lets them go: they
  are back in the village at once, wherever the ship is.
- The readouts list the crew, with their roles.
- The pause menu's **Crew** page (`menu.md`, `Crew.roster`) shows the posts
  filled ("Pilot 1 of 1, gunners 1 of 2"), then one line for each, in the
  order they joined: name, role, what they are doing (`Crew.duty`: "at the
  helm, flying the ship", "at cannon 2" or "standing by") and the place they
  came from. Under each, their attitude to you, made of their own opinion and
  your standing with their faction, and the reasons for the opinion
  ("Attitude 3 (friendly): opinion 2, Hamlet 1. You asked about my years on the
  hauler +1, you thought I was good at it +1"). Without a crew: "Nobody has joined your crew yet".
- The crew is not saved when the game closes, like opinions and facts.

## Feelings

A first, simple version, to be improved (`characters.md`, The crew's
feelings, later).

- Aboard, the crew see every ship the player shoots down, and take it to
  heart by how its faction stands with theirs (`Relations.shot_down`):

  | The ship's faction is | Opinion |
  |---|---|
  | theirs | -3, "you shot down one of our ships" |
  | an ally of theirs | -1 |
  | an enemy of theirs | +1 |

  Seeing it is not news of something done to them, so it goes no further;
  news of the shooting itself, for those not there, is for later.
- What the player does to people reaches the crew through the news and their
  ties; aboard, they are witnesses.
- What counts is how a member feels (`Relations.feeling`): their opinion
  and the standing with their faction, not how the player looks now.
- At -3 or below (`Crew.UNHAPPY`) a member is unhappy: the player is told
  once, with what weighs most against them, from their opinion or the
  standing ("Yani Varrel is unhappy with you: you shot down one of our ships"),
  and the crew page adds "Unhappy: may leave". Talked to, they say so (their
  greeting goes by attitude, looks included): asking what is wrong helps
  (+1), "Then walk." does not (-1).
- At -6 or below (`Crew.QUITS`) they leave whenever the ship is landed or
  docked, as soon as the player is neither talking nor at the wardrobe (the
  station's panel does not count): home at once, as when let go. One notice
  names all who left or became unhappy that moment.

## Data

A resident in the places data (`places.md`) may have a `role`, `"gunner"` or
`"pilot"`: only those can join. Their conversation offers joining and leaving
with replies marked `join` and `leave` (`dialogue.md`).

## In code

- `core/crew.gd`: who has joined, the room there is for each role, who works
  which post, where each lives, and the crew page's lines.
- `core/conversation.gd`: the `join` and `leave` replies.
- `core/ship_layout.gd`: `standing_spots()`, where crew stand aboard.
- `crew_view.gd`: draws the crew aboard, seated or standing, and says who is
  near enough to talk to.
- `main.gd` (`_update_crew`): sends them to their posts each frame, so that the
  cannons they sit at fire and the AI pilot has someone to fly.
- `village_view.gd`: draws again who is left in a village.

## Next

Not yet: crew skill making a difference, crew being hurt, and paying them;
letting someone go from the crew page.
