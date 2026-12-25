# Deeper interaction

Status: step 1 is built. Step 2 is only in outline. The rest of what is built today: `characters.md`, `dialogue.md`, `population.md`.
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

1. [x] **What is on their mind, and asking** (below).
   - [x] 1a. Concerns: everyone has one, and can be asked about it.
   - [x] 1b. Asking about people, places and news.
   - [x] 1c. Carrying word: telling someone what another said about them.
2. [ ] **Trust, fear and promises** (outline at the end).

## Step 1a: concerns

A concern is one thing on someone's mind: a want or a worry. Everyone has one.

`data/concerns.json`, 71 of them:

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
| `secret` | `true` if nobody else knows it (step 1b) |
| `strained` | `true` if they have fallen out with the one it is about: then they do not speak of them as a friend (step 1b) |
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
turn to something else (`more`), and to let the player ask (`ask`).

> *nervous*: "You will not repeat this? {told}"
>
> *blunt*: "Since you ask. {told}"

The formula picks which of the few, so a person always speaks the same way.

### In a conversation

- A node of a conversation file can say `"ask": true`. Its replies are then
  followed by "Can I ask you something?". It is on the
  ordinary greetings of every file (`hello`, `welcome_back`), not on those at
  gunpoint or for someone put out with the player.
- After an answer, the player asks something else, goes back to the same
  replies, without being greeted again, or ends the talk.
- The answer is the hint or what they tell a friend. Being told is
  remembered: the player now knows that concern (`core/knowledge.gd`).
- What knowing it is good for: step 1c.

## Step 1b: asking about others

"How are things with you?" is one of several things now: "Can I ask you
something?" opens a list, `core/topics.gd`:

| Topic | On the list when | The answer |
|---|---|---|
| How are things with you? | always | their concern (1a) |
| Who are your people? | for one from the formula | who they live with, by name; to one they are friendly with, a friend of theirs too |
| What have you heard about me? | they have heard of something the player did to somebody else | the latest of it, and what they make of it |
| What do you know about somebody? | the player has met or heard of them, and the speaker knows them | what they are to the speaker, what they are like, and maybe what is on their mind |
| What do you make of a place? | the player has met somebody from there, or heard of it | how the speaker's town sees it |

- A speaker knows those they are tied to, and those with a job in their own
  place. The list never offers a person they could not know.
- What someone is like goes by that person's first trait, put well by family,
  friends and those who know them by their job, and badly by a rival.
- What is on someone's mind, family and friends tell only to one they are
  friendly with; a rival tells it to anyone; those who know them by their job
  do not know it.
- A concern marked `"secret"` (a dozen) is one nobody else knows. Family and
  friends then say only that there is something, a rival nothing, so the player has to be told
  by the person themselves.
- Someone a concern is about does not speak of it: they may not know. The
  player can tell them: step 1c.
- An answer that names someone, or another place, puts them on the list from
  then on, there and in later conversations. So one conversation leads to the
  next.
- At most seven topics and "Never mind", so that the number keys do: the
  first three above, then people and places in turn, those last mentioned
  first. Each once in a conversation.
- The lines are in `data/topics.json`: for places, by who speaks, with the
  conditions of a conversation template; for people, by tie and by trait. News
  says only what `news.gd` says they know.

The pause menu's **People** page (`core/knowledge.gd`) lists those the player
has met or heard of, the last mentioned first, 30 at most: who they are, whose
family or friend, what they said themselves, and what others said of them.

A place shows twelve people of its hundreds, so somebody the player has heard
of would most often not be there to be met: step 1c sees to that.

## Step 1c: carrying word

When someone has told the player in full what worries them about somebody, and
the player meets that somebody, a reply is offered for it, such as "Lath
worries when you go out into the desert."

- They reply in words written for that concern. Their opinion of the player
  goes up by 1, once.
- The next time the player talks to the one who worried, they can say "I told
  Yalia.": +1 there too, once.
- They need some hours of game time (`Knowledge.TALKED_OVER`) to talk it over.
  Then it is off their mind: asked how things are, they say how it went, family and friends no longer mention it, and friends who had fallen out
  are friends again.
- Two with the same worry about each other need one word only: it settles both.
- A hint is not enough to carry, nor is what others said. No secret can be
  carried, nor a rival's grudge.

The four texts are a concern's `"word"` in `data/concerns.json`: what the
player says (`say`), the answer (`reply`), what the one who worried says when
told (`back`), and what they say from then on (`after`). Eleven concerns have
one.

**Meeting those one has heard of.** On landing, a place first shows those with
a job on the pad, then up to four people the player would look for
(`Knowledge.sought()`): those with word to give or to get, then those heard of
and not met. One whose house is far off waits by the door of a place to visit
near the pad, and none of them stands in a wall or in somebody else. Bobbin shows everyone already. The prompt names those the player
has met or heard of ("Press E to talk to Yani Varrel"), and the People page
says who could be told what.

This is the first use for what one has learnt, and stays kind on purpose.
Telling a rival, or being asked to keep something quiet, needs trust to mean
anything: step 2.

## How we will know it works

The risk is that generated talk all sounds alike, so step 1a ends with a
check before anything stands on it. The first 34 concerns failed it: too many
people said the same thing word for word, and hardly anyone in Firn spoke of
the mine. Hence twice as many, and the weights of a town's own.

- **By reading.** `tools/meet_people.gd` prints what the people shown in a
  town say when asked, to a stranger and to a friend, about themselves and
  about the rest. If ten people in Firn do not read as ten people, we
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
| `core/knowledge.gd` | what people have told the player, of themselves and of others, and the People page; kept by `relations.gd` (`knowledge`) |
| `core/topics.gd` | what someone can be asked, and what they answer |
| `core/dialogue.gd` | `"ask"` on a node |
| `core/conversation.gd` | the asking part of a conversation, beside the file's nodes |
| `core/cast.gd` | a notable's `concern`: Marr's is `late_supplies` |
| `core/place.gd` | shows those the player would look for |
| `pause_menu.gd` | the People page |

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
