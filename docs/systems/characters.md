# Characters

The game is partly about meeting people, so how characters react should feel
well rounded. Their reactions depend on what they see and on who they are. This
file is the plan for the whole system. `dialogue.md` and `crew.md` describe what
is built today. What comes next, wants, trust and promises, is planned in
`interaction.md`, and organisations in `organisations.md`.

## The idea

Every interaction goes through two things, both in `core/`:

1. **What a character sees**: what the player wears, whether a weapon is
   hidden, visible or drawn, the player's crew, the player's standing with the
   character's faction, and what the character remembers of the player.
2. **What they make of it**: this depends on who they are. Their faction,
   their traits (nervous, proud, greedy...) and the people they care about.

Conversations, greetings and, later, reactions outside conversations all read
from that same picture. A new thing to see, such as reputation, then counts
everywhere at once.

## Steps

1. [x] **Conditions and effects in dialogue**. A reply or a greeting depends on
   a list of conditions and has a list of effects (`dialogue.md`). An opinion
   change carries its reason, and the crew page shows why each member feels as
   they do.
2. [x] **Characters and factions as data** (below).
3. **Weapons and clothes**.
   - [x] 3a. The gun is not carried, holstered, or drawn, and characters
     react to it (below).
   - [x] 3b. Outfits with tags, chosen in a wardrobe aboard with whether to
     carry the gun. Villagers and crew wear their faction's colours (below).
4. [x] **Relationships between characters**: family, friends, rivals. What the
   player does to one person echoes to those close to them once they hear of
   it, and characters talk about each other (below).
5. [ ] **Reactions outside conversations**.
   - Residents turn to look at the player and remark on them as they pass.
   - They back away from a drawn weapon.
   - The crew comment on what happens.
6. [x] **The crew's own feelings**. The player's actions change what the crew
   think, for example attacking a crew member's faction. A crew member who is
   unhappy enough leaves. The first version is simple on purpose, and is to
   be improved later: see "The crew's feelings, later" below. (`crew.md`,
   Feelings.)

## Characters (`data/characters.json`, `core/cast.gd`)

Most people come from a formula (`population.md`): Hamlet's pad warden, its
gunners, its pilot and everyone else there. Their conversations are templates
chosen by job and traits. The file lists only the notables:

| Character | Faction | Role | Traits |
|---|---|---|---|
| Ilse Marr, station master | Lantern Authority | | stern, cautious |

- A notable has a conversation of their own, `data/dialogue/<id>.json`, and
  may have a `job`, one word, that conversations and quest roles ask about:
  Marr's is `station_master` (`quests.md`). `concern` is what is on their mind
  (`interaction.md`).
  Places and stations name who is there by id, so where someone lives is the
  places' data, not theirs.
- Traits come from a fixed list (`Character.TRAITS`): blunt, cautious,
  curious, greedy, kind, loyal, nervous, proud, stern, warm. For now only
  conversations ask about them (`trait NAME`).
- Files that name an unknown faction, role or trait are refused, with the
  reason.

### Ties

- People from the formula are tied by it: a household is family, and a few
  of those close in number are friends or rivals (`population.md`).
- `"ties"` in `data/characters.json` names others in the cast with one of
  `Character.TIES`: family, friend, rival. A tie must be written the same on
  both sides, or the file is refused.

## News (`core/news.gd`)

Nobody learns what the player did by magic. Each time the player's choices
change someone's opinion, that is a deed, and:

- The one it was done to knows at once, and so do the witnesses: villagers
  within 25 m of the player (`HEARING` in `main.gd`) and on the same side of a
  sealed outpost's walls, or the crew when the player is aboard.
- **A place hears,** not each person in it: once one who knows has been there,
  with the news, for 2 hours of game time (`SPREAD_TIME`), counting from when
  they came. Then everyone of that place knows it, shown or not, met or not.
- One the game has ever placed away from home (the crew, a station's
  character) knows only for themselves from then on: what their home knew
  when they left, and what a place knows once they have been there 2 hours,
  home included on coming back. They tell the places they stay in, so the
  crew carry news; a gunner on the ship does not know what Hamlet heard since.
  One no longer placed (a crew member left behind) is nowhere, for now.
- Where people are, in every star system, not only the one the player is in:
  people from the formula at home, a station's character at their station,
  the crew with the ship (at the place it has landed in, or the station it is
  docked at, otherwise on their own aboard).
- Looked at as time goes: only what those who know have not yet told the
  place they are in, and what those placed away have not yet heard there.
  Never everyone of a place, nor all that is known again each step.
- The game's clock is the time warp's (`TimeWarp.elapsed`), so faster time
  aboard, landed, lets news travel.
- Having heard of a deed done to someone they are tied to changes their
  opinion by half of what it changed, rounded towards nothing: the same way
  for family and friends, the other way for a rival. The reason reads "how you
  treated my friend Yani". It counts when the player meets them (talks to
  them; the crew are met all the time), once a deed, or at once for a
  witness. Nothing runs for those not met. An echo is not a deed, so it goes
  no further.
- Conversations ask what the character has heard (`heard ID good|bad`, or
  `heard TIE good|bad` about anyone tied to them) and whom the player has
  met (`met ID`, `met TIE`, recorded by talking to them).

What characters say of each other, by tie, naming whom they mean:

- The pad warden speaks for a friend the player treated badly.
- A gunner warns the player off being hard on their family, and talks about
  the family member the player has met.
- A proud gunner asks the player to look after the family member they met,
  and does not forget them being treated badly.
- A pilot is put out to hear the player was good to their rival, and says
  what they think of a rival the player has met.

Still instant, to move onto news later: the standing with a faction and its
ripple to allies and enemies, and shooting down a faction's ship.

## The crew's feelings, later

Step 6 starts simple. To improve once it is built: feelings that fade or
grow with time, pay and needs, fear in a hard fight, crew members' feelings
for each other aboard, and leaving in a believable way (walking off at their
home, not vanishing). News of a ship shot down, for those not
aboard to see it, reacted to by faction.

## Factions (`data/factions.json`, `core/factions.gd`)

| Faction | Allies | Enemies |
|---|---|---|
| Hamlet | Lantern Authority | Raiders |
| Lantern Authority | Hamlet, Bobbin | Raiders |
| Cistern | | Raiders |
| Firn | | Raiders |
| Bobbin | Lantern Authority | Raiders |
| Raiders | | Hamlet, Lantern Authority, Cistern, Firn, Bobbin |

Ties go both ways, and the file is refused if they do not match.

## Standing and attitude (`core/relations.gd`)

- The player has a standing with each faction, starting at 0, with its reasons,
  as a character's opinion has.
- A change spreads one step: half as much to the faction's allies, and half
  the other way to its enemies, rounded towards nothing. A change of 1 stays
  where it is.
- What changes it:
  - a conversation (`standing N REASON`, `dialogue.md`), each reply once;
  - each enemy ship shot down: -2 with the Raiders, so +1 with Hamlet,
    Lantern, Cistern, Firn and Bobbin.
- A character's **attitude** is their opinion, plus the standing with their
  faction, plus how they take the player's looks (below). Their mood, shown
  as they talk, and whether they would join the crew follow it. Greetings
  about the past ("You again", "Good to see you again") follow the opinion
  alone.
- Neither opinion nor standing goes beyond -100 or 100. The ripple still
  spreads from a faction already at the limit: with the Raiders at -100, each
  ship shot down still pleases Hamlet, Lantern,
  Cistern, Firn and Bobbin.
- The pause menu's Factions page lists each standing and why. The crew page
  gives each member's attitude, opinion, standing and, if it counts, looks.
- Not saved when the game closes.

## Looks (`core/looks.gd`)

What others see of the player, as tags:

| Tag | Seen when |
|---|---|
| `armed` | the gun is holstered or drawn |
| `gun_drawn` | the gun is drawn |
| `armour`, `plain`, `wealthy` | the clothes say so (below) |

- The gun is holstered from the start, with the flight suit on. Q draws the
  gun and puts it back. The readouts say both: "Gun holstered, flight suit".
- While a tag is seen, it changes the attitude of those who react to it, by
  their faction (`"reacts"` in `data/factions.json`) and by their traits
  (`Character.REACTIONS`). It changes back once the tag goes.

| Who | Tag | Change |
|---|---|---|
| Hamlet | `gun_drawn`, `armour`, `plain` | -1, -1, +1 |
| Lantern Authority | `gun_drawn`, `wealthy` | -2, +1 |
| Cistern | `gun_drawn`, `wealthy` | -2, +1 |
| Firn | `gun_drawn`, `plain` | -2, +1 |
| Bobbin | `gun_drawn`, `plain` | -3, +1 |
| nervous | `armed`, `gun_drawn`, `armour` | -1, -2 more, -1 |
| cautious, kind | `gun_drawn` | -1 |
| stern | `armed`, `armour` | -1, -1 |
| greedy | `wealthy` | +1 |
| proud | `plain` | -1 |

- The crew page shows it after the standing: "looks -1".

### The wardrobe (`data/outfits.json`, `core/wardrobe.gd`)

| Outfit | Tags |
|---|---|
| Flight suit | (none) |
| Work clothes | `plain` |
| Armoured vest | `armour` |
| Good coat | `wealthy` |

- I, standing on the floor aboard with empty hands, opens the wardrobe. The
  player stands still and the mouse is free; I or Close shuts it. Opening it
  puts a drawn gun away. Floating, or holding something, it says why not.
- Each outfit can be put on, and the gun left aboard or taken. Left aboard,
  nobody sees a gun, and Q says it is in the wardrobe.
- Marr remarks on armour when she sees it, until the player answers her.
- An outfit names only tags in `Looks.OUTFIT_TAGS`; the file is refused
  otherwise. Conversations ask with `wearing TAG`.

### Colours

Villagers and crew wear their faction's colour (`"colour"` in
`data/factions.json`): orange for Hamlet, blue for Lantern, teal for
Cistern, yellow for Firn, violet for Bobbin, red for the Raiders.

### At gunpoint

- E talks with the gun drawn, and it stays drawn.
- The first time each character is talked to at gunpoint, their opinion drops
  by 3: "you drew a gun on me". It frightens about half of them, and those
  can be pressed for answers (`interaction.md`, step 2a). Every greeting at gunpoint comes before the
  others, and each character has their own.
- Each can be answered by holstering the gun and apologising (+1, then the
  conversation carries on), or by leaving.
- Threats, which backfire, and frighten those who can be frightened:
  - Hamlet's pad warden, asked who is worth robbing: -2, and -1 with Hamlet.
  - Cistern's pad warden, asked the price of the water tank: -2, and -1 with
    Cistern.
  - Firn's pad warden, told the reactor could be shut down: -2, and -1 with
    Firn.
  - An engineer of Bobbin, told the air could be let out, or its storekeeper,
    robbed: -2, and -1 with Bobbin.
  - A pilot, told to fly the player off at gunpoint: -2, they refuse.
  - A proud gunner, told to hand over their rifle: -3.
  - Marr, told to open the station stores: -3, and -3 with Lantern (so -1
    with Hamlet), and she sounds the alarm.
- Marr's is written but cannot happen yet: the ship docks only from the
  pilot's seat, which holsters the gun, and nobody stands up while docked. It
  waits for walking aboard stations.

Saving matters much more once relationships last, and nothing is saved yet. A
save system should come soon after steps 1 and 2, as a step of its own.
