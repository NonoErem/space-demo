# Space combat

Built one step at a time. So far: enemy ships that fight, as many as wanted,
help to aim at them, and crew to work your cannons and fly your ship while you
work one (`crew.md`).

## A fight

- From either seat, K adds an enemy, moving and headed as your ship is: the first
  600 m ahead, the next ones in a cross round that place (right, left, above,
  below, 150 m further out each time), at the first place with no enemy within
  75 m and 50 m clear of any surface. Not when docked or cruising.
- The first enemy starts a fight: your hull is made whole. Adding more does not
  mend it. There is no limit to how many; each costs a little time every step.
- Beyond 50 km an enemy is forgotten. It also stays behind when you go through a
  portal.
- There is no faster time while one is around.
- Ships do not collide.

## The enemy

- It is a ship like yours, with the same limits and cannon, flown by the same
  rules with flight assist on.
- Staying off the ground comes first: if it is, or in 4 s would be, below 50 m, it
  noses up, rolls upright and thrusts away. Over heights (`biomes.md`) the
  ground is the mountains', and it also looks 1, 2 and 4 s ahead along its way,
  for ground rising in front.
- It attacks in passes: it closes in, eases off inside 400 m, breaks away at
  200 m and turns back at 600 m.
- It steers at its own lead point (see Aiming help), turning harder the further
  off it is and as fast as the point itself moves. The flying (steering, the
  ground, the passes) is `core/pilot.gd`, shared with your AI pilot.
- It fires within 1 km when its nose is near enough that point, in bursts of 1 s
  with 1 s between. Its aim wanders by up to about 1.7 degrees each way, so that
  it is not perfect.
- It leaves a docked ship alone.
- A landed ship is nearly safe from it: its dives stop too high to shoot well.
- Flight assist keeps it moving relative to the nearby planet or moon. If you are
  in orbit, it brakes to that and is soon left far behind.

## Auto gunners (`core/auto_gunner.gd`)

Each of your cannons with a crew gunner at it (`crew.md`) fires on its own at
enemies, while the gunners fire at will. They start so; J from the pilot's seat
tells them to hold fire, and again to fire. Without a gunner, a cannon fires
only while you sit at it.

- Each takes the nearest enemy it has a shot at (a lead, see Aiming help), from
  its own muzzle, and turns its cannon towards the lead.
- It fires within 1 km of the meeting point, when the lead is inside its
  cannon's arc and the barrel within 16 m of it there, as the enemy does. Its aim
  wanders by up to about 1.7 degrees on each of two axes, so that it is not
  perfect.
- Of several enemies, each takes the nearest it can shoot at (in reach and inside
  its arc), else the nearest with a lead.
- With the lead outside its arc, it waits at the edge nearest it. With no enemy
  in reach, it turns its cannon back to the way it faces; so do they all while
  holding fire, and a cannon nobody sits at.
- Not at the cannon the player sits at, and not docked; the cannons' own rules
  apply too (no firing in cruise). There is no faster time while an enemy is
  around, so they never fire in it.
- The readouts say whether they fire, who is at each cannon, and which are
  working at the enemy (in reach and inside the arc).

Measured in headless duels, with the auto gunners off, from the start of a fight, with the ship's controls
held, with the figures flown before ship designs (the enemy now turns as fast as
the design lets the ship, yaw half as fast again): its first hit comes after 4 to 7 s; a ship holding still is destroyed after
about 20 s, one turning hard after 30 to 40 s.

Its cannon, unlike yours, does not turn: it points along its nose.

## AI pilot (`core/ai_pilot.gd`)

Your crew's pilot (`crew.md`) flies your ship in a fight with it, so that you
can work a cannon. P from the pilot's seat gives them the helm, and again takes
it back; it starts with you. They keep it when you leave the seat. With no pilot
aboard, nobody flies when you leave the seat.

- It flies as the enemy does (`core/pilot.gd`): the ground first, then passes at
  the nearest enemy, breaking away at 200 m and turning back at 600 m.
- Beyond 1 km of the enemy it closes in, nose first, at full throttle. Within it, it turns
  the ship so that a cannon faces the enemy's lead: the one you sit at, or else
  the one that turns least. Turning a cannon to the side or back may take a roll.
  It only thrusts as much as that cannon looks ahead, so with one facing back it
  lets assist hold the ship.
- With no enemy it lets go of the controls, and flight assist holds the ship.
- It needs a pilot aboard and flight assist, and does not fly docked, on the
  ground or in cruise: P says why not, and the pilot hands back the helm if any
  of these comes about.
- Any flying key from the pilot's seat takes the controls back.
- The readouts name the pilot, and say whether they have the helm and what they
  are doing.

Measured in headless duels against one enemy, with gunners at every cannon: it shoots
it down after about 6 s with one cannon facing ahead (hull 38% left), 8 s with
one on each side (78% left).

## Hits and damage

- A cannon shell hits your ship where its path crosses the hull: during each
  step, the path seen from the ship and turned into the ship's axes is tested
  against the hull's boxes (`ShipHull.solid`: cells, legs and feet). Over the
  roof or between the legs, it misses. The ship's turn during one step is left
  aside.
- It hits the enemy, which has no design yet, when it passes within 8 m of its
  centre.
- Damage is the energy of the meeting: half the shell's mass times the square of
  the speed at which shell and ship meet. At 1,000 m/s that is 500 kJ; chasing a
  ship that flees at 500 m/s, a quarter of it.
- Each hull takes 5 MJ, so about ten hits; your own shells coming back count too.
  An enemy is then destroyed, with a one-second flash. There is one flash at a
  time: a second enemy destroyed within the second moves it there.
- Enemy ships are flown by the Raiders. Each one shot down lowers the
  player's standing with them by 2, and so raises it with Hamlet, Lantern,
  Cistern, Firn and Bobbin by 1 (`characters.md`).
- When your ship is destroyed, the screen flashes, the fight is over and your hull
  is whole again, where you are. A smaller flash marks each hit. Nothing on the
  ship breaks yet.
- The shell's momentum goes into the ship, by the ship's mass from its design
  (0.05 m/s for 1 kg into 20 t). Enemies mass as much as the ship.

## Aiming help

Seen from a gunner's seat while there is an enemy; from the pilot's seat only
the box and the arrow, while the map is closed. With several enemies, it is for
the nearest; at a gunner's seat, the nearest whose lead is inside the cannon's
arc, if any is. The readouts list the three nearest and count the rest.

- A red box round the enemy, with its distance and how fast it is closing or
  leaving. When it is out of view, an arrow at the edge of the screen points to it.
- A yellow circle: put the sight on it and shoot, by moving the mouse, by the
  pilot flying, or both (see `weapons.md` for how far the cannon turns). It is where to point the cannon so
  that a shell and the enemy arrive at the same place together, from both
  velocities, the shell's speed, its fall under gravity and the swing of a turning
  nose.
- With a circle shown, the sight marks the cannon's line at that same range.
  Both are drawn from the muzzle of the cannon in use, where the lead is
  measured from.
- No circle if the shell cannot catch it, such as one leaving faster than a
  shell, or if it is nearer than the muzzle.
- It takes the enemy to keep its velocity, and the enemy to be held against
  gravity, as flight assist does. Against a turning ship it is slightly off, more
  so far away: at 700 m the circling enemy is still hit.
- The shell's air drag is left aside. In thick air, far shells arrive late and so
  have also fallen further: on the ground, 0.3 s late and 5 m low at 1.5 km, over
  half a second and 13 m low at 2 km. Aim a little high, and further ahead of a
  moving ship.

Your hull is shown with the cannon's readouts, from either seat.

## In code

- `core/enemy.gd`: the enemy ship, what it flies at and when it shoots, and its
  hull.
  It can also circle or hold its place, for tests.
- `core/gunnery.gd`: places and moves enemies, fires for them, works the auto
  gunners, decides what shells hit, keeps your hull, and works out distance,
  closing speed and lead (`aim_at`).
- `core/auto_gunner.gd`: aims and fires one cannon nobody sits at.
- `core/pilot.gd`: flies a ship by its controls, for the enemy and the AI pilot.
- `core/ai_pilot.gd`: flies your ship in a fight.
- `cannon_view.gd`: draws enemies and shells, theirs in pink.
- `aim_view.gd`: draws the box, the arrow, the circle and the ring
  of the cannon's arc.

## Next

1. Damage to engines, thrusters and cannon.

Later: missiles, enemies that fight as a group, sides, orders. Not planned yet: shields,
ammunition, sound.
