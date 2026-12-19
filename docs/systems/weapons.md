# Weapons

A hand gun and the ship's cannon.

Only the mechanics of a shot: no ammunition, reloading or sound. Damage to enemy
ships is in `combat.md`.

## Hand gun: data

`godot/data/weapons.json`: the mass of the projectile (kg), its muzzle speed
relative to the shooter (m/s), its drag area (m^2) and the time between shots (s).

| Weapon         | Projectile | Speed   | Recoil on 80 kg |
|----------------|------------|---------|-----------------|
| Pistol         | 8 g        | 400 m/s | 0.04 m/s        |
| Heavy launcher | 100 g      | 300 m/s | 0.38 m/s        |

## The path of a shot (`core/projectile.gd`)

A shot is far too fast for Godot's collision bodies: at 400 m/s it covers 6.7 m
between two physics steps. So the core computes its path, in steps of at most
1/240 s, and the scene casts a ray along each stretch to find what it hits.

It starts with the shooter's velocity plus the muzzle speed, in the ship's
frame. What then acts on it:

- outside a landed ship: gravity towards the planet's centre (weaker with
  height), the planet's spin (Coriolis and centrifugal) and air that thins with
  height;
- in the cabin: the same as for any loose object (see `interior.md`), in cabin
  air. With the generator off, shots curve in a turning ship.

Gravity is integrated with velocity Verlet; drag, which slows the shot in
proportion to the square of its speed, is applied after each step.

## Recoil and impact

Momentum is kept: the shooter gains `projectile mass x muzzle speed / own mass`
backwards. Standing, the floor takes it up; floating aboard or in the middle of a
jump, it changes the player's velocity. A shot that hits a loose object stops in
it, and the two then move together with the momentum they had. Anything else
stops it. The ship does not move
when shot from inside.

## In the game

- Q draws or puts away the gun, 1 and 2 choose it, click fires. On foot, aboard
  or outside. Drawing puts down what is held, and is refused if there is no room
  for it. Sitting puts the gun in its holster, and so does E to pick
  something up or use it. E to talk keeps it drawn: people see it
  (`characters.md`, Looks). A gun left aboard, in the wardrobe, cannot be
  drawn.
- Nothing can be fired during time warp.
- The barrel is turned onto whatever is under the crosshair, so a shot misses it
  only by what happens in flight. With nothing within 300 m, it is set to cross
  the line of sight at 100 m.
- Outside, three targets stand 25, 50 and 100 m from a line 10 m behind the
  ship's centre.
- The screen reports the last shot: what it hit, how far, how long it flew, its
  speed there, and how far below and beside the line of aim it arrived.
- A shot above the air, climbing faster than the speed of escape, is reported as
  gone for good (both guns can on Thimble).
- Time warp removes the shots in flight; take-off removes everything shot
  outside.

## Ship's cannon

`godot/data/ship_weapons.json`: 1 kg shells at 1,000 m/s ahead, 5 a
second. The ship masses what its design's cells do (`ShipDesign.mass()`; the
starter about 29 t), so each shot changes its speed backwards by 1 kg x 1,000
m/s over its mass: 0.034 m/s for the 29 t starter, 0.05 m/s for a 20 t ship. Enemies are built like the ship, so
they mass as much.

### Rules (`core/gunnery.gd`, `core/shell.gd`)

- Each cannon is a turret (`core/turret.gd`). It faces the way its cell faces,
  any of the four ways on the deck. Its barrel turns towards the way its gunner
  asks, at up to 60 degrees a second, and no further than 45 degrees from the way
  it faces. Asked to point beyond that, it stops at the edge of its arc; asked
  to point dead behind, it faces its own way.
- A shell leaves from the middle of the face of the cannon cell the cannon faces,
  the way the barrel points at that moment. Each cannon fires on its own, with
  its own wait between shots. A design with no cannon cannot fire, and shows no
  sight. The enemy's leave 10 m ahead of its centre, along its nose.
- The cannons are listed in a fixed order (`ShipDesign.cannons()`): those
  facing forwards first, then the farthest front, nearest the middle, on the
  left, on the lowest deck.
- A shell keeps the ship's velocity, plus the swing of the muzzle if the ship is
  turning, plus the muzzle speed.
- It coasts in the world, not in the ship's frame, under the same gravity as the
  ship (all bodies, carried along with the one whose influence it is in) and
  under air as dense as it meets. It can go into orbit.
- The recoil is applied to the ship at its next step. Assisted engines cancel it
  at once; with assist off it adds up. Landed, the gear takes it. With the
  gravity generator off, loose things aboard feel the push.
- The target is a 100 kg ball of 10 m radius, put 500 m ahead moving as the ship
  does. Nothing holds it up afterwards: it falls, and is gone if it reaches a
  surface.
- A shell stops in the target or the ship (from 1 s after leaving) and shares its
  momentum. Passing within reach is checked along the whole step, in time warp
  too.
- Shells are forgotten on reaching a surface (a mountainside, with heights
  on), after 2 hours, or 2,000 km away. They are checked where each step ends:
  a fast shell may pass through a ridge thinner than one step (17 m at 1 km/s).
  At most 100 (20 s of fire), about 3 ms per physics step; only 10 are kept in
  faster time, which many would make stutter.
- No firing docked, in cruise or in time warp. Shells in flight keep going
  through time warp, unlike the hand gun's.

### In the game

- Each cannon is worked from its gunner's seat, in its cell: R within 1.5 m of
  it sits there, and R stands up again. The pilot's seat does not fire. A
  cannon with a crew gunner at it fires on its own at enemies (`combat.md`, Auto
  gunners).
- At a cannon the view is the gunner's, from just outside the cannon's face,
  with the ship's outside around it. The mouse turns the view (captured; Escape
  frees it, a click takes it back without firing), no further than the cannon's arc, and the
  cannon is asked to point the way one looks. Hold the left mouse button to fire;
  B puts out a new target and K a fight with an enemy ship. The right button
  zooms, and the mouse turns as much slower.
- The barrel turns after the view at its own rate: shells leave the way it points
  now, not yet where one looks.
- Sitting down starts the view along the barrel. Left alone, a cannon turns back
  to the way it faces.
- Meanwhile no one is at the controls: the ship keeps its throttle, and with
  assist on its heading, as when the pilot stands up (`interior.md`).
- The recoil is along the shot.
- The open `( )` mark in the middle shows where the cannon is asked to point, a
  `+` where its barrel points now, and a faint ring how far it can turn.
- The screen shows the recoil so far, the target, the last shell and its path:
  the orbit with its lowest and highest points, or when it will come down. The
  path is worked out without air, and around one body only.

## Not done

- Only the planet one stands on pulls a shot outside: not its moon, its parent
  or the sun.
- A hand gun's shot coming back round does not hit the shooter.
- Shells pass through stations, and through the player outside.
- A shell does not turn or push the ship off its centre.
- The air's drag does not depend on the wind or on how the shot is turned.
