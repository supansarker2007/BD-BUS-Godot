# BD BUS — next tasks

Notes for ChatGPT: state after v0.15.1 (Part B of Supan's phone bug list). Each item needs a phone check.

## Fixed in v0.15.1 (Part B)
1. Bridge height and connectors: ramps stay inside the OSM bridge way (no extension past the abutment), ramp feet use the same ground_y as the approach road, deck height still comes from the OSM layer tag (max 5.5 % ramp slope, ramps <= 45 % of the way at each end). Surface bumps are not added at the ramp feet.
2. Buildings: every footprint is tested against the RoadIndex (9 points of the oriented box) and rejected if it overlaps a carriageway, a bridge or the under-deck space; 0.6 m shoulder gap kept. `road_index.road_clearance()` / `clear_of_roads()`.
3. Trees and road furniture: cleared from bridges and under-deck space via the same clearance test (trees in Scenery, road trees/lamps/signs in StreetDetail; bridge segments get no lamps/signs/trees).
4. Colliders: bridge pillars, truss posts and side barriers are one static concave collider per tile (`BridgeCollider` in TileBuilder). Lamp posts have cylinder colliders (`LampColliders` in StreetDetail).
5. Bus push: `Traffic._start_wreck` adds a push vector to `traffic.bus_push`; `main` applies it with `bus.apply_push()`.
6. Cars stay: wrecks resume driving after WRECK_TIME with a 2.5 s cooldown (no removal); dead ends U-turn instead of despawning; culling only beyond 300 m AND outside the camera frustum.
7. Lane discipline: two-way lane centre = half * 0.5 (left lane), positive lateral offset is the LEFT of travel for both directions (Bangladesh left-hand traffic). NPC surface now uses the way surface unless RoadIndex says the car is on a road (`info_at()["on"]`), so no false "dirt" grip.
8. NPC physics: `NpcVehicle.place_body` drops the body in from +0.35 m. A lower start put the wheel ray origin inside the road trimesh and Jolt produced NaN normals (the endless "Vector3 cannot be normalized" warnings). Also zero-area triangles are dropped from the road collider; non-finite body state is reset; forward_2d guards a zero vector; cars creep and steer around a stopped bus (overtake uses the full road room).

## Still open
- 8b. Exact OSM road lines: the tile builder still smooths bends (Chaikin) and simplifies straight stretches, so the drawn road centre can differ from the OSM line by a small amount. Make the drawn lane follow the exact OSM geometry.
- NPC cars can still tumble on very steep road mesh and get reset to their lane; test on the phone.
- NPC-vs-NPC and NPC-vs-bus physical collisions still use solid bodies; watch for jams in heavy traffic (NPC MAX 25).
- Building rows/trees may be sparse in places now that clearance rejects near misses; check screenshots from the phone.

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
