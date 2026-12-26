# BD BUS (Godot 4 · Android)

Native Android version of the BD BUS game, made with Godot 4.3, GDScript and the
GL Compatibility renderer (for phones). This repository shows the real
OpenStreetMap road map of Bangladesh in 3D and lets you drive a bus on it.

## New in 0.7.0 (route and passengers)

- **Bus stops**: real bus stops from the OSM POI data (`amenity=bus_station` /
  bus stop tags, cached on the device like the other map data) are shown as a
  pole, a green sign board and a name label near the bus. Where the road has no
  real stop, the route gets a stop point on a sensible stretch of road. Each
  route stop has a pole and sign; the next stop has an amber sign, a tall
  glowing beacon pillar and a floating "NEXT STOP" name label.
- **Route**: a chain of 6 stops built from the real road network in the start
  area along Airport Road, 150 m apart, served in order. A stop near a real OSM
  bus stop snaps to it and uses its real name (for example
  "Kuril Bishwa Road Bus Stop"); the other stops get clear road names
  ("Airport Road Stop 1", ...). The bus starts facing the first stop.
- **On-screen guide**: a yellow arrow at the top turns toward the next stop,
  next to the stop name, stop number and distance in metres.
- **DOOR button** next to the handbrake (key `B`): opens or closes the door.
  It glows green while the door is open and a two-note chime sounds.
- **Passengers and fare**: stop inside the stop circle (16 m) at low speed
  (4 km/h or less) with the door open: the stop is served, the fare is taken
  for the passengers on board (**Tk 12 per passenger**), then 3 to 9 new
  passengers board one by one (a small tick per passenger, count up, money up).
  Capacity is 36. The HUD shows `PASSENGERS n - MONEY Tk n` and a short line
  with the stop name and the last event ("Served ... +Tk ...", "n boarded",
  "Skipped ... -Tk 20").
- **SKIP button** (key `K`): skip the next stop for a small penalty
  (Tk 20, never below zero) so the player is never stuck. After the last stop
  the route starts again (route loops).
- **HUD top line**: next stop name, stop number, distance, passengers, money.

## New in 0.6.0 (look)

- **Sky, light and time of day**: gradient sky with a sun disc and horizon haze,
  plus three presets the player can switch with the **TIME** button (or key
  `T`): warm afternoon, golden evening and night. At night the bus headlights
  light the road ahead (one cheap spot light, no shadows), street lamps along
  the main roads glow and throw warm light pools on the road, building windows
  glow warm, shop signs light up, and NPC tail lights are clearly brighter.
  Shadows stay cheap (sun shadow only in the two day presets).
- **Generated road surfaces (no image files)**: small 64x64 generated grain and
  patch textures per surface (asphalt, concrete, brick, broken, gravel, dirt,
  mud, construction), so each surface looks different. Kerb stones along paved
  roads, footpaths where OSM has `sidewalk` or separate footway / path lines,
  and dark glossy wet-look patches on asphalt and concrete.
- **Building glass**: a small generated 32x32 pane texture with pane brightness
  changes, a mullion cross and a reflection streak; cool glass colour variation
  from window to window; warm lit windows that glow brighter after dark.
- **Scenery**: nine landcover colour types (water, forest, park, grass,
  farmland, orchard, wetland, sand, built) with a small variation per polygon,
  eight tree green variants with per-tree size changes, and small roadside
  shops (walls, tin roof, awning, dark doorway, glowing signboard) at shop-like
  OSM POIs near the bus. Roadside street lamps and signboards stand only along
  main roads near the bus and are rebuilt / removed as the bus moves away.
- Scripts are split into base + builder files to keep each file small:
  `tile_builder_base.gd`, `scenery_base.gd`, `world_detail_base.gd`.

## New in 0.5.0 (sound and drive feel)

- **Sound** made in code (no audio files): engine hum that follows speed and
  gear, tyre roll noise that follows speed and surface, air brake release,
  gear clunk, impact sound on crash, and a soft city background bed.
- **Drive feel**: softer speed-sensitive steering, body roll when turning and
  nose dive under braking from the suspension, weight transfer, and a
  dashboard panel in the HUD (speed in km/h, gear letter, blinking turn arrows,
  road surface name and surface grip).

## Earlier features (0.4.0)

- **Solid world: the bus collides with NPC vehicles.** Every NPC vehicle has a
  box collider. The bus hits it with its normal `VehicleBody3D` physics and
  stops or slows down on impact (it cannot pass through). On impact the NPC
  enters a short wreck / pull-over state: it stops, is pushed away from the
  bus, and is removed after about 2.6 seconds. NPC traffic keeps its normal
  behaviour otherwise (left side, one-way roads, stopping distance, simple
  avoidance, spawn / despawn radius).
- **Solid world: the bus collides with buildings.** Every building near the
  bus (within 170 m) gets one coarse static box shape around its real
  footprint (smallest enclosing rectangle, real height). The bus cannot drive
  through a house and feels the wall through its physics. Shapes are cheap
  boxes in one static body and are skipped for far buildings. Trees near the
  bus have a thin trunk collider. Water and landcover have no collider, so the
  bus can still drive into water as water, not into a wall.
- **NPC traffic on the real OSM roads**: cars, buses, rickshaws, CNG
  auto-rickshaws and motorcycles drive on the real road geometry of the
  loaded tiles, near the player only (spawn inside a radius, despawn when far).
  They keep to the left side of the road as in Bangladesh, respect one-way
  roads, keep a stopping distance from the player bus and from each other,
  slow for sharp turns and for low-grip road surfaces (same OSM surface tags
  as the bus), stop behind an obstacle and creep past it with a small sideways
  move when there is room. They never leave the road.
- **Buildings from real OSM footprints**: extruded walls with real height
  (`height`, `building:levels` or building type), full-colour facades and
  roofs (colour tags or realistic palettes, no flat grey blocks), and doors and
  windows on the walls of buildings near the player (frames, glass, some lit
  windows, floor by floor). Only the tile the bus is in is loaded, filtered to
  a radius around the bus, and cached on the device.
- **Scenery**: landcover polygons (water, parks, fields, bare ground), trees
  and tree rows (low-poly trees) and POI name boards from the real OSM
  landcover and POI files of the loaded tiles.

- **Real bus model** built in code: a BRTC-style Bangladeshi green coach with
  body, dark windows and pillars, yellow/red stripes, cream roof, roof AC unit,
  headlights, tail lights, amber indicators, mirrors, destination board
  ("BD BUS"), bumpers, number plates, wheels with hubs, and an interior with
  floor, dashboard, steering wheel (right-hand drive), pedals, driver seat and
  44 passenger seats.
- **Bus physics** with Godot's raycast vehicle (`VehicleBody3D` +
  4 x `VehicleWheel3D`): 10.5 tonne mass, spring/damper suspension on each
  wheel, low centre of mass, speed-sensitive steering, service brake,
  handbrake, D/N/R gear, body roll and pitch from the suspension.
- **Tyres follow the real road surface** from the OSM tile tags: asphalt,
  concrete, brick, broken, gravel, dirt, mud and construction each have their
  own grip and rolling resistance. Off-road is treated as dirt.
- **Touch controls like Bus Simulator Indonesia**: steer left/right, accelerate
  and brake pedals, **HB** handbrake, **D/N/R** gear button, **L / R**
  indicators with blinking amber lamps, **HORN** (two-tone bus horn), **CAM**
  (near chase, far chase, top view, driver view), zoom +/-, and free look by
  dragging the screen.
- **Afternoon lighting**: warm sky, low sun with shadows, golden fog, and road
  markings (dashed yellow centre line and white edge lines on paved roads).
- Real map data: loads `manifest.json` (also cached), road tiles and detail
  data from the existing BD-BUS
  map data (`https://supansarker2007.github.io/BD-BUS/map-data/`), fetches only
  the tiles around the bus, caches each tile in `user://map_cache`, and keeps
  one small fallback tile (`assets/fallback/476_1808.json.gz`) for a first
  launch without internet.
- App name **BD BUS**, own launcher icon (legacy + adaptive), and APKs signed
  with v1 + v2 + v3 signatures, built by GitHub Actions.

Not in this version yet: collision between NPC vehicles and each other
(they still stop behind each other with the distance logic), traffic signals,
pedestrians, other buses serving the stops, and a timetable.

## Download the APK (no computer needed)

1. Open the **Releases** page: `https://github.com/supansarker2007/BD-BUS-Godot/releases`.
2. Open the newest release, for example **BD BUS (Godot) v0.7.0**.
3. Under **Assets**, tap one APK:
   - `BD-BUS-Godot-0.7.0-release.apk` — recommended for playing (faster,
     smaller).
   - `BD-BUS-Godot-0.7.0-debug.apk` — debug build.
4. Tap the APK. If Android asks, allow **Install unknown apps** for the browser
   or file manager you used.
5. If an older BD BUS is already installed and Android says the package
   conflicts, uninstall the old BD BUS first, then install again.
6. Open **BD BUS**. Keep internet on for the first launch while tiles download.

The same APKs are also kept in the build run's **Artifacts** section as a zip.

## Make a new build with a version

1. GitHub → **Actions** → **Build Android APK** → **Run workflow**.
2. Type a version (for example `0.7.0`) and pick `debug` or `release`.
3. Run it. The APK is in the run's **Artifacts** section and in a release
   tagged `v<version>-<build type>` (for example `v0.7.0-debug`).

Every push to `main` builds **both** the release and the debug APK and
publishes them on the release tagged `v<version>` (for example `v0.7.0`).

## Controls

- Touch **◀ ▶** to steer, **▲** to accelerate, **▼** to brake and reverse.
- **D / N / R** on the gear button cycles the gear.
- **HB** is the handbrake (hold it).
- **DOOR** opens or closes the bus door (needed to serve a stop).
- **SKIP** skips the next stop for a small money penalty (Tk 20).
- **L / R** switch the left or right indicator on/off.
- **HORN** sounds the horn while held.
- **CAM** changes the camera view (near chase, far chase, top view, driver).
- **TIME** switches the time of day (Afternoon → Golden evening → Night).
- **+ / −** zoom the camera in chase views.
- Drag on the screen to look around the bus (in driver view: look around the
  cabin).
- On a desktop keyboard: `W A S D` or arrow keys drive, `Space` handbrake,
  `G` gear, `H` horn, `Q` / `E` indicators, `C` camera view, `R` resets the
  camera, `T` time of day, `B` door, `K` skip stop.

## Signing

APKs are signed with the keystore in `android/bdbus.keystore` (alias `bdbus`,
password `bdbus2026`). It is a release keystore kept in the repository on
purpose, so every build has the same signature and a new APK can install over
an old one on the phone. After export, the workflow aligns the APK, re-signs it
with v1 + v2 + v3 signatures using `apksigner`, verifies the signatures, and
checks the package name, app label, icon and launcher activity with `aapt2`.

## Map data and credits

- Map data © OpenStreetMap contributors, ODbL 1.0. Tiles are built by the
  [BD-BUS](https://github.com/supansarker2007/BD-BUS) project and served from its
  GitHub Pages `map-data/` folder.
- Tile grid: 0.05° (about 5.5 km). Tile file name is `floor(lat/0.05)_floor(lon/0.05)`.
- Each road tile is a gzip JSON array of features with `tags` and `geometry`.
- Bus stop POIs come from `map-data/poi/<tile>.json.gz`, cached in
  `user://map_cache/poi/`.

## Project layout

- `main.tscn` — main scene (root node runs `scripts/main.gd`).
- `scripts/main_env.gd` — base script of main: sky and time-of-day presets,
  sun, fog, world environment and bus headlights.
- `scripts/main.gd` — ground, tile streaming, surface index, controls and the
  connection to traffic, scenery, route and HUD.
- `scripts/route.gd` + `scripts/route_base.gd` — bus stops and route from the
  road network and OSM bus stops, stop poles / signs / beacon, passengers,
  fare, money, skip and the HUD texts.
- `scripts/geo.gd` — lat/lon to world metres, road width, road surface class,
  grip and rolling resistance per surface.
- `scripts/tile_manager.gd` — manifest, tile download from GitHub Pages, cache,
  offline fallback.
- `scripts/tile_builder.gd` — builds the 3D road mesh, kerbs, footpaths, wet
  patches and road markings; `scripts/tile_builder_base.gd` holds the generated
  surface textures and road geometry helpers.
- `scripts/road_index.gd` — fast lookup of the road surface under each wheel.
- `scripts/traffic.gd` — NPC traffic (road graph, lanes, stopping distance,
  simple avoidance, low-poly car/bus/rickshaw/CNG/motorcycle models, box
  colliders and the wreck state on impact with the bus).
- `scripts/world_detail.gd` — buildings from real OSM footprints, with height,
  colours, doors and windows, and coarse box collision for nearby buildings;
  `scripts/world_detail_base.gd` holds the generated glass texture and helpers.
- `scripts/scenery.gd` — landcover polygons, trees, small shops and POI name
  boards from the real OSM landcover and POI data, with thin trunk collision
  for nearby trees; `scripts/scenery_base.gd` holds the colours, tree, shop and
  fetch helpers.
- `scripts/street_detail.gd` — street lamps with light pools and signboards
  along main roads near the bus.
- `scripts/sound.gd` — procedural engine, tyre, brake, impact, city, boarding
  tick and door chime sounds.
- `scripts/bus.gd` — bus physics (VehicleBody3D), gears, brakes, surfaces,
  horn and indicators.
- `scripts/bus_model.gd` — BRTC-style coach model, interior and lamps.
- `scripts/camera_rig.gd` — chase, far, top and driver cameras with drag/zoom.
- `scripts/hud.gd` — touch buttons (including DOOR and SKIP), route arrow,
  route / passenger / money texts and status/speed text.
- `icons/` — launcher icon and adaptive icon images.
- `android/bdbus.keystore` — signing keystore for debug and release APKs.
- `export_presets.cfg` — Android export preset (arm64-v8a, GL Compatibility).
