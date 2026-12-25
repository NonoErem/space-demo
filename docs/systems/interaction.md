# Deeper interaction

Status: steps 1, 2a and 2b are built. The rest of step 2 is planned in detail. The rest of what is built today: `characters.md`, `dialogue.md`, `population.md`.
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
2. [ ] **Trust, fear and promises** (at the end).
   - [x] 2a. Trust and fear: two more things a person can feel, and pressing.
   - [x] 2b. Promises: errands and word to carry, kept, given back or broken.
   - [ ] 2c. Helping: some concerns ask something of the player.
   - [ ] 2d. Confidences: keeping a secret, or not.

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
- Both can be said to somebody cold, but not at gunpoint: what they think of the
  player is no reason not to hear it.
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

## Step 2: trust, fear and promises

Today a person has one number for the player, their opinion. So someone the
player was charming to and then let down feels the same as someone they never
met, and a threat only ever backfires. Step 2 makes three of it:

| | What it is | Moves with | What it opens |
|---|---|---|---|
| liking | the opinion there is | what the player says and does | as now: they confide, they join the crew |
| trust | whether they take the player's word | promises only | secrets, requests that matter to them |
| fear | whether they dare refuse | threats and a drawn gun | answers under pressure |

They are apart on purpose: one can like somebody and not count on them, or
count on somebody one does not like.

### 2a. Trust and fear

Built, in `core/relations.gd`. Neither counts in the attitude.

**Trust** goes from -10 to 10, from 0, with its reasons. Only promises move it
(2b): those to them, and a little those to others they have heard of. So a name
for keeping one's word goes from town to town at the speed of news, not by
magic.

**Fear** goes from 0 to 10.

- Talking with a gun drawn brings it up to 2, however often; pressing (below)
  and the threats written in conversations add 1. Each is one more for a
  nervous person, and one less for a proud, stern or blunt one
  (`Character.NERVE`). So those three, about half of all people, are uneasy
  (1) but never afraid: nothing there is today makes them give in, on purpose.
- It fades by 1 a day of game time. Kept as a value and when it last grew, and
  worked out when read, so nothing runs for anyone.
- From 2 they are afraid (`Relations.AFRAID`). Nobody afraid confides:
  somebody who likes the player still gives only a hint.
- It has no list of reasons: it fades, so they would not add up.

**Pressing.** With a gun drawn, or with somebody afraid already, there is one
reply more: "You are going to answer me." It is there at the greeting, however
cold, as at gunpoint nobody can be asked politely.

- One who is afraid asks what the player wants to know: the topics of 1b, each
  once in a conversation, even one just answered with a hint. They answer as
  they would a friend, but keep a secret one.
- One who is not afraid refuses, and is not pressed again in that conversation.
- Each answer, and each refusal, costs 2 of their opinion. The first is a
  deed, so their family and friends hold it against the player once they hear;
  doing it again is no more news, or a rival could be won over by it.
- How they give in or refuse goes by their first trait (`data/manners.json`,
  `afraid` and `defy`).

In conversation files: conditions `trust OP N` and `fear OP N`, effects
`trust N REASON` and `fear +N`. The threats already written (robbing Bobbin's
stores and so on) keep backfiring, and add fear to those without nerve.

The talk screen and the crew page say it beside the mood, in words: "Yani
Varrel, gunner (hostile, afraid of you)". The crew page also says why they
trust the player or not.

### 2b. Promises

Built. A promise is to whom, what, and by when (`core/promises.gd`); what it
does to people is in `core/relations.gd`.

- **Making one is a choice.** Taking an errand, the player can say "You have my
  word" or "I will see what I can do". The second promises nothing: it can be
  done or dropped for free, and earns no trust.
- **Word to carry** (1c) can be promised too. When somebody has told such a
  worry in full, there is a reply for it: "I will tell them. You have my word."
  Not after pressing them.
- **Giving it back.** Among what one can ask, or at the greeting of one too cold
  to be asked: "I gave you my word to talk to Yalia. I cannot do it."
  The errand can still be run, for no trust.

| | Trust | Opinion |
|---|---|---|
| kept in time | +2 | +1 |
| given back in time | -1 | 0 |
| broken: the time is up | -3 | -2 |
| done after all, once broken | +1 | 0 |

- **How long.** 2 days of game time for all of them so far: an errand's
  `"days"` in `quests.json`, `WORD_DAYS` in `conversation.gd`. At cruise speed
  every trip takes minutes, so it is faster time, or forgetting, that breaks a
  promise.
- **No surprise.** The Quests page lists the promises first, with the time left.
  A day before the end a notice reminds the player, and time goes back to
  normal; so it does when one is broken.
- **They bring it up.** Somebody let down says so first thing the next time,
  once, in their own manner (`let_down`; `accept` and `release` are for the
  other two). Not at gunpoint, nor when their greeting is about something else:
  then the time after.
- **When they know.** A broken promise at once, wherever the player is; nobody
  around the player does. A word carried counts once the player has said so,
  or at the end of the time: they have found out by then, and need no telling.
  With the same worry about each other, one word keeps both promises. A confidence is the
  exception (2d).
- **A name for it.** Kept or broken, it is a deed of its own kind in the news.
  In somebody's trust, each promise to others they have heard of counts 1 or
  -1, 2 at most either way (`HEARSAY`). Asked what they have heard about the
  player, they say it.
- **Secrets.** Somebody tells their own `"secret"` concern in full from trust 2,
  if they like the player too: one promise kept to them, or two to others they
  have heard of.
- Only promises still open are looked at as time goes, a handful at a time.

### 2c. Helping

A concern can ask something of the player: a `"help"` part, beside `"word"`.
From liking 1, and trust 2 if it is a secret, the person asks: "Would you ask
in Cistern if anyone knew my mother?"

- It is an errand built from what there is (`quests.md`): someone to talk to,
  in this town or another, and an answer to bring back. No goods and no money:
  the game has neither yet.
- Eight to begin with, two for each town with people. Then more, if they are
  good to play.
- Done, it settles the concern as a word does. Three days after a concern is
  settled, by either way, they have another on their mind: the next in their own order
  (`Concerns.of()` gives the first), so the player's help changes somebody
  for good and they do not run dry.

### 2d. Confidences

- Someone who tells a secret asks the player to keep it. Saying yes is a
  promise with no end. Saying no is honest: they say no more.
- Family and friends who see that something is wrong (1b) can be told: "I know
  what it is." They are glad to know: +1 from them. It breaks the promise.
- **The one betrayed does not know at once.** Unlike other deeds, they learn
  of it as others do, by news: two hours in the same town, or never if the one told is
  on the ship and far away. Until then they greet the player as before. The
  player may own up first, which costs trust 2 rather than the 3 of a broken promise.
- A rival can be told as well: +2 from them, and the secret then goes round
  the town, so others speak of it.

### Order, and saving

2a, then 2b, 2c and 2d, each reviewed and committed apart. Nothing is saved
yet, and a promise that runs for days outlasts most sessions. So saving and
loading a game is best built between 2a and 2b, earlier than the roadmap
needs it (step 43). What step 2 adds is kept as plain data to make that easy.

### In code

| File | Change |
|---|---|
| `core/relations.gd` | trust and fear, beside opinion (2a) |
| `core/manners.gd` | giving in, and refusing (2a) |
| `core/promises.gd` | the promises, and the quests page's lines (2b) |
| `core/news.gd` | a deed says what kind it is; one can be kept from the one it was done to |
| `core/dialogue.gd`, `core/conversation.gd` | the conditions and effects; pressing; giving one's word |
| `core/quest_log.gd` | an errand's days; its end keeps the promise |
| `core/concerns.gd` | `"help"`, and the next concern once one is settled |
| `core/topics.gd` | what is told by trust and fear; telling a secret |
| `main.gd`, `pause_menu.gd` | notices, stopping faster time, the promises on the Quests page |

### How we will know it works

- **By test** (`tests/trust_test.gd` for 2a, `tests/promise_test.gd` for 2b). Fear fades by the clock; a broken promise reaches another town
  only once somebody carried it there; the one betrayed greets the player as
  before until news reaches them; the numbers above; every errand's days are
  enough for its trip.
- **By playing**, one question for each part. 2a: does pressing somebody feel
  worse than asking? 2b: is "I will see what I can do" ever the better reply?
  If not, the numbers are wrong. 2d: is one tempted to tell?

### Left for later

Threats that get a thing done rather than an answer, and what fear does to a
vote, wait for organisations (step 3): only then is there something to
force. People promising things to the player, too.
