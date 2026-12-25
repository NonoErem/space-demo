# Quests

A quest is a template with roles: the people it is about. Talking to someone
who fits its first role, the giver, can start a copy of it, with real people in
each role. Where a copy is comes from the facts (`dialogue.md`, Facts); the
quest log keeps only which copies were started and who is in them. When saving
comes, saving the facts and the copies saves the quests.

## The data (`godot/data/quests.json`)

```json
{ "id": "lamps_errand",
  "title": "An errand for {giver.first_name}", "days": 2,
  "roles": { "giver": ["job pad_warden"], "contact": ["job station_master"] },
  "stages": [
    { "text": "Tell {contact.name}, at Lantern station above Ember, ...", "by": "contact" },
    { "text": "Go back to {giver.first_name}, at {giver.place}'s landing pad", "by": "giver" } ] }
```

- `roles`: each with conditions about the person only (`job`, `trait`,
  `faction`, `place`, `age`, as in a conversation's `for`). The first is the giver.
- `days`: how long the player has, if they give their word to do it
  (`interaction.md`, step 2b). Over 1, so that they are reminded a day before.
  Without it, it cannot be promised.
- `stages`, in order: the `text` shown, and either `by` a role (done once the
  player has talked it through with them) or `done` a fact (done once known).
- Titles and texts may say `{ROLE.name}`, `{ROLE.first_name}` and
  `{ROLE.place}`, filled in when the copy starts. A notable has no place
  yet, so `{ROLE.place}` is empty for one: use it only for roles that people
  from the formula fill.

The format is at the top of `godot/core/quest_log.gd`. A file is refused, with
the reason, for a missing or empty part, an unknown part, a quest with no role
or no stage, a stage with neither or both of `by` and `done`, a role or
placeholder that does not exist, or two quests with one id.

## Copies

- A conversation starts one (`start QUEST`, `dialogue.md`) with the speaker as
  the giver. Its id is the quest's and the giver's: `lamps_errand/hamlet/0`.
  So each pad warden gives their own errand, once.
- Each other role takes the first who fits and is in no other role, the
  giver included, looking in turn at: job holders of the place its conditions
  name (`place firn`), else of the giver's, by number (at most 64), the notables, then the
  people remembered (`population.md`). Never a search of everyone. A quest whose roles cannot
  all be filled is not offered.
- Everyone in a copy is remembered (`memory.gd`, `quest`).
- A stage `by` a role is done when the conversation says so
  (`advance QUEST ROLE`, said by the one whose turn it is in that role), which
  records `quest:<copy id>:<stage number>`. Stages go in order, so a later
  stage's fact known early does not skip ahead.
- A `done` fact is shared: one gunner joining ends that stage in every copy
  of Find a gunner, and a copy started after it is done at once.

## Facts the game records

Besides the replies that `set` them, the game records:

- `docked_at:<station>` on docking, the station's name in lower case with `_`
  for spaces: `docked_at:lantern_station`.
- `crew_joined`, and `crew_joined:<role>`, when someone joins the crew.

Tests check that every fact a quest waits for is one of these or set by a
reply, that every quest is started by some conversation, and that
conversations name only quests there are.

## What the player sees

- A notice when a quest starts ("New quest: Find a gunner: ..."), moves on
  ("Quest updated: ...") or is done ("Quest done: ..."). Several steps at once
  count as one: a quest whose every stage is already done says only that it is
  done.
- One line in the readouts: what to do next in the quest last started or moved
  on, else in the first one going.
- The pause menu's **Quests** page (`menu.md`): the quests going, each with what
  to do next, then those done ("Done: ..."). With none: "No quests yet".
  Above them, the promises still to keep.

## The quests

| Quest | Roles | Stages |
|---|---|---|
| An errand for (the pad warden) | giver: a pad warden; contact: a station master (Marr) | Tell Marr at Lantern (by the contact); go back to the warden (by the giver) |
| Find a gunner | giver: a pad warden | Someone joins as a gunner (`crew_joined:gunner`) |
| Seedlings for Firn | giver: Bobbin's storekeeper; contact: Firn's pad warden | Ask Firn's warden whether the town would have Bobbin's seedlings (by the contact); take the answer back (by the giver) |

Hamlet's pad warden offers the errand when asked for a favour. Any pad warden
offers the gunner quest when asked who could crew the ship, as long as no
gunner has ever joined: it would be done as soon as it started. Marr has `"job": "station_master"`
in `godot/data/characters.json`, so the contact role finds her.

Bobbin's storekeeper offers the seedlings when asked what should go to Cradle;
its pad crew sends the player to them. Firn's warden says yes, and
promises drill bits: +1 with Firn. Bringing the answer back gives +2 with
Bobbin, and so +1 with Lantern. Then the player can tell the greenhouse, the
laboratory and Firn's warden: nobody hears of it by themselves. Someone
the player has offended still offers the errand and hears the answers. Nothing
is carried, only words: there is no cargo yet.

Conversations still name some people in their own words: Marr's line says the
message is "from the pad warden in Hamlet", the warden's names "Ilse Marr".
Right while only Hamlet's warden offers the errand (Cistern's and
Firn's have conversations of their own, without it) and there is one Marr; conversations
will need quest placeholders once there are more.

## In code

- `core/quest_log.gd`: the templates, the copies, who fills a role, where each
  copy is, the news, the readout line and the page.
- `core/conversation.gd`: `offers`, `quest` conditions, `start` and `advance`.
- `core/facts.gd`: the facts the game records.
- `main.gd` (`_update_quests`): asks for news each frame and shows it; the talk
  screen hands conversations the quest log.
- `tests/quest_test.gd`.

## Later

Saving will need, for each copy, the quest's id and its roles (the template is
looked up again), its texts as written, and what was last announced, so that
quests are not announced again on loading. Ids such as `hamlet/0` depend on
the order of a place's `jobs`: adding a job before another changes who has
that number. Memory must keep those in a quest going.

Rewards (there is no money yet), quests that can fail, choosing which quest the
readouts follow, markers on the map, and saving.
