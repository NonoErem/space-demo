# Time warp

Time can run at 1, 10, 100 or 1000 times normal speed. The keys at the QWERTY
comma and period positions make it slower and faster (`;` and `:` on AZERTY),
from anywhere in the ship. Walking inside stays at normal speed.

## When it may run fast

| The ship is | Needs |
|---|---|
| Anywhere | The player aboard (`surface.md`) |
| Landed or docked | No steering, vertical thrust or stop key held (docked, the keys are not read) |
| Flying | The same, plus: assist off, throttle 0, cruise over, not turning, well clear |

"Well clear" is at least 5 km above every surface, or above its air. Closing on
one, there must also be 10 s at the present speed plus the engines' stopping
distance before getting that low, so that switching assist on stops the ship.
Where a body pulls harder than the engines (near the sun) is never clear.

Stations are not checked: coasting past one, warp carries the ship out of
docking range at once.

When a condition stops holding, time returns to normal at once and the screen
says why. Docking and undocking also return it to normal. Asking for more speed
when it is not allowed says what is in the way.

## How it works

Instead of one long step, the game runs many short ones each frame, none longer
than 0.5 s, and checks the conditions after each. Orbits therefore stay steady,
and nothing is skipped over: after 50 minutes of low orbit, x1000 ended within
10 m of normal speed. At x1000 this costs about 2.5 ms per physics step on the
developer's PC.

## In code

`godot/core/time_warp.gd` holds the rules and steps the ship and planets.

## Later

Faster speeds in open space (needing longer steps), and "warp to" a point on the
map.
