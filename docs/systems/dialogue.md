# Dialogue

## Who can be talked to

| Character | Where | How |
|---|---|---|
| Ilse Marr, station master | Lantern station, above Ember | Docked: the panel opens by itself |
| Hamlet's pad warden, gunners and pilot | on the pad of Hamlet, on full-size Cradle; aboard once they join | E, on foot or aboard |
| Cistern's pad warden, gunner and pilot | on the pad of Cistern, in Cradle's desert; aboard once they join | E, on foot or aboard |
| Firn's pad warden, gunner and pilot | on the pad of Firn, in Cradle's snow; aboard once they join | E, on foot or aboard |
| Everyone in Bobbin, by their job, or as a resident or an elder | in the outpost on Thimble, inside and out | E, on foot |
| Others of any town, from the formula | by their workplace's door, or by a home, near the pad (`towns.md`) | On foot: E |

Who says what: a notable's own file, or for people from the formula the
template that fits them (`population.md`, Conversations from templates).

## Talking on foot

- Within 2.5 m of someone, standing on the ground with empty hands, E talks.
  This takes priority over picking things up. A drawn gun stays drawn, and
  is seen (`characters.md`, At gunpoint).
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
- A node with `"ask": true` also offers "Can I ask you something?": a list of
  things to ask, whose answers are not in the file (`interaction.md`). The player can also pass on there what
  somebody told them about the speaker.

## Conditions and effects

The first step of `characters.md`. Greetings and replies depend on conditions,
and replies have effects. Both are short pieces of text, so that files stay
easy to write:

```json
{ "text": "I passed your message to Marr.", "next": "heard",
  "when": ["quest lamps_errand giver"],
  "do": ["opinion +2 you passed on my message", "advance lamps_errand"] }
```

| Condition | Holds when |
|---|---|
| `fact NAME` | the fact has been recorded |
| `opinion OP N` | the character's opinion compares so to N; OP is `<`, `<=`, `>` or `>=` |
| `standing OP N` | so does the player's standing with the character's faction |
| `attitude OP N` | so does the character's attitude: opinion, standing and looks added |
| `trust OP N`, `fear OP N` | so does their trust in the player's word, or their fear of the player (`interaction.md`, step 2a) |
| `trait NAME` | the character has the trait (`characters.md`) |
| `faction NAME` | the character belongs to the faction |
| `place NAME` | the character lives in the place with this id, whatever their faction |
| `weapon STATE` | the player's gun is `none`, `holstered` or `drawn` |
| `wearing TAG` | the player's clothes say TAG (`characters.md`, Looks) |
| `crew` | the character is in the player's crew |
| `job NAME` | the character has the job; `job none`: they have none (`population.md`) |
| `age OP N` | the character's age compares so to N; 0 for a notable |
| `heard ID good` or `bad` | the character has heard of something the player did to character ID that raised, or lowered, ID's opinion (`characters.md`, News) |
| `heard TIE good` or `bad` | the same, about anyone the character is tied to so: TIE is `family`, `friend` or `rival` |
| `met ID` | the player has talked to character ID |
| `met TIE` | the player has talked to someone the character is tied to so |
| `offers QUEST` | the character could start the quest now (`quests.md`) |
| `quest QUEST` | the character has a part in a copy of the quest still going |
| `quest QUEST ROLE` | ... and it is their turn, in that role: the stage now is to talk to them |

A tie condition looks only at the deeds the character has heard of, or at the
few people the player has talked to (`memory.gd`), never at everyone: only at
those the character is tied to. The one it finds is named by `{family}`,
`{friend}` or `{rival}` in the text that follows (`population.md`,
Conversations from templates). A character may not be called family, friend
or rival.

Any condition can start with `not`. A reply is offered only while all its
conditions hold.

| Effect | Does |
|---|---|
| `set NAME` | records the fact |
| `opinion N REASON` | changes the opinion by N (written `+1`, `-2`), for a reason in the character's words |
| `standing N REASON` | changes the player's standing with the character's faction, and so with those tied to it |
| `trust N REASON` | changes how far they trust the player's word |
| `fear +N` | frightens them, more or less by their traits |
| `promise QUEST` | the player gives the character, who gave that quest, their word to do it (`interaction.md`, step 2b); after `start QUEST` |
| `holster` | the player puts a drawn gun away |
| `start QUEST` | starts a copy of the quest, the character its giver |
| `advance QUEST ROLE` | the stage now of the copy where it is the character's turn, in that role, is done |

- `greetings` is a list. The conversation opens on the first greeting whose
  conditions all hold. The last one, and only the last, has no conditions, so
  one always does.
- A reply changes the opinion at most once, and the standing at most once,
  since each reply counts once.
- A file's `id` is its file name, without `.json`, and someone's id in
  `data/characters.json`, which gives their name. The file has no name of its
  own.
- Files using a condition or an effect the game does not know are refused, with
  the reason.

## Opinion

- Each character has an opinion of the player, starting at 0. With the
  player's standing with their faction, it makes their attitude
  (`characters.md`). Above 0 is friendly, below 0 hostile: the talk screen
  shows it, and the pad warden and Marr greet each differently.
- A reply can raise or lower it. Each reply counts once, so it cannot be farmed.
- Every change has its reason, such as "you apologised". The same reason given
  twice adds up. The crew page shows each member's attitude, opinion and
  standing, and the reasons for the opinion.
- Opinion is not saved when the game closes.

## Crew

- A reply with `join` takes the character into the crew. It is offered only to
  one who could join (a resident with a role, see `crew.md`) and is not crew
  yet; without room in the crew it leads to the node named by `full` instead,
  and its `opinion` and `set` do not apply.
- A reply with `leave` lets them go, offered only to one in the crew.
- These count as replies that are not always offered when the file is checked.

## Facts

A fact is a named note that something has happened, such as `shot_down:raiders`.

- A reply can record one (`set NAME`), or be offered only once one is recorded
  (`fact NAME`), or only until then (`not fact NAME`).
- Facts are shared by all characters, so one can react to what was said to
  another, unless they start with `self.`: `self.praised_fighting` is the
  speaker's own (stored as `hamlet/0.praised_fighting`). They are never
  removed, and are not saved when the game closes.
- The game records some too: docking at a station, someone joining the crew
  (`quests.md`), and shooting down a faction's ship (`shot_down:raiders`). Quests follow the facts.
- Every node can reach the end by replies that depend on nothing, so no
  combination of facts can trap the player.

### The errand

1. Ask the pad warden, in Hamlet, whether there is anything to do, and accept.
2. Dock at Lantern and give Ilse Marr the message.
3. Go back and tell the pad warden.

It is a quest (`quests.md`), one copy per pad warden: the readouts and the pause menu's Quests page say
what to do next, and asking again repeats it. Telling the pad warden it is done raises
the standing with Hamlet by 2, and so with Lantern by 1.

Once the player has shot down a raider, and has a standing of 2 with Hamlet,
the pad warden has heard of it, and says so the next time, once.

The pad warden can also be asked who could crew the ship: there are gunners by
the houses, which starts the quest to find a gunner.

## In code

- `core/dialogue.gd`, `core/conversation.gd`, `core/relations.gd`,
  `core/facts.gd`: the file and its conditions and effects, a conversation in
  progress, what characters think and why, and what has happened.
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

Several characters per station, saving, opinion affecting prices or work,
residents who move. Factions, clothes, weapons and relationships: see
`characters.md`.
