# Dialogue

## Who can be talked to

| Character | Where | How |
|---|---|---|
| Ilse Marr, station master | Lantern station, above Ember | Docked: the panel opens by itself |
| Tam Orrel, pad warden | Hamlet's landing pad, on full-size Cradle | On foot: E |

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

## In code

- `core/dialogue.gd`, `core/conversation.gd`, `core/relations.gd`: the file, a
  conversation in progress, and what characters think.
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

Replies that record and depend on facts (step 20), several characters per
station, saving, opinion affecting prices or work, residents who move.
