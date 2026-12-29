# BD BUS — next tasks

Remaining work after v0.15.0 / v0.15.1. Each item needs a phone check.

## Graphics and content
- Real bus models: livery, glass, lights, bumper, mirror (16 buses).
- Bus interiors: dashboard, steering wheel, driver, seats, passengers.
- Place names (road, area, city) on the minimap and on the big map.
- Full offline map bundled in the APK (2–4 GB is OK).

## Game flow and UI
- Home screen with separate GARAGE and BUS tabs; all buses free; no bus change while driving.
- Flow: home -> garage -> bus -> destination -> drive.
- GARAGE and SET screens: scroll and a back button.
- Tap the minimap to open the big map; close it with X; no MAP button.
- Whole feel like Bus Simulator Indonesia with TOE3-style pedals, brake and gear.
- 2.4x faster speed.

## Driving and world (Supan's bug list, Part B of v0.15.1)
1. Bridge height and connectors: bridge ramps must line up with the road on and off the bridge.
2. Buildings must stay off the carriageway (road).
3. Trees and buildings must be cleared from bridge space (inside and under the deck).
4. Bridge pillars and lamp posts need colliders so the bus hits them.
5. NPC collisions must push the player bus forward or back like a real hit.
6. NPC cars must not vanish after a hit or on their own; they must stay.
7. Two-lane roads: each direction in its own lane, left-hand traffic (Bangladesh); cars follow the real OSM lines in the right direction, not back and forth on one line.
8. Follow the exact OSM road lines where they exist.

## Physics follow-up (v0.15.0 known issue)
- NPC VehicleBody3D cars still tumble or fall on steep road mesh and some sit
  stalled (see tests/bench15.gd: only a few NPCs move, a few read "dirt"
  under them). Needs a stable suspension / reset / spawn check on real roads
  and a re-run of the bench cost with 10 and 25 moving NPCs.
- Remove the "Vector3 cannot be normalized" warnings raised while NPC
  physics bodies collide (engine internal warning, not a script error).
