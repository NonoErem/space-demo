# Characters

The game is partly about meeting people, so how characters react should feel
well rounded. Their reactions depend on what they see and on who they are. This
file is the plan for the whole system. `dialogue.md` and `crew.md` describe what
is built today.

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
3. [ ] **Weapons and clothes**.
   - The weapon is not carried, holstered and visible, or drawn. Talking no
     longer puts it away.
   - A drawn weapon changes the conversation: fear, anger, or threats that work
     on some characters and backfire on others.
   - Outfits carry tags (work clothes, militia uniform, armour, finery). They
     are changed at a locker aboard. Villagers wear their faction's colours.
4. [ ] **Relationships between characters**: family, friends, rivals. What the
   player does to one person echoes to those close to them, and characters talk
   about each other.
5. [ ] **Reactions outside conversations**.
   - Residents turn to look at the player and remark on them as they pass.
   - They back away from a drawn weapon.
   - The crew comment on what happens.
6. [ ] **The crew's own feelings**. The player's actions change what the crew
   think, for example attacking a crew member's faction. A crew member who is
   unhappy enough leaves.

## Characters (`data/characters.json`, `core/cast.gd`)

| Character | Faction | Role | Traits |
|---|---|---|---|
| Tam Orrel, pad warden | Hamlet | | warm, curious |
| Ana Velko | Hamlet | gunner | blunt, loyal |
| Bram Okafor | Hamlet | pilot | proud, warm |
| Sefa Lind | Hamlet | gunner | proud, cautious |
| Ilse Marr, station master | Lantern Authority | | stern, cautious |

- Each has a conversation, `data/dialogue/<id>.json`. Places and stations
  name who is there by id, so where someone lives is the places' data, not
  theirs.
- Traits come from a fixed list (`Character.TRAITS`): blunt, cautious,
  curious, greedy, kind, loyal, nervous, proud, stern, warm. For now only
  conversations ask about them (`trait NAME`).
- Files that name an unknown faction, role or trait are refused, with the
  reason.

## Factions (`data/factions.json`, `core/factions.gd`)

| Faction | Allies | Enemies |
|---|---|---|
| Hamlet | Lantern Authority | Raiders |
| Lantern Authority | Hamlet | Raiders |
| Raiders | | Hamlet, Lantern Authority |

Ties go both ways, and the file is refused if they do not match.

## Standing and attitude (`core/relations.gd`)

- The player has a standing with each faction, starting at 0, with its reasons,
  as a character's opinion has.
- A change spreads one step: half as much to the faction's allies, and half
  the other way to its enemies, rounded towards nothing. A change of 1 stays
  where it is.
- What changes it:
  - a conversation (`standing N REASON`, `dialogue.md`), each reply once;
  - each enemy ship shot down: -2 with the Raiders, so +1 with Hamlet and
    Lantern.
- A character's **attitude** is their opinion plus the standing with their
  faction. Their mood, the greeting they choose and whether they would join
  the crew follow it.
- Neither opinion nor standing goes beyond -100 or 100. The ripple still
  spreads from a faction already at the limit: with the Raiders at -100, each
  ship shot down still pleases Hamlet and Lantern.
- The pause menu's Factions page lists each standing and why. The crew page
  gives each member's attitude, opinion and standing.
- Not saved when the game closes.

Saving matters much more once relationships last, and nothing is saved yet. A
save system should come soon after steps 1 and 2, as a step of its own.
