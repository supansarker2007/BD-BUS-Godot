#!/usr/bin/env python3
"""Download every published Bangladesh OSM map-data gzip file for the offline APK."""
import concurrent.futures
import json
import math
import os
import pathlib
import sys
import time
import urllib.error
import urllib.request

BASE = "https://supansarker2007.github.io/BD-BUS/map-data/"
ROOT = pathlib.Path("data/offline_map")
SOUTH, NORTH, WEST, EAST, TILE = 20.45, 26.80, 87.90, 92.90, 0.05
WORKERS = 8
EXPECTED = {"tiles": 5937, "landcover": 4134, "poi": 2835}

def fetch(path):
    url = BASE + path
    for attempt in range(9):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "BD-BUS-offline-bundler/1.0"})
            with urllib.request.urlopen(req, timeout=35) as response:
                if response.status != 200:
                    raise RuntimeError(f"HTTP {response.status}: {url}")
                data = response.read()
            if not data.startswith(b"\x1f\x8b"):
                raise RuntimeError(f"Not gzip data: {url}")
            target = ROOT / (path if "/" in path else "tiles/" + path)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            return path
        except urllib.error.HTTPError as exc:
            if exc.code == 404:
                return None
            if exc.code not in (408, 425, 429, 500, 502, 503, 504) or attempt == 8:
                raise
            if exc.code == 429:
                retry_after = exc.headers.get("Retry-After", "")
                try:
                    wait_seconds = max(10, min(60, int(retry_after)))
                except (TypeError, ValueError):
                    wait_seconds = min(60, 15 * (attempt + 1))
            else:
                wait_seconds = min(20, 2 ** attempt)
        except (urllib.error.URLError, TimeoutError, OSError):
            if attempt == 8:
                raise
            wait_seconds = min(20, 2 ** attempt)
        print(f"Retry {attempt + 1}/9 after {wait_seconds}s: {url}", flush=True)
        time.sleep(wait_seconds)
    return None

def run_batch(label, paths, expected=None):
    paths = list(paths)
    print(f"{label}: probing {len(paths):,} candidate files with {WORKERS} parallel workers", flush=True)
    found = []
    errors = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = {pool.submit(fetch, p): p for p in paths}
        done = 0
        for future in concurrent.futures.as_completed(futures):
            done += 1
            try:
                result = future.result()
                if result:
                    found.append(result)
            except Exception as exc:
                errors.append((futures[future], str(exc)))
            if done % 2000 == 0 or done == len(futures):
                print(f"{label}: {done:,}/{len(futures):,} checked; {len(found):,} downloaded; {len(errors):,} errors", flush=True)
    if errors:
        raise RuntimeError(f"{label}: {len(errors)} download errors; first: {errors[:5]}")
    if expected is not None and len(found) != expected:
        raise RuntimeError(f"{label}: expected {expected} files from manifest, found {len(found)}")
    return found

def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    manifest_path = ROOT / "manifest.json"
    manifest = json.loads(urllib.request.urlopen(BASE + "manifest.json", timeout=30).read().decode("utf-8"))
    if not isinstance(manifest, dict) or float(manifest.get("tileDegrees", 0)) != TILE:
        raise RuntimeError("Unexpected map-data manifest or tile size")
    manifest_path.write_text(json.dumps(manifest, separators=(",", ":")) + "\n", encoding="utf-8")
    lat_ids = range(math.floor(SOUTH / TILE), math.floor(NORTH / TILE) + 1)
    lon_ids = range(math.floor(WEST / TILE), math.floor(EAST / TILE) + 1)
    keys = [f"{lat}_{lon}" for lat in lat_ids for lon in lon_ids]
    # Road, POI and landcover filenames are keyed by the same published 0.05-degree grid.
    road_paths = [f"{key}.json.gz" for key in keys]
    land_paths = [f"landcover/{key}.json.gz" for key in keys]
    poi_paths = [f"poi/{key}.json.gz" for key in keys]
    building_parts = manifest.get("buildingParts")
    if not isinstance(building_parts, dict):
        raise RuntimeError("Manifest does not contain the buildingParts index")
    building_paths = []
    for key, count in building_parts.items():
        count = int(count)
        if count < 1:
            raise RuntimeError(f"Invalid building part count for {key}: {count}")
        for part in range(count):
            suffix = f"_part{part}" if count > 1 else ""
            building_paths.append(f"buildings/{key}{suffix}.json.gz")
    jobs = [
        ("roads", "tiles", road_paths, int(manifest["tileCount"])),
        ("landcover", "landcover", land_paths, int(manifest["landcoverTileCount"])),
        ("POI", "poi", poi_paths, int(manifest["poiTileCount"])),
        ("buildings", "buildings", building_paths, int(manifest["buildingPartFileCount"])),
    ]
    # Four independent categories download concurrently; each category also uses a bounded pool.
    # A single shared pool avoids multiplying the connection count.
    all_paths = [(label, folder, path) for label, folder, paths, _ in jobs for path in paths]
    expected = {folder: count for _, folder, _, count in jobs}
    counts = {folder: 0 for folder in expected}
    errors = []
    print(f"Manifest: roads={expected['tiles']}, buildings={expected['buildings']}, landcover={expected['landcover']}, POI={expected['poi']}", flush=True)
    print(f"Candidate URLs: {len(all_paths):,}; manifest compressed size={int(manifest.get('mapDataSizeBytes', 0)):,} bytes", flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = {pool.submit(fetch, path): (label, folder, path) for label, folder, path in all_paths}
        done = 0
        for future in concurrent.futures.as_completed(futures):
            label, folder, path = futures[future]
            done += 1
            try:
                if future.result():
                    counts[folder] += 1
            except Exception as exc:
                errors.append((path, str(exc)))
            if done % 3000 == 0 or done == len(futures):
                print(f"Offline map download: {done:,}/{len(futures):,}; counts={counts}; errors={len(errors)}", flush=True)
    if errors:
        raise RuntimeError(f"Map download failed ({len(errors)} errors); first: {errors[:8]}")
    for folder, count in expected.items():
        if counts[folder] != count:
            raise RuntimeError(f"Incomplete {folder}: expected {count} files, downloaded {counts[folder]}")
    actual_bytes = sum(p.stat().st_size for p in ROOT.rglob("*.json.gz"))
    declared_bytes = int(manifest.get("mapDataSizeBytes", 0))
    print(f"Verified all map files: {counts}; compressed bytes={actual_bytes:,}; manifest says={declared_bytes:,}", flush=True)
    if declared_bytes and actual_bytes < declared_bytes * 0.98:
        raise RuntimeError("Downloaded map-data byte count is materially below the manifest total")
    if actual_bytes >= 2 * 1024**3:
        raise RuntimeError(f"Compressed map-data alone exceeds 2 GiB: {actual_bytes:,}")
    print(f"OFFLINE_MAP_OK files={sum(counts.values()) + 1} bytes={actual_bytes:,}", flush=True)

if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"::error title=Offline map download failed::{exc}", file=sys.stderr)
        raise
