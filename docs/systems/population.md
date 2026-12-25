# Population: people from a formula

Status: built (the formula, generated villages, conversation and quest
templates, news by place). Hamlet's people, the pad warden, gunners and pilot
among them, come from the formula; Marr stays a notable.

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
	"jobs": [ ["pad_warden", 1], ["gunner", 2], ["pilot", 1] ],
	"household": [1, 5]
}
```

- `count`: how many live there. A village has tens, a city could have
  millions: nothing grows with it but the numbers allowed. A place with a
  town gives none: it comes from the town's beds (`towns.md`).
- `jobs`: jobs given in order, from number 0. In Hamlet, person 0 is the pad
  warden, persons 1 and 2 are gunners and person 3 the pilot. So whoever has a job is found by
  number, without searching.
- `household`: the smallest and largest household. Households follow each
  other in order (persons 0–3, then 4–5...), their sizes from the formula,
  in blocks of twice the largest, so that finding one looks at a block only.
  Each size is picked from those that leave a rest that can still be split
  into households in range, so any range works, `[6, 7]` included. Only the
  last, at the end of the place, may be smaller than the smallest.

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

A place shows at most `Place.SHOWN` people at once (12), so a city costs no
more than a village (`Place.show_people`):

- residents written in the place's file (notables) always;
- then those with a job, on the pad, clear of a ship at its centre;
- then up to `Place.SOUGHT` (4) people the player would look for: those with
  word to give or to get, and those heard of but not met (`interaction.md`,
  step 1c);
- then others picked by the formula from the place's id and the hour of game
  time, each by a house the formula picks;
- never those away: the crew stay aboard.

A sealed outpost shows everyone, 48 at most, nearly all of them inside
(`towns.md`, "Sealed outposts").

The same hour shows the same people, but for those looked for. The game chooses again when the ship
lands (`main._update_shown_people`), while the player is still aboard, so
nobody vanishes in front of them. Only the remembered keep anything.

### Cost

Making one person must take well under 0.1 ms, and a shown village under 2 ms.
Tests measure it: about 40 µs for a person, 160 µs for all their ties, in a
place of 50 million.

The game's seed is `Population.GAME_SEED` for now. Each place keeps the value
of the seed and its own id, and adds to it the person's number and the
field's name (`Seeded.step`), so a person costs a few dozen mixes.

## Notables

A notable is written in `data/characters.json`, with their own id, and speaks
from their own conversation file. Marr, the station master, is the only one
today. Future story characters would be notables too.

Later, a notable could take a person id (`"at": "lantern_station/0"`), their
fields replacing the formula's. For now they keep their own ids.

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
	...
}
```

- `for` takes conditions about the person only: `job NAME` (`job none` for
  no job), `trait NAME`, `faction NAME`, `place NAME`, `age OP N`, each maybe with `not`.
  An empty list is for anyone (`villager.json`); `elder.json` is for those of
  65 or more without a job.
- When the player talks to someone from the formula, the templates that fit
  are the candidates (`Dialogue.for_character`). The one with the most
  conditions wins; between equals, the formula picks one from the person's
  id, so the same person always says the same.
- Conditions about others name a tie instead of an id: `heard family bad`,
  `met friend`. They hold if anyone with that tie fits, looking only at the
  deeds the speaker has heard of, or the people the player has talked to.
- Text has placeholders: `{name}`, `{first_name}`, `{place}`, `{faction}`
  (the name of their place's faction: some come from allies), and
  `{family}`, `{friend}`, `{rival}`: the first name of the one a tie
  condition found, else the nearest by number with that tie, else "someone".
  A node's text uses what its greeting, or the replies that led to it, found;
  a reply's text adds what its own conditions found; only lists that all held
  count. A file that names another placeholder is refused.
- Facts are shared unless they start with `self.`: `set self.praised_fighting`
  is stored as `hamlet/0.praised_fighting`, so one pad warden's praise does
  not silence the others. Shared facts are what quests follow (the pad
  warden's errand to Marr), so they are the usual kind.
- The talk panel shows the person's job after their name ("Yani Varrel,
  gunner").

Today's files:

| Before | Now |
|---|---|
| `pad_warden.json` (Tam) | a template for `job pad_warden` |
| `ana_velko.json` | `gunner.json`, for `job gunner` |
| `sefa_lind.json` | `proud_gunner.json`, for `job gunner`, `trait proud` |
| `bram_okafor.json` | `pilot.json`, for `job pilot` |
| (new) | `villager.json`, for anyone else |
| (new) | `cistern_warden.json`, for `job pad_warden`, `faction cistern`; `cistern_pilot.json`, for its pilot; `cistern_villager.json`, for its others but the gunner |
| (new) | `firn_warden.json`, `firn_pilot.json` and `firn_villager.json`, the same for `faction firn` |
| (new) | ten `bobbin_*.json`, for `place bobbin`: one for each job, `bobbin_resident.json` and `bobbin_elder.json` for those without one. By place, not faction, as some of its people come from Lantern |
| `station_master.json` (Marr) | stays hers, as a notable |

Their lines mostly stay, names made placeholders. The lines that named other
characters (`heard ana_velko`, "Who is Sefa to you?") now name ties instead
(`characters.md`, News).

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

- A quest is offered when someone who fits the first role is talked to
  (`offers QUEST`). The other roles are filled from people found without
  searching: job holders of the giver's place, or of the one the role names
  (`place firn`), by number, the notables and the remembered.
- Each quest taken is a copy with its own id (`lamps_errand/hamlet/0`); the
  people in it become remembered. Stages are done by talking to a role
  (`"by"`) or by a fact (`"done"`). See `quests.md`.
- Places are not yet near or far from each other, so job holders of another
  place are looked at only if the role names it; a notable has no place, so
  "at Lantern station" stays written in the text.

## News, at scale

News went through every pair of people placed, which cannot work for
millions. Now (`characters.md`, News):

- **A place hears.** A deed is known by its place once a witness who knows it
  has been there `SPREAD_TIME`. Anyone of that place, remembered or not,
  knows what their place knows. Witnesses and the remembered still know things
  for themselves, as now.
- **Ties are looked at when someone is met,** not when news spreads: meeting
  X, the game works out X's ties from the formula, checks what X knows about
  those people, and lets X take it to heart once. Nothing runs for those not
  met.
- **The crew carry it:** one placed away from home (the crew, a station's
  character) hears what a place knows after `SPREAD_TIME` there, and tells
  the next place they stay in as a witness would.
- Travellers among the people of the formula come later. The rule stays: only
  from witnesses, over time.

## Steps

1. This file, agreed.
2. [x] **The formula:** `seeded.gd`, `population.gd`, `data/names.json`. Tests:
   the same id gives the same person, ties read the same both ways, jobs by
   number, and the cost.
3. [x] **Generated villages:** places show people from the formula, chosen
   again on landing; `memory.gd`; relations and the crew work with person
   ids; Marr as a notable. Also the start of templates: `for`, placeholders,
   `self.` facts; today's files converted.
4. [x] **Conversation templates, the rest:** ties in conditions, `age`,
   `job none`, more placeholders; the lines about others restored by tie;
   `elder.json`.
5. [x] **News by place,** and ties looked at on meeting.
6. [x] **Quest templates,** with roles; today's two quests converted.

Characters step 5 (reactions outside conversations) waits until after this.

## Open questions

- The seed is fixed for now; a new game will choose one once games are saved.
- Names: one syllable table per culture to start with ("cradle"); more as
  systems are added.
