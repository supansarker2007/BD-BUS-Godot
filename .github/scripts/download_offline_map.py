#!/usr/bin/env python3
"""Download every published Bangladesh OSM map-data gzip file for the offline APK."""
import concurrent.futures
import json
import math
import pathlib
import sys
import threading
import time

import requests
from requests.adapters import HTTPAdapter

BASE = "https://supansarker2007.github.io/BD-BUS/map-data/"
ROOT = pathlib.Path("data/offline_map")
SOUTH, NORTH, WEST, EAST, TILE = 20.45, 26.80, 87.90, 92.90, 0.05
WORKERS = 24
MAX_ATTEMPTS = 9
_thread_local = threading.local()

def session():
    """One persistent keep-alive connection pool per worker thread."""
    if not hasattr(_thread_local, "session"):
        client = requests.Session()
        adapter = HTTPAdapter(pool_connections=1, pool_maxsize=1, max_retries=0, pool_block=True)
        client.mount("https://", adapter)
        client.headers.update({"User-Agent": "BD-BUS-offline-bundler/1.0", "Connection": "keep-alive"})
        _thread_local.session = client
    return _thread_local.session

def retry_delay(response, attempt):
    if response is not None and response.status_code == 429:
        value = response.headers.get("Retry-After", "")
        try:
            return max(2, min(60, int(value)))
        except (TypeError, ValueError):
            return min(60, 5 * (attempt + 1))
    return min(30, 2 ** attempt)

def fetch(path):
    url = BASE + path
    for attempt in range(MAX_ATTEMPTS):
        response = None
        try:
            response = session().get(url, timeout=(12, 45), stream=False)
            if response.status_code == 404:
                return None
            if response.status_code in (408, 425, 429, 500, 502, 503, 504):
                if attempt == MAX_ATTEMPTS - 1:
                    response.raise_for_status()
                wait = retry_delay(response, attempt)
                print(f"Retry {attempt + 1}/{MAX_ATTEMPTS} in {wait}s: HTTP {response.status_code} {url}", flush=True)
                time.sleep(wait)
                continue
            response.raise_for_status()
            data = response.content
            if not data.startswith(b"\\x1f\\x8b"):
                raise RuntimeError(f"Not gzip data: {url}")
            target = ROOT / (path if "/" in path else "tiles/" + path)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            return path
        except requests.RequestException:
            if attempt == MAX_ATTEMPTS - 1:
                raise
            wait = retry_delay(response, attempt)
            print(f"Retry {attempt + 1}/{MAX_ATTEMPTS} in {wait}s: {url}", flush=True)
            time.sleep(wait)
        finally:
            if response is not None:
                response.close()
    return None

def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    manifest_response = requests.get(BASE + "manifest.json", timeout=(12, 45))
    manifest_response.raise_for_status()
    manifest = manifest_response.json()
    if not isinstance(manifest, dict) or float(manifest.get("tileDegrees", 0)) != TILE:
        raise RuntimeError("Unexpected map-data manifest or tile size")
    (ROOT / "manifest.json").write_text(json.dumps(manifest, separators=(",", ":")) + "\\n", encoding="utf-8")

    lat_ids = range(math.floor(SOUTH / TILE), math.floor(NORTH / TILE) + 1)
    lon_ids = range(math.floor(WEST / TILE), math.floor(EAST / TILE) + 1)
    keys = [f"{lat}_{lon}" for lat in lat_ids for lon in lon_ids]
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
    all_paths = [(label, folder, path) for label, folder, paths, _ in jobs for path in paths]
    expected = {folder: count for _, folder, _, count in jobs}
    counts = {folder: 0 for folder in expected}
    errors = []
    print(f"Manifest: roads={expected['tiles']}, buildings={expected['buildings']}, landcover={expected['landcover']}, POI={expected['poi']}", flush=True)
    print(f"Candidate URLs: {len(all_paths):,}; manifest compressed size={int(manifest.get('mapDataSizeBytes', 0)):,} bytes; workers={WORKERS}", flush=True)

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
            if done % 500 == 0 or done == len(futures):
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
