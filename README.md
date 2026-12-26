# BD BUS (Godot 4 · Android)

Native Android version of the BD BUS game, made with Godot 4.3, GDScript and the
GL Compatibility renderer (for phones). This repository is milestone 1: a
foundation that builds to an APK and shows the real OpenStreetMap road map of
Bangladesh in 3D.

## What is in this milestone

- Godot project (`project.godot`, `main.tscn`, `scripts/`) with a basic landscape,
  sky, sun light, fog and an on-screen touch UI prepared for driving.
- Real map data: loads `manifest.json` and road tiles from the existing BD-BUS map
  data (`https://supansarker2007.github.io/BD-BUS/map-data/`), fetches only the
  tiles around the bus on demand, and caches each tile in `user://map_cache`.
  The app does not bundle the 124 MB dataset. A single small fallback tile
  (`assets/fallback/476_1808.json.gz`, about 3 KB, main roads around the start point) is bundled for
  a first launch without internet.
- Roads are drawn as 3D ribbons from the real OSM geometry. Width comes from real
  OSM `width`/`lanes`/`highway` tags. Colour comes from the real OSM `surface`
  tag (asphalt, concrete, brick, dirt, gravel, mud, broken, construction).
- A placeholder bus at a real start point on New Airport Road (Dhaka), with a
  chase camera that can be dragged around the bus, zoomed, and switched between
  three views.
- GitHub Actions workflow (`.github/workflows/android-build.yml`) that exports a
  debug or release APK, uploads it as a build artifact, and publishes it as a
  GitHub Release asset.

Not in this milestone yet: realistic bus models, tyre physics, traffic, buildings,
trees and scenery. Those come in later steps.

## Download the APK (no computer needed)

1. Open the **Releases** page: `https://github.com/supansarker2007/BD-BUS-Godot/releases`.
2. Open the newest release, for example **BD BUS (Godot) v0.1.0 debug**.
3. Under **Assets**, tap `BD-BUS-Godot-0.1.0-debug.apk`. The APK file downloads
   directly. No zip and no GitHub login needed.
4. Tap the APK. If Android asks, allow **Install unknown apps** for the browser
   or file manager you used.
5. Open **BD BUS**. Keep internet on for the first launch while tiles download.

The same APK is also kept in the build run's **Artifacts** section as a zip file.

## Make a new build with a version

1. GitHub → **Actions** → **Build Android APK** → **Run workflow**.
2. Type a version (for example `0.2.0`) and pick `debug` or `release`.
3. Run it. The APK is in the run's **Artifacts** section, and it is also added to
   a new release tagged `v<version>-<build type>` (for example `v0.2.0-debug`).

Every push to `main` also builds a debug APK automatically (`0.1.0`).

## Controls

- Touch **◀ ▶** to steer, **▲** to accelerate, **▼** to brake and reverse.
- Drag on empty screen space to look around the bus.
- **CAM** changes the camera view (near chase, far chase, top-down).
- **+ / −** zoom the camera.
- On a desktop keyboard: `W A S D` or arrow keys drive, `C` changes the camera,
  `R` resets the camera.

## Map data and credits

- Map data © OpenStreetMap contributors, ODbL 1.0. Tiles are built by the
  [BD-BUS](https://github.com/supansarker2007/BD-BUS) project and served from its
  GitHub Pages `map-data/` folder.
- Tile grid: 0.05° (about 5.5 km). Tile file name is `floor(lat/0.05)_floor(lon/0.05)`.
- Each road tile is a gzip JSON array of features with `tags` and `geometry`.

## Project layout

- `main.tscn` — main scene (root node runs `scripts/main.gd`).
- `scripts/main.gd` — sky, sun, ground, tile streaming around the bus, start point.
- `scripts/geo.gd` — lat/lon to world metres, road width, road surface class.
- `scripts/tile_manager.gd` — manifest, tile download from GitHub Pages, cache,
  offline fallback.
- `scripts/tile_builder.gd` — builds the 3D road mesh for one tile.
- `scripts/bus.gd` — placeholder bus visual and simple driving.
- `scripts/camera_rig.gd` — draggable chase camera with zoom and views.
- `scripts/hud.gd` — touch buttons and status text.
- `export_presets.cfg` — Android export preset (arm64-v8a, GL Compatibility).
