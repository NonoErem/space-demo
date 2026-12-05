# Space combat

Built one step at a time. Step 1: an enemy ship to shoot down. It does not shoot
back yet.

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

## In code

- `core/enemy.gd`: the ship, its controls and its hull.
- `core/gunnery.gd`: places and moves enemies and decides what shells hit.
- `cannon_view.gd`: draws them.

## Next

1. Aiming help: marker, distance, closing speed, and where to aim.
2. An enemy that fights.
3. Damage to engines, thrusters and cannon.

Later: missiles, several ships, sides, orders. Not planned yet: shields,
ammunition, sound.
