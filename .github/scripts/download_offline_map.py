#!/usr/bin/env python3
"""Download every published Bangladesh OSM map-data gzip file for the offline APK.

The job is resumable: any file already on disk that is valid gzip is skipped, so a
rerun (or a run that restored an incomplete cache) continues where the last attempt
stopped. Files are written to a temporary name and renamed, so a killed run never
leaves a half written tile behind. Downloads retry in phases: a first wide pass,
then narrower cleanup passes over only the files that are still missing.
"""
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
# (workers, attempts per file) for each pass. Later passes are slower and calmer.
PASSES = [(12, 6), (6, 6), (4, 8), (4, 8)]
GZIP_MAGIC = b"\x1f\x8b"
_thread_local = threading.local()


def session():
    """One persistent keep-alive connection per worker thread."""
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
            return max(2, min(120, int(value)))
        except (TypeError, ValueError):
            return min(120, 10 * (attempt + 1))
    return min(60, 2 ** attempt)


def target_for(path):
    return ROOT / (path if "/" in path else "tiles/" + path)


def is_complete(path):
    """True when the target file exists and starts with the gzip magic bytes."""
    target = target_for(path)
    try:
        if not target.is_file() or target.stat().st_size < 20:
            return False
        with target.open("rb") as handle:
            return handle.read(2) == GZIP_MAGIC
    except OSError:
        return False


def fetch(path, attempts):
    """Fetch one file. Returns True when it is on disk, False for a 404."""
    url = BASE + path
    target = target_for(path)
    if is_complete(path):
        return True
    for attempt in range(attempts):
        response = None
        try:
            response = session().get(url, timeout=(12, 45), stream=False)
            if response.status_code == 404:
                return False
            if response.status_code in (408, 425, 429, 500, 502, 503, 504):
                if attempt == attempts - 1:
                    raise RuntimeError(f"HTTP {response.status_code}")
                wait = retry_delay(response, attempt)
                print(f"Retry {attempt + 1}/{attempts} in {wait}s: HTTP {response.status_code} {url}", flush=True)
                time.sleep(wait)
                continue
            response.raise_for_status()
            data = response.content
            if not data.startswith(GZIP_MAGIC):
                raise RuntimeError(f"Not gzip data: {url}")
            target.parent.mkdir(parents=True, exist_ok=True)
            # Write beside the target and rename, so an interrupted run keeps no broken tile.
            temp = target.with_name(target.name + ".part")
            temp.write_bytes(data)
            temp.replace(target)
            return True
        except (requests.RequestException, OSError, RuntimeError) as exc:
            if attempt == attempts - 1:
                raise RuntimeError(str(exc))
            wait = min(60, 2 ** attempt)
            print(f"Retry {attempt + 1}/{attempts} in {wait}s: {exc}", flush=True)
            time.sleep(wait)
        finally:
            if response is not None:
                response.close()
    raise RuntimeError(f"Could not download {url}")


def missing_paths(paths):
    return [path for path in paths if not is_complete(path)]


def count_files(folder):
    return sum(1 for _ in (ROOT / folder).rglob("*.json.gz"))


def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    manifest = None
    for attempt in range(6):
        try:
            response = requests.get(BASE + "manifest.json", timeout=(12, 45))
            response.raise_for_status()
            manifest = response.json()
            break
        except (requests.RequestException, ValueError) as exc:
            if attempt == 5:
                raise RuntimeError(f"Could not read map manifest: {exc}")
            time.sleep(5 * (attempt + 1))
    if not isinstance(manifest, dict) or float(manifest.get("tileDegrees", 0)) != TILE:
        raise RuntimeError("Unexpected map-data manifest or tile size")
    (ROOT / "manifest.json").write_text(json.dumps(manifest, separators=(",", ":")) + "\n", encoding="utf-8")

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
    all_paths = [path for _, _, paths, _ in jobs for path in paths]
    expected = {folder: count for _, folder, _, count in jobs}
    present = {folder: count_files(folder) for folder in expected}
    pending = missing_paths(all_paths)
    print(
        "Manifest: roads={tiles}, buildings={buildings}, landcover={landcover}, POI={poi}".format(**expected),
        flush=True,
    )
    print(
        f"Candidate URLs: {len(all_paths):,}; already on disk: {len(all_paths) - len(pending):,}; "
        f"missing: {len(pending):,}; manifest compressed size={int(manifest.get('mapDataSizeBytes', 0)):,} bytes",
        flush=True,
    )

    for index, (workers, attempts) in enumerate(PASSES):
        if not pending:
            break
        print(f"Pass {index + 1}/{len(PASSES)}: {len(pending):,} files with {workers} workers", flush=True)
        errors = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            futures = {pool.submit(fetch, path, attempts): path for path in pending}
            done = 0
            for future in concurrent.futures.as_completed(futures):
                done += 1
                try:
                    future.result()
                except Exception as exc:  # noqa: BLE001 - collected and reported below
                    errors.append((futures[future], str(exc)))
                if done % 500 == 0 or done == len(futures):
                    print(f"Pass {index + 1}: {done:,}/{len(futures):,} done; errors={len(errors):,}", flush=True)
        pending = missing_paths(pending)
        print(f"Pass {index + 1} finished: still missing {len(pending):,}; last errors={errors[:5]}", flush=True)
        if pending and index < len(PASSES) - 1:
            time.sleep(15)

    final = {folder: count_files(folder) for folder in expected}
    print(f"Final counts: {final}", flush=True)
    for folder, count in expected.items():
        if final[folder] != count:
            raise RuntimeError(f"Incomplete {folder}: expected {count} files, found {final[folder]}")
    actual_bytes = sum(path.stat().st_size for path in ROOT.rglob("*.json.gz"))
    declared_bytes = int(manifest.get("mapDataSizeBytes", 0))
    print(f"Verified all map files: {final}; compressed bytes={actual_bytes:,}; manifest says={declared_bytes:,}", flush=True)
    if declared_bytes and actual_bytes < declared_bytes * 0.98:
        raise RuntimeError("Downloaded map-data byte count is materially below the manifest total")
    if actual_bytes >= 2 * 1024**3:
        raise RuntimeError(f"Compressed map-data alone exceeds 2 GiB: {actual_bytes:,}")
    print(f"OFFLINE_MAP_OK files={sum(final.values()) + 1} bytes={actual_bytes:,}", flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # noqa: BLE001 - the message is the CI annotation
        print(f"::error title=Offline map download failed::{exc}", file=sys.stderr)
        raise
