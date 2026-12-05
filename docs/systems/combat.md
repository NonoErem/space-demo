# Space combat

Built one step at a time. So far: an enemy ship to shoot down, and help to aim at
it. It does not shoot back yet.

## The enemy

- From the seat, K puts one 600 m ahead, moving and headed as your ship is. A new
  one replaces it. Not when docked or cruising, nor within 50 m of a surface.
- It is a ship like yours, with the same limits, flown by the same rules with
  flight assist on. It circles at half speed (50 m/s, about 420 m radius), and
  thrusts upwards when within 30 m of a surface.
- Flight assist keeps it moving relative to the nearby planet or moon. If you are
  in orbit, it brakes to that and is soon left far behind.
- Beyond 50 km it is forgotten. It also stays behind when you go through a
  portal.
- There is no faster time while one is around.
- Ships do not collide.

## Hits and damage

- A cannon shell hits when it passes within 8 m of the ship's centre.
- Damage is the energy of the meeting: half the shell's mass times the square of
  the speed at which shell and ship meet. At 1,000 m/s that is 500 kJ; chasing a
  ship that flees at 500 m/s, a quarter of it.
- The hull takes 5 MJ, so about ten hits. Then the ship is destroyed, with a
  one-second flash.
- The shell's momentum goes into the ship (0.05 m/s for 1 kg into 20 t).

## Aiming help

Seen from the seat, while there is an enemy and the map is closed.

- A red box round the enemy, with its distance and how fast it is closing or
  leaving. When it is out of view, an arrow at the edge of the screen points to it.
- A yellow circle: put the sight on it and shoot. It is where to point the nose so
  that a shell and the enemy arrive at the same place together, from both
  velocities, the shell's speed, its fall under gravity and the swing of a turning
  nose.
- With a circle shown, the sight marks the nose at that same range, so the two
  also match in the outside view.
- No circle if the shell cannot catch it, such as one leaving faster than a
  shell, or if it is within 10 m, nearer than the muzzle.
- It takes the enemy to keep its velocity, and the enemy to be held against
  gravity, as flight assist does. Against a turning ship it is slightly off, more
  so far away: at 700 m the circling enemy is still hit.
- The shell's air drag is left aside. In thick air, far shells arrive late and so
  have also fallen further: on the ground, 0.3 s late and 5 m low at 1.5 km, over
  half a second and 13 m low at 2 km. Aim a little high, and further ahead of a
  moving ship.

## In code

- `core/enemy.gd`: the ship, its controls and its hull.
- `core/gunnery.gd`: places and moves enemies, decides what shells hit, and
  works out distance, closing speed and lead (`aim_at`).
- `cannon_view.gd`: draws them.
- `aim_view.gd`: draws the box, the arrow and the circle.

## Next

1. An enemy that fights.
2. Damage to engines, thrusters and cannon.

Later: missiles, several ships, sides, orders. Not planned yet: shields,
ammunition, sound.
