# Quests

A quest is a list of things to do, written in data, that the facts move on
(`dialogue.md`, Facts). Nothing else about quests is kept: what the player has
done is in the facts, and the quest log works out from them where each quest
is. When saving comes, saving the facts saves the quests.

## The data (`godot/data/quests.json`)

Each quest has an `id`, a `title`, the fact that starts it (`start`), and its
`stages` in order: the `text` shown to the player and the fact that ends the
stage (`done`). The format is at the top of `godot/core/quest_log.gd`. A file is
refused, with the reason, if a part is missing or empty, a quest has no stage,
or two quests share an id.

## How a quest goes

- It starts once its starting fact is known.
- It is at its first stage whose fact is not known yet: stages go in order, so a
  later stage's fact known early does not skip ahead.
- It is done once every stage's fact is known.

## Facts the game records

Besides the replies that `set` them, the game records:

- `docked_at:<station>` on docking, the station's name in lower case with `_`
  for spaces: `docked_at:lantern_station`.
- `crew_joined`, and `crew_joined:<role>`, when someone joins the crew.

A test checks that every fact a quest waits for is set by a reply in some
conversation, or is one of these, so that no quest can be left hanging.

## What the player sees

- A notice when a quest starts ("New quest: Find a gunner: ..."), moves on
  ("Quest updated: ...") or is done ("Quest done: ..."). Several steps at once
  count as one: a quest whose every fact is already known says only that it is
  done.
- One line in the readouts: what to do next in the quest last started or moved
  on, else in the first one going.
- The pause menu's **Quests** page (`menu.md`): the quests going, each with what
  to do next, then those done ("Done: ..."). With none: "No quests yet".

## The quests

| Quest | Starts | Stages |
|---|---|---|
| An errand for the pad warden | Hamlet's pad warden, asked for a favour: `lamps_message` | Tell Ilse Marr at Lantern (`marr_answered`); go back to the pad warden (`lamps_reported`) |
| Find a gunner | The pad warden, asked who could crew the ship: `crew_hint` | Someone joins as a gunner (`crew_joined:gunner`) |

## In code

- `core/quest_log.gd`: the data, where each quest is, the news, the readout
  line and the page.
- `core/facts.gd`: the facts the game records.
- `main.gd` (`_update_quests`): asks for news each frame and shows it.
- `tests/quest_test.gd`.

## Later

Rewards (there is no money yet), quests that can fail, choosing which quest the
readouts follow, markers on the map, and saving.
