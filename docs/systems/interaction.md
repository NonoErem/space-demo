# Deeper interaction

Status: step 1a is built. The rest of step 1 is planned in detail; step 2 only
in outline. The rest of what is built today: `characters.md`, `dialogue.md`, `population.md`.
The organisations that stand on this: `organisations.md`.

## The idea

People want things, and what you can do with them depends on what you know and
on what your word is worth. Today a person has nothing on their mind outside
an errand, one number says all they think of you, and accepting an errand costs
nothing if you forget it.

What stays true:

- Nobody is stored in advance. What is on someone's mind comes from the
  formula, like their name (`population.md`).
- Words are written for kinds of people, with conditions, never for one person.
- Nobody knows what they could not know (`characters.md`, News).

## Steps

1. [ ] **What is on their mind, and asking** (below).
   - [x] 1a. Concerns: everyone has one, and can be asked about it.
   - [ ] 1b. Asking about people, places and news.
   - [ ] 1c. Carrying word: telling someone what another said about them.
2. [ ] **Trust, fear and promises** (outline at the end).

## Step 1a: concerns

A concern is one thing on someone's mind: a want or a worry. Everyone has one.

`data/concerns.json`, 69 to start with:

```json
{
	"night_shift": {
		"for": ["place firn"],
		"about": { "tie": "family", "when": ["job none", "age >= 25", "age < 50"] },
		"weight": 5,
		"hint": "I sleep badly. It is nothing.",
		"told": "{about} is on the night shift down the mine. I lie there and count the hours until I hear the door.",
		"of": "They cannot sleep while {about} is down the mine."
	}
}
```

| Part | Says |
|---|---|
| `for` | whom it fits: the conditions of a conversation template |
| `about` | someone it concerns, if anyone: a tie, and conditions on that person. Without such a person, the concern does not fit |
| `weight` | how common it is next to others that fit; 1 if not given. Those of a town have about 3, so that a town sounds like itself, and those of a job more, as few have the job |
| `hint` | what a stranger is told |
| `told` | what someone they are friendly with is told (`attitude >= 1`, as for joining the crew) |
| `of` | how somebody else puts it (step 1b) |

- The formula gives ages and households, not who is whose parent. So lines
  use the person's name, or "family", and never "my son".
- A few concerns fit anyone, so that everyone has one; the test checks it.
  The rest are for a town, a job, an age or a tie.
- A notable's is named in `characters.json` (`"concern": ID`), or they have
  none: the formula goes by age and place, which they lack.
- Each is picked without looking at the others', so two about the same thing
  must not contradict each other: those whose family is down the mine are 25
  or more, those kept out of it under 25.

### Which one is theirs

Each concern that fits gets a score from the person's id and the concern's id
(`Seeded`), raised by its weight, and the highest wins. This is called
rendezvous hashing. The simpler way, picking by position in the list, would
change nearly everyone's concern each time one is added to the file. Here,
adding one changes only the people it wins. It also gives a second choice, for
when the first is settled (step 2).

It is worked out when someone is talked to (about 0.6 ms), never for a whole
place.

### Manner

Two people with the same concern should not say it the same way. Each speaks in
the manner of their first trait: `data/manners.json` gives each of the ten
traits a few ways to tell something (`tell`), to hold it back (`hold`) and to
turn to something else (`more`).

> *nervous*: "You will not repeat this? {told}"
>
> *blunt*: "Since you ask. {told}"

The formula picks which of the few, so a person always speaks the same way.

### In a conversation

- A node of a conversation file can say `"ask": true`. Its replies are then
  followed by "How are things with you?", once in a conversation. It is on the
  ordinary greetings of every file (`hello`, `welcome_back`), not on those at
  gunpoint or for someone put out with the player.
- After the answer, the player ends the talk, or asks something else: back to
  the same replies, without being greeted again.
- The answer is the hint or what they tell a friend. Being told is
  remembered: the player now knows that concern (`core/knowledge.gd`).
- Knowing it does nothing more until 1b and 1c.

## Step 1b: asking about others

"How are things with you?" becomes "Can I ask you something?", which opens a
list of what the player can ask this person about:

| Topic | On the list when | The answer |
|---|---|---|
| themselves | always | their concern (1a) |
| a person | the player has talked to them, or been told of them, and they are tied to the speaker or have a job in the speaker's place | what they are to the speaker, and their job |
| a place | the player has been there, or been told of it | how the speaker's town sees it |
| news | the speaker has heard of something the player did | the latest of it, as they see it |

- At most seven topics, and "Never mind": the ones the player learnt of last
  come first. Number keys keep working.
- Of a person's concern: family and friends tell it only to someone they are
  friendly with; a rival tells it to anyone.
- A speaker knows those they are tied to and those with a job in their own
  place. The list never offers a person they could not know.
- An answer that names someone new makes them a topic from then on. So one
  conversation leads to the next.
- Lines for places are in `data/topics.json`, by who speaks and what about,
  with the same conditions.
- News says only what `news.gd` says they know.

The pause menu gets a **People** page: those the player has talked to, where
they live, and what the player has been told about them and by whom.

## Step 1c: carrying word

When the player knows a concern that is about someone, and talks to that
someone, a reply is offered: "{first_name} worries about you."

- They answer in their manner. Their opinion of the player goes up by 1, once.
- The next time the player talks to the one who worried, they can say they
  passed it on: +1 there too, once.
- Only what the player was told in full, not a hint.

This is the first use for what one has learnt, and stays kind on purpose.
Telling a rival, or being asked to keep something quiet, needs trust to mean
anything: step 2.

## How we will know it works

The risk is that generated talk all sounds alike, so step 1a ends with a
check before anything stands on it. The first 34 concerns failed it: too many
people said the same thing word for word, and hardly anyone in Firn spoke of
the mine. Hence twice as many, and the weights of a town's own.

- **By reading.** `tools/meet_people.gd` prints what the people shown in a
  town say when asked, to a stranger and to a friend. If ten people in Firn do not read as ten people, we
  fix the lines, the manners or the number of concerns first.
- **By test**, for the twelve people a town shows, at each hour of a day: at
  least 6 different concerns, and 8 on average (it is about 9); none held by
  more than 4; at most 2 answers said twice word for word. Which people are
  shown is chance, so a town where everyone differs always cannot be had
  without people changing their minds by who stands near them. Bobbin shows
  all of its forty, with at least 20 between them.

## In code

| File | Change |
|---|---|
| `core/concerns.gd` | reads and checks the file; whose concern is which |
| `core/manners.gd` | reads and checks the file; dresses an answer |
| `core/knowledge.gd` | what each person has told the player; kept by `relations.gd` (`knowledge`). About others, 1b |
| `core/topics.gd` (new, 1b) | what someone can be asked, and what they answer |
| `core/dialogue.gd` | `"ask"` on a node |
| `core/conversation.gd` | the asking part of a conversation, beside the file's nodes |
| `core/cast.gd` | a notable's `concern`: Marr's is `late_supplies` |
| `pause_menu.gd` (1b) | the People page |

`talk_screen.gd` stays as it is: it shows a line and replies, wherever they
come from.

Tests: `tests/concerns_test.gd` for 1a (the same person always has the same
one; everyone has one; adding one to the list changes only those it wins; the
checks above; time taken), `tests/topics_test.gd` for 1b and 1c, and asking
someone in the running game in `talk_scene_test.gd`.

## Step 2, in outline: trust, fear and promises

- **Liking, trust, fear.** Opinion stays as liking. Trust is whether they take
  the player's word, and moves with promises. Fear moves with threats. Some
  replies then ask for one and not another: a threat gets an answer from
  someone who fears the player, and costs liking for good.
- **Promises.** What was promised, to whom, and by when in game time. Errands
  become promises. Kept or broken, a promise is a deed, so others hear of it
  through witnesses, over time.
- **Settling a concern.** Some can be helped by a promise kept; the person
  then has their second one on their mind.
- **Confidences.** Someone can ask that a thing go no further. Telling it is
  a deed too, but the one betrayed learns of it only once word reaches them,
  unlike other deeds, which the one concerned knows at once.

To settle when we get there: how much fear fades, and how long promises run.
