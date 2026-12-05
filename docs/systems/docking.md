# Docking

- Allowed within 500 m of a station at 20 m/s or less. F docks and undocks.
- Docking is instant. A docked ship stays where it is beside the station and
  leaves cruise. The speed that counts is the speed past the station.
- A station keeps a fixed offset from a body and travels with it (it does not
  orbit it). Stations are defined in `godot/data/stations.json`.
- Cruise slows near a station, down to normal top speed, so that it does not
  overshoot. Stations have no collision.

Each station has one character to talk to while docked: see
[dialogue.md](dialogue.md).

## Later

Docking approach and animation, stations in orbit.
