# BD BUS (Godot 4 · Android)

Native Android version of the BD BUS game, made with Godot 4.3, GDScript and the
GL Compatibility renderer (for phones). This repository shows the real
OpenStreetMap road map of Bangladesh in 3D and lets you drive a bus on it.

## What is in this version (0.2.0)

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
- Real map data: loads `manifest.json` and road tiles from the existing BD-BUS
  map data (`https://supansarker2007.github.io/BD-BUS/map-data/`), fetches only
  the tiles around the bus, caches each tile in `user://map_cache`, and keeps
  one small fallback tile (`assets/fallback/476_1808.json.gz`) for a first
  launch without internet.
- App name **BD BUS**, own launcher icon (legacy + adaptive), and APKs signed
  with v1 + v2 + v3 signatures, built by GitHub Actions.

Not in this version yet: traffic, buildings, trees and detailed scenery.

## Download the APK (no computer needed)

1. Open the **Releases** page: `https://github.com/supansarker2007/BD-BUS-Godot/releases`.
2. Open the newest release, for example **BD BUS (Godot) v0.2.0**.
3. Under **Assets**, tap one APK:
   - `BD-BUS-Godot-0.2.0-release.apk` — recommended for playing (faster,
     smaller).
   - `BD-BUS-Godot-0.2.0-debug.apk` — debug build.
4. Tap the APK. If Android asks, allow **Install unknown apps** for the browser
   or file manager you used.
5. If an older BD BUS is already installed and Android says the package
   conflicts, uninstall the old BD BUS first, then install again.
6. Open **BD BUS**. Keep internet on for the first launch while tiles download.

The same APKs are also kept in the build run's **Artifacts** section as a zip.

## Make a new build with a version

1. GitHub → **Actions** → **Build Android APK** → **Run workflow**.
2. Type a version (for example `0.2.0`) and pick `debug` or `release`.
3. Run it. The APK is in the run's **Artifacts** section and in a release
   tagged `v<version>-<build type>` (for example `v0.2.0-debug`).

Every push to `main` builds **both** the release and the debug APK and
publishes them on the release tagged `v<version>` (for example `v0.2.0`).

## Controls

- Touch **◀ ▶** to steer, **▲** to accelerate, **▼** to brake and reverse.
- **D / N / R** on the gear button cycles the gear.
- **HB** is the handbrake (hold it).
- **L / R** switch the left or right indicator on/off.
- **HORN** sounds the horn while held.
- **CAM** changes the camera view (near chase, far chase, top view, driver).
- **+ / −** zoom the camera in chase views.
- Drag on the screen to look around the bus (in driver view: look around the
  cabin).
- On a desktop keyboard: `W A S D` or arrow keys drive, `Space` handbrake,
  `G` gear, `H` horn, `Q` / `E` indicators, `C` camera view, `R` resets the
  camera.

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

## Project layout

- `main.tscn` — main scene (root node runs `scripts/main.gd`).
- `scripts/main.gd` — afternoon sky, sun, ground, tile streaming, surface index.
- `scripts/geo.gd` — lat/lon to world metres, road width, road surface class,
  grip and rolling resistance per surface.
- `scripts/tile_manager.gd` — manifest, tile download from GitHub Pages, cache,
  offline fallback.
- `scripts/tile_builder.gd` — builds the 3D road mesh and road markings.
- `scripts/road_index.gd` — fast lookup of the road surface under each wheel.
- `scripts/bus.gd` — bus physics (VehicleBody3D), gears, brakes, surfaces,
  horn and indicators.
- `scripts/bus_model.gd` — BRTC-style coach model, interior and lamps.
- `scripts/camera_rig.gd` — chase, far, top and driver cameras with drag/zoom.
- `scripts/hud.gd` — touch buttons and status/speed text.
- `icons/` — launcher icon and adaptive icon images.
- `android/bdbus.keystore` — signing keystore for debug and release APKs.
- `export_presets.cfg` — Android export preset (arm64-v8a, GL Compatibility).
