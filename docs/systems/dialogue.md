# Dialogue

## Who can be talked to

| Character | Where | How |
|---|---|---|
| Ilse Marr, station master | Lantern station, above Ember | Docked: the panel opens by itself |
| Tam Orrel, pad warden | Hamlet's landing pad, on full-size Cradle | On foot: E |
| Ana Velko, Bram Okafor, Sefa Lind | Hamlet, near the pad; aboard once they join | E, on foot or aboard |

## Talking on foot

- Within 2.5 m of someone, standing on the ground with empty hands, E talks.
  This takes priority over picking things up; a drawn gun is put away.
- While talking, the player stands still and the mouse is free. E leaves, at any
  point. The rest of the game carries on.
- Residents stand still and are solid. Like the rest of the village, one within
  12 m of the ship is not solid, but can still be talked to.

## Conversations

- A conversation is a file in `godot/data/dialogue/`. The format is described at
  the top of `godot/core/dialogue.gd`.
- A file is refused, with the reason, if a node is missing, has no reply, or
  cannot lead to the end of the conversation.
- Replies are chosen with the mouse or the number keys.

## Opinion

- Each character has an opinion of the player, starting at 0. Above 0 is
  friendly, below 0 hostile, and each mood has its own greeting.
- A reply can raise or lower it. Each reply counts once, so it cannot be farmed.
- Opinion is not saved when the game closes.

## Crew

- A reply with `min_opinion` is offered only while the character thinks at least
  that well of the player.
- A reply with `join` takes the character into the crew. It is offered only to
  one who could join (a resident with a role, see `crew.md`) and is not crew
  yet; without room in the crew it leads to the node named by `full` instead,
  and its `opinion` and `set` do not apply.
- A reply with `leave` lets them go, offered only to one in the crew.
- These count as replies that are not always offered when the file is checked.

## Facts

A fact is a named note that something has happened, such as `tam_message`.

- A reply can record one (`set`), be offered only once one is recorded (`if`),
  or only until then (`unless`).
- Facts are shared by all characters, so one can react to what was said to
  another. They are never removed, and are not saved when the game closes.
- The game records some too: docking at a station, and someone joining the
  crew (`quests.md`). Quests follow the facts.
- Every node can reach the end by replies that depend on nothing, so no
  combination of facts can trap the player.

### The errand

1. Ask Tam, in Hamlet, whether there is anything to do, and accept.
2. Dock at Lantern and give Ilse Marr the message.
3. Go back and tell Tam.

It is a quest (`quests.md`): the readouts and the pause menu's Quests page say
what to do next, and asking Tam again repeats it.

Tam can also be asked who could crew the ship: he names Ana Velko, which starts
the quest to find a gunner.

## In code

- `core/dialogue.gd`, `core/conversation.gd`, `core/relations.gd`,
  `core/facts.gd`: the file, a conversation in progress, what characters think
  and what has happened.
- `core/resident.gd`: who stands at a place, and how near one must be. Which
  places have whom is in the places data.
- `talk_screen.gd`: the panel, shared by docking and talking on foot.

## Add-ons, if ours stops being enough

We write our own: it is small, tested and keeps the rules in `core/`. Two Godot
add-ons could replace it (noted December 2026, not tried):

- **Dialogic**: a visual editor inside Godot for conversations, with characters
  and portraits.
- **Dialogue Manager** (Nathan Hoad): conversations written as script-like text
  files, with conditions and actions in them.

Worth a look if writing JSON by hand gets painful, conditions grow complicated,
or we want portraits or translation. Check then how each fits the rule that game
rules live in `core/`, and our headless tests.

## Later

Greetings that depend on facts, several characters per station,
saving, opinion affecting prices or work, residents who move.
