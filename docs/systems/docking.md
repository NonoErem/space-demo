# Docking and dialogue

## Docking

- Allowed within 500 m of a station at 20 m/s or less. F docks and undocks.
- Docking is instant. A docked ship does not move and leaves cruise.
- Stations are fixed points, defined in `godot/data/stations.json`.
- Cruise slows near a station, down to normal top speed, so that it does not
  overshoot. Stations have no collision.

## Dialogue

- One character per station, with a conversation in `godot/data/dialogue/`.
  The format is described at the top of `godot/core/dialogue.gd`.
- A file is refused, with the reason, if a node is missing, has no reply, or
  cannot lead to the end of the conversation.
- Replies are chosen with the mouse or the number keys.

## Opinion

- Each character has an opinion of the player, starting at 0. Above 0 is
  friendly, below 0 hostile, and each mood has its own greeting.
- A reply can raise or lower it. Each reply counts once, so it cannot be farmed.
- Opinion is not saved when the game closes.

## Later

Docking approach and animation, several characters per station, saving, moving
stations, opinion affecting prices or work.
