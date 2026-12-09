# Population: people from a formula

Status: step 2 built (the formula); the rest is design. Tam, Ana, Bram and
Sefa become generated people like everyone else; Marr stays a notable.

## The idea

The game can hold millions of people, but none of them is made in advance or
stored. A person exists only as a formula and its inputs: the game's seed,
the place, and their number there. Asked twice, the formula gives the same
person. Only the few people the player deals with are remembered, as what
differs from their formula.

Dialogue and quests are written for kinds of people ("a pad warden", "a proud
gunner", "someone whose cousin was hurt"), not for named characters. A few
characters may still be written by hand, placed on top of the formula.

Rule for every system that touches people: never go through everyone. Work
only on those present, those remembered, or those found directly by number.

## Words

| Word | Meaning |
|---|---|
| seed | one whole number for the game; the same seed gives the same galaxy of people |
| person id | `<place id>/<number>`, such as `hamlet/17`: names a person for good |
| formula | `core/population.gd`: from an id, the person (name, faction, traits, job...) |
| remembered | a person with something stored about them (`core/memory.gd`) |
| notable | a person written by hand in `data/characters.json`, pinned to an id |
| template | a conversation or a quest written for whoever meets its conditions |

## The formula (`core/population.gd`, `core/seeded.gd`)

### Reproducible numbers

`Seeded.value(seed, [place, number, field, ...])` mixes its inputs into a
number, the same every time. It is a hash, not a random generator that must be stepped in
order: person 900 000 costs the same as person 1, and nothing before them is
computed.

- Each field has its own name in the mix ("first", "family", "age",
  "trait", "faction", "household"...), so adding a field later changes no
  other. Jobs are not mixed: they come from the place's list, by number.
- The mix works on 32-bit parts kept inside GDScript's 64-bit integers, so it
  never overflows and gives the same result on every machine.

### What a place says (`places_full.json`, `stations*.json`)

Each place gains a `"people"` part:

```json
"people": {
	"count": 40,
	"faction": "hamlet",
	"names": "cradle",
	"jobs": [ ["pad_warden", 1], ["gunner", 3], ["pilot", 2] ],
	"household": [1, 5]
}
```

- `count`: how many live there. A village has tens, a city could have
  millions: nothing grows with it but the numbers allowed.
- `jobs`: jobs given in order, from number 0. In Hamlet, person 0 is the pad
  warden and persons 1 to 3 are gunners. So whoever has a job is found by
  number, without searching.
- `household`: the smallest and largest household. Households follow each
  other in order (persons 0–3, then 4–5...), their sizes from the formula,
  in blocks of twice the largest, so that finding one looks at a block only.
  Only the last, at the end of the place, may be smaller than the smallest.

### What the formula gives

| Field | From |
|---|---|
| first name, family name | syllable tables (`data/names.json`), one family name per household |
| faction | the place's, with a small share from its allies |
| age | 18 to 80 |
| traits | two from `Character.TRAITS` |
| job, crew role | the place's job list by number; a gunner or pilot would join a crew |
| family | everyone in the same household |
| friends, rivals | for two people of the same place within 30 numbers of each other, a value from both numbers (smallest first, so it reads the same both ways) decides: most are nothing, a few friends, fewer rivals |
| where they stand | for the few shown (below) |

Ties come from the formula too, so "is X tied to Y?" is answered for any two
people without listing anyone (`Population.tie`). A person as made
(`person()`) knows their family; all their ties (`ties_of()`), friends and
rivals included, look at 60 others and are worked out only when needed.

### Who is shown

A place shows at most `SHOWN` people at once (about 12 for a village), so a
city costs no more than a village:

- those with a job at the pad, then
- a number of others from the formula, changing with the hour of game time,
- standing where the formula puts them, by the houses, clear of the pad.

Those shown are made as residents when the player arrives, and dropped when
they leave. Only the remembered keep anything.

### Cost

Making one person must take well under 0.1 ms, and a shown village under 2 ms.
Tests measure it: about 40 µs for a person, 160 µs for all their ties, in a
place of 50 million.

The game's seed is `Population.GAME_SEED` for now. Each place keeps the value
of the seed and its own id, and adds to it the person's number and the
field's name (`Seeded.step`), so a person costs a few dozen mixes.

## Notables

A notable is written in `data/characters.json` as today, with `"at"`: the
person id they take (`"lantern_station/0"`). What they say replaces the
formula's fields (name, traits, ties...); the rest still comes from it.

Marr, the station master, stays a notable, as an example. Future story
characters would be notables too.

## Remembered people (`core/memory.gd`)

Someone is remembered once anything is stored about them:

- the player talked to them, or did something to them;
- they witnessed something, or heard of something that changed their opinion;
- they joined the crew;
- a quest names them.

What is stored is only what differs from the formula: opinion and its reasons
(`relations.gd`), what they know (news), facts about them, crew membership, and
later whether they are hurt or dead. Relations, facts and the crew already use
text ids, so `hamlet/17` works with them.

The game's state, and later the save file, is then the seed and the memory:
small, however big the galaxy.

Forgetting (dropping people the player has not seen for a long time, with
nothing important about them) is for later.

## Conversations from templates

A conversation file says who it is for, and is no longer named after one
character:

```json
{
	"id": "proud_gunner",
	"for": ["job gunner", "trait proud"],
	"priority": 2,
	...
}
```

- When the player talks to someone, the templates whose `for` holds are the
  candidates. The highest priority wins; between equals, the formula picks
  one from the person's id, so the same person always says the same.
- New conditions about the person: `job NAME`, `age < N`, `age >= N`. The
  others stay (`trait`, `faction`, `crew`, `weapon`...).
- Conditions about others name a tie instead of an id: `heard family bad`,
  `met friend`. They hold if any person with that tie fits.
- Text has placeholders: `{name}`, `{first_name}`, `{place}`, `{faction}`,
  and `{family}`, `{friend}`, `{rival}` (the first person with that tie).
- Facts set in a conversation are about that person unless said otherwise:
  `set asked_story` is stored as `hamlet/17.asked_story`. One that starts with
  `world.` is shared by everyone (`set world.raiders_warned`). Otherwise one
  pad warden's answer would change every pad warden.

What becomes of today's files:

| Today | Becomes |
|---|---|
| `pad_warden.json` (Tam) | a template for `job pad_warden` |
| `ana_velko.json`, `sefa_lind.json` | templates for `job gunner`, one blunt and loyal, one proud |
| `bram_okafor.json` | a template for `job pilot` |
| `station_master.json` (Marr) | stays hers, as a notable |

Their lines mostly stay. Names in them ("Ana", "Tam") become placeholders.

## Quests from templates

A quest template names roles to fill, each with conditions, some relative to
another role:

```json
{
	"id": "errand",
	"title": "An errand for {giver.first_name}",
	"roles": {
		"giver": ["job pad_warden"],
		"contact": ["job station_master", "same system as giver"]
	},
	"stages": [
		{ "text": "Take a message to {contact.name}, at {contact.place}", "done": "contact.answered" },
		{ "text": "Go back to {giver.name}", "done": "giver.heard_back" }
	]
}
```

- A quest is offered when someone who fits the first role is talked to. The
  other roles are filled from people found without searching: the
  remembered, notables, and job holders of nearby places, by number.
- Each quest taken is an instance with its own id; the people in it become
  remembered.

## News, at scale

Step 4's news goes through every pair of people, which cannot work for
millions. It becomes:

- **A place hears.** A deed is known by its place once a witness who knows it
  has been there `SPREAD_TIME`. Anyone of that place, remembered or not,
  knows what their place knows. Witnesses and the remembered still know things
  for themselves, as now.
- **Ties are looked at when someone is met,** not when news spreads: meeting
  X, the game works out X's ties from the formula, checks what X knows about
  those people, and lets X take it to heart once. Nothing runs for those not
  met.
- News from place to place (travellers, the crew) comes later. The rule stays:
  only from witnesses, over time.

## Steps

1. This file, agreed.
2. [x] **The formula:** `seeded.gd`, `population.gd`, `data/names.json`. Tests:
   the same id gives the same person, ties read the same both ways, jobs by
   number, and the cost.
3. **Generated villages:** places show people from the formula; `memory.gd`;
   relations and the crew work with person ids; Marr as a notable.
4. **Conversation templates:** `for`, priority, placeholders, ties in
   conditions, per-person facts; today's files converted.
5. **News by place,** and ties looked at on meeting.
6. **Quest templates,** with roles; today's two quests converted.

Characters step 5 (reactions outside conversations) waits until after this.

## Open questions

- The seed is fixed for now; a new game will choose one once games are saved.
- Names: one syllable table per culture to start with ("cradle"); more as
  systems are added.
