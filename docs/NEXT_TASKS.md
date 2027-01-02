## Done in v0.19.0 (driving performance pass)
- Found the real cost while driving (headless CPU timings on a desktop VM): every 55 m the street-detail rebuild took 180 ms; every 140 m the building rebuild took 130-200 ms; every 105 m scenery took 36 ms; each new map tile built in one frame took 9-15 s (bridge profiles, road mesh, road index, traffic index). Tree and lamp colliders were created one by one (up to 70 and 48 physics shapes).
- Fixes: street detail, buildings and scenery now build in 5-6 ms slices over several frames and keep the old set visible until the new one is ready. Street detail only scans major roads near the player and uses one concave shape for all lamp poles; scenery uses one body and one shape for all tree trunks. A new tile is built by TileBuilder.Job: bridge profiles and ground corridors run on a worker thread, the feature loop and mesh/collider steps run in 6 ms slices, and road index and traffic index add features in slices too. A rebuilt tile no longer blocks the frame.
- Road lookups: RoadIndex.info_at now caches results on a 0.5 m grid (cleared when tiles change) and the tile's bridge profiles are computed once and passed to the tile mesh, RoadIndex and traffic. TileManager only processes while a network retry is pending.
- Debug overlay: the existing Settings > Performance Overlay option (off by default) now shows FPS, frame time, drawn objects, active nodes and memory, and prints a BD_PERF line every 2 s. `--perf` turns it on for one session without saving. Normal play is unchanged.
- Graphics Quality (Low / Medium / High / Ultra) already sets draw distance, shadows, detail, trees and building LOD live and saved. Medium stays the default (60 fps cap, no MSAA, 65% render scale).
- Driving test on a headless VM (600 frames): average frame 16.7 ms, p99 26 ms, max 34 ms (before: average 28.6 ms, p99 44.5 ms, max 4593 ms). Active node count 617 (before 661), memory 874 MB (before 1009 MB). Draw calls and real on-phone frame rate could not be measured here; check on the Redmi K90 Pro Max.
- Checks 13-20 pass. Version 0.19.0, versionCode 142. OSM map data source, driving feel, bridges, ramps, liveries and sound are not changed.

## Done in v0.18.0 (engine, gearbox, air brake, horn and music sound)
- Engine sound follows the real gearbox rpm: idle rumble at low rpm, pitch and volume rise with rpm, each gear has its own pitch range through the gearbox, a low load throb sounds when the bus pulls from a stop or uphill, and both fall when the pedal lifts.
- Short gearshift clunk on every upshift and downshift (different pitch), soft air-brake hiss on the foot brake and on handbrake set/release, and the two-tone horn from the existing HORN button.
- Calm original background music (16 s seamless loop, synthesised in code at 8 kHz mono, about 256 KB in memory, no audio files in the repo). Music fades in while driving and fades out when paused or when a menu or summary is open. Engine and Music volume sliders in Settings apply live and are saved.
- All audio is guarded: when there is no audio driver (headless, Dummy) the sound code builds and plays nothing and never fails. Headless checks 13-20 pass. Version 0.18.0, versionCode 141.

## Done in v0.17.0 (driving feel: pedal, brake, 6-speed gearbox)
- Six forward gears plus reverse with a real gearbox feel: each gear pulls through a clear power band, shifts are short and blended, and the auto-clutch slips at low speed so the bus never stalls. Reverse has its own realistic 22 km/h cap.
- Pedal has a soft, heavy launch then a strong pull. Brake pedal is soft at first and strong at the end. Handbrake holds the bus on a slope. Lifting off the throttle gives engine braking. The touch and keyboard controls are unchanged in layout.
- All 16 buses now reach their configured top speeds in simulation: AC coaches 224-240 km/h, company buses 192-196 km/h, local/city buses 146-154 km/h. 0-60 km/h: AC about 6.6-7.0 s, company about 7.5 s, local/city about 8.8-9.1 s.
- Surface grip, rolling resistance, road ride, ramps, bridges, pillars and foot overbridges are not changed. The OSM map data source is not changed.
- Headless checks 13-20 pass locally (check20 with the bundled offline map data present; CI downloads that data before its run). Version 0.17.0, versionCode 140.

## Done in v0.16.9 (real-photo operator liveries)
- Rebuilt the operator liveries from real photos on 2027-01-02 (Wikimedia Commons and operator sites). Each bus keeps its own `buses/<id>/design.gd` and `paint.tres`: Hanif = dark olive-black body, gold/cream wave, green roof, white HANIF; Ena = copper brown body, navy skirt/wave, cream stripe, white Ena; Green Line = white body/roof, green stripe and lettering with red accent, silver bumper; Desh Travels = bright yellow body/roof, black band, red accent, dark lettering; Shah Fateh Ali = silver-white body, black wave, dark lettering; BRTC = red body, green double bands, cream roof, white BRTC. Shyamoli got a red pinstripe on its green/yellow livery.
- Photo sources: Wikimedia Commons (Hanif Enterprise Volvo B9R 29859035391; Ena Hyundai Universe 33350000834 and 32083087766; Green Line Scania Irizar 33349996984 and MAN double-decker; Desh Travels Hyundai Universe 30799405886 and 24477522281; BRTC double-decker Brtc_bus_dhaka; Shah Fote Ali Hino AK1J 30214528655 and SKS Hino P11C 26005200386). Shyamoli from the operator gallery and the 2023-06-23 Kompas livery report. Akota, Alhamra, Bikash, Eagle, Hea, Sakura, Shohag, Soudia and SR kept their palettes with notes; no clear bus photo was found for them.
- Saintmartin, TR Travels and ETC are not buses in the game (16 buses total), so no new bus folders were added.
- Version 0.16.9, versionCode 139. Glass stays transparent, side mirrors and interior/driver unchanged.

# BD BUS — next tasks

## Done in v0.16.8
- Bridges: deck top heights raised to match real Dhaka flyovers (layer 1 = 7.0 m, layer 2 = 7.5 m, layer 3 = 8.5 m, default 6.5 m) and the box-girder depth is 1.05 m, so the underside stays clear for buses and ground roads.
- Ramp slope is capped at a drivable grade (about 8% at most on the Airport Road, Kuril, Mirpur-Banani, Mohakhali and Dhaka Elevated Expressway ramps). The old 10 m near-vertical walls are gone. Ramps no longer get shortened by a ground road that only runs beside them; only a real road crossing under the deck counts.
- Pillars now avoid the driving lane of the ground road below: a centre column is used when clear, otherwise a portal frame at the deck edges, otherwise the column moves sideways, otherwise that pillar station is skipped.
- Foot overbridges are raised to bridge height with side rails, and their columns stand beside the carriageway.
- Check18 clearance now tests roads whose centre line passes under the deck footprint and skips the ramp approach zone, so a ramp can descend to grade without a false underpass failure. All checks 13-20 pass.
- Still open: on-phone test of driving up and down the airport and Kuril ramps.


## Done in v0.16.7
- Bridge decks are concrete box girders with lower heights and a 6 m minimum deck width.
- Parapet collision sits 1.85 m above the deck.
- Ramps reach full deck height before they cross a ground road.
- All headless checks 13-20 pass.
- Still open: on-phone test of driving up the airport ramps.

## v0.16.3 performance pass
- Mirror SubViewport is disabled in all chase/top views and updates only every third frame when the active camera is in Driver view and at least one mirror glass is inside the camera frustum.
- Main NPC steering and road-query simulation runs at 30 Hz, with accumulated frame delta; road surface lookup is cached for 0.5 s per NPC. NPC path samples reuse per-vehicle dictionaries, and despawning iterates backwards instead of allocating a duplicate vehicle array every update.
- Scenery, street detail, building queue/rebuild checks and sun-flare positioning run at 10 Hz; minimap invalidation checks also run at 10 Hz and use squared movement distance; the image is still redrawn only when its center, heading, zoom or map-data version changes.
- Added optional FPS / frame-time HUD readout (off by default) under Settings. Boot prints report environment, world build, first tile and first rendered frame timings.
- Android Low/Medium use a low-cost ground-shader branch and a lightweight sky-gradient shader. Default Medium is 65% render scale, no MSAA and a 1024 shadow atlas; traffic budget scales with quality. High and Ultra retain higher visual budgets; Ultra is intended for stronger devices.
- Static tile roads are already grouped into tile-level mesh surfaces and world scenery uses MultiMesh batching; this pass preserves those existing batching paths.
- tests/check20.gd also guards the FPS default, Android render defaults, mirror gating, 30 Hz traffic, minimap throttling, shader paths and boot timing. Checks 13–20 remain in the Android CI loop; 16 KB alignment remains enforced at export.
- Android export filters explicitly include the generated offline_map manifest and all gzip tiles so the bundled files are actually present in the APK. Project/export metadata is already version 0.16.3. GitHub currently has v0.16.2 as its latest published release; v0.16.3 is pending a successful Android workflow.

## Done in v0.16.3 (offline map bundle)
- Offline-map downloads now run in the standalone `.github/workflows/prepare-offline-map.yml` workflow (manual dispatch plus automatic main-branch changes to the downloader/workflow). It has a 350-minute job timeout and saves `data/offline_map/` with `actions/cache@v4`; the Android workflow restores that same branch-scoped cache before SDK/Godot setup and skips downloading on a hit. A successful prepare run triggers the Android build through `workflow_run`; downloader-only commits do not start a competing APK build.
- The shared cache key is derived from the published remote manifest as `offline-map-v1-<tileCount>-<buildingPartFileCount>-<mapDataSizeBytes>`, identically in both workflows. Any change to those manifest counts/size naturally creates a new cache entry. Cache validation checks the complete gzip file count against the manifest.
- Downloader uses 24 worker threads with one persistent `requests.Session`/keep-alive pool per worker, bounded retries/backoff (including Retry-After for 429), and progress output every 500 candidate URLs. Missing candidate URLs (HTTP 404) are skipped without error; manifest-declared files must still all be present before the cache can be saved.
- Android CI downloads the complete real OSM map-data set before Godot import/export: all road tiles, every multipart building file, landcover tiles, POI tiles and the manifest. Downloads are parallel and category counts are checked against the manifest; incomplete data fails the build. The generated `data/offline_map/` directory is ignored by git.
- Road, scenery and route POI loaders use existing `user://map_cache` first, then bundled `res://data/offline_map/` gzip files, and only request the existing online URL when neither local copy exists. The manifest loads from cache, then the bundled manifest, then online.
- Added `tests/check20.gd` for a real bundled Dhaka road tile and offline manifest. CI runs checks 13–20 and retains the existing 16 KB Android page-alignment checks and export settings.
- Project and Android export versions are 0.16.3 (version-code floor 134). Push builds publish signed debug and release APKs under `v0.16.3`; CI reports APK sizes and rejects any APK at or above 2 GiB.


Notes for ChatGPT: state after v0.16.2 (bus models, interior, driver view, arcade speed tuning). Each item needs a phone check.

## Done in v0.16.2
- Bridge landing ramps: bridge-chain terminals sharing a ground-road endpoint, or within 1.5 m of one, are treated as at-grade landings. The joining ground-road ways are excluded from the local underpass/clearance test so the landing can descend, while unrelated ground roads passing under the bridge still retain at least 5.5 m clearance.
- Neighbour-aware bridge profiles: each loaded tile calculates bridge chains from its own OSM features plus features from loaded tiles in the surrounding 3x3 neighbourhood. Tile meshes, RoadIndex and NPC traffic use the same profile calculation; loaded tiles are rebuilt when a neighbour arrives so border deck heights converge.
- City starts: roundabout-tagged roads, mini-roundabouts and names containing “roundabout” are skipped. Start placement prefers a straight geometry segment at least 60 m long and at least 30 m from road endpoints/junction nodes, with a fallback to the best remaining eligible road.
- Regression coverage: check17 includes a ground-road landing case; check18 checks real Dhaka bridge terminals and clearance; check19 checks the real border pairs 475_1807/475_1808 and 446_1836/447_1836 plus roundabout-safe start selection.
- Android project and export preset version are 0.16.2; export preset versionCode is 133 (the CI run number is used when higher).

## Done in v0.16.1
- Arcade speed classes for all 16 buses: AC premium coaches have distinct caps of 220+ km/h; quality non-AC company buses have distinct caps of 180+ km/h; local/city buses have distinct caps of 140+ km/h.
- Higher torque/stronger acceleration tuning for AC and premium buses, with per-bus torque and top-speed values retained in each `buses/<id>/spec.cfg`.
- Added a hard forward-speed limiter in the physics integration step so downhill gravity cannot exceed each bus configured cap.
- Extended `tests/check16.gd` to verify all 16 speed caps are unique, class minimums and acceleration torque thresholds are met, and the physics limiter exists. CI runs check13–check16 before APK export.

## Done in v0.16.0
- Bus bodies, all 16 buses: shaped coach shell (`scripts/bus_shell.gd`): lower body with wheel arch cut-outs (extruded side profile), side skirts, dark chassis gap under the floor, tumblehome side glass, curved roof, raked windscreen with A-pillars and corner cheeks, curved front/rear roof faces, rear wall with rear glass, front/rear cap stripes and 5 livery stripe patterns (band, double, wave, arrow, twin).
- Exterior details (`scripts/bus_details.gd`): front/rear bumpers in the operator bumper colour, grille per front style, 2 headlights per side (round, quad, stack, swept), 2 tail lamps per side, fog lamps, blinkers, wipers, destination board, front logo panel, door seams and handles + entry steps, second middle door for city buses, 3 luggage bay panels per side with handles and seams, fuel cap, side marker lamps, roof AC unit / sleeper pod / flat unit, roof rack, roof marker lamps, exhaust, mirrors on two arms (city, coach with spot mirror, standard).
- Glass: real alpha-blended material (`glass`, alpha 0.20, cull disabled) plus dark sun-film strips. Seats and passengers show from outside.
- Per-bus folders: `buses/<id>/look.gd` (model script) and `buses/<id>/design.gd` (design file: livery colours, stripe, lettering, logo, bumper colour, body style) plus `paint.tres` and `spec.cfg`. Livery colours are the v0.15.1 palettes; source notes are in each design.gd. An online photo check was not possible on 2026-12-29 (web search was down).
- Interior (`scripts/bus_interior.gd`): floor and aisle, rear wheel humps, engine cover, 11 rows x 4 seats with headrests and aisle armrests, driver seat, steering wheel (ring, 3 spokes, column), dashboard with instrument binnacle, speed gauge and tacho with needles and ticks, switches, ticket box, hand rails (2 door poles + overhead rail), ceiling with 2 light strips and 12 AC vents, inside windshield frame, door steps, 20 seated passengers (4 cloth colours).
- Driver view: camera eye (0.62, 2.55, -3.86) matches `Interior.EYE`; horizontal FOV 102, pitch -0.12 rad; dashboard, gauges, steering wheel rim and both mirror glasses are inside the frame on 16:9 and 20:9 (checked by `tests/check16.gd`).
- LOD / cost: each part is one ArrayMesh with a few surfaces (`scripts/bus_mesh.gd`); Body ~530 tris, Details ~1.8k, Interior ~4.2k, Passengers 960, total 7.4-7.7k tris per bus. Details hidden after 90 m, full interior after 68 m (dark block from 72 m), passengers after 88 m, interior/passengers cast no shadow, mirror SubViewport 128x72 updates every 3rd frame.
- Speed feel: HUD km/h already equals real road speed (on-road test in check16: measured/ HUD ratio ~1.00). Cause of the fast feel was the camera FOV: vertical 68 is ~101-112 degrees horizontal on phones. Views now use horizontal FOV (`KEEP_WIDTH`): chase 68, far chase 58, top 55, driver 102. Bus gear table now uses `VehiclePhysics.gear_ratios()` and `KMH_PER_MS`/`WHEEL_RADIUS` constants.
- Tests: new `tests/check16.gd` (28 checks: models, glass, interior, driver view, LOD, wheel radius, gear table, on-road speed).

- Release metadata: Android export preset and project version are `0.16.1`; version code floor is 132. Push builds publish both signed debug and release APKs under the `v0.16.1` GitHub release tag.
- Bridge elevation: `RoadShape.bridge_profiles()` groups bridge ways sharing endpoints within a tile and computes one continuous profile per connected chain; only free chain ends ramp, while ends over ground roads stay elevated.
- Clearance and short spans: profiles detect ground roads below bridges, target at least 5.5 m deck clearance, use a roughly 5.5% approach grade, and keep very short culverts near ground without a visible ramp.
- Bridge classification is restricted to `bridge=yes` and `bridge=viaduct`; `covered` and `low_water_crossing` remain ground roads.
- Tile mesh, road index, NPC traffic and bus surface selection now use the shared deck heights. Added synthetic `tests/check17.gd` and two-real-Dhaka-tile `tests/check18.gd`; Android CI runs checks 13–18.

## Still open
- Livery colours need a photo check on a phone (web search was down on 2026-12-29). Some operators may need different shades, stripe layout or logo text.
- Phone check of the new bus bodies: wheel arch fit, glass transparency, mirror view and driver view framing, frame rate with 25 NPCs (Snapdragon 6 Gen 3).
- Top speeds in `buses/<id>/spec.cfg` are still high (140-227 km/h). Not changed in v0.16.0; consider realistic caps (city 70-80, coach 110-120) in a later pass.
- 8b (v0.15.1): drawn lane still smooths bends (Chaikin), so it can differ slightly from the exact OSM line.
- NPC cars can still tumble on very steep road mesh and get reset to their lane.
- NPC-vs-NPC and NPC-vs-bus jams in heavy traffic (NPC MAX 25).
- Building rows/trees may be sparse in places after the road clearance checks.

## Game flow and UI (from Supan's list)
- Place names (road, area, city) on the minimap and on the big map.
- Home screen with separate GARAGE and BUS tabs; all buses free; no bus change while driving.
- Flow: home -> garage -> bus -> destination -> drive.
- GARAGE and SET screens: scroll and a back button.
- Tap the minimap to open the big map; close it with X; no MAP button.
- Whole feel like Bus Simulator Indonesia with TOE3-style pedals, brake and gear.
