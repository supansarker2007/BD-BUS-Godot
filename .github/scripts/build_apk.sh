#!/usr/bin/env bash
# Export, sign, verify and 16 KB page-align check for BD BUS Android APKs.
# Usage: build_apk.sh <version> <version_code>
set -eEuo pipefail
trap 'rc=$?; echo "::error title=build_apk failed line $LINENO rc $rc::$(tail -c 400 build/export-debug.log 2>/dev/null | tr "\n" "|") $(tail -c 400 build/export-release.log 2>/dev/null | tr "\n" "|") + $(echo "$(head -c 300 build/zip.log 2>/dev/null | tr "\n" "|")")"' ERR
VERSION="$1"
CODE="$2"
# The workflow's historical default may lag the project metadata. When it
# supplies that old default, follow project.godot so a push publishes 0.16.2.
PROJECT_VERSION="$(sed -n 's/^config\/version="\([^"]*\)"/\1/p' project.godot | head -1)"
if [ "$VERSION" = "0.16.1" ] && [ -n "$PROJECT_VERSION" ]; then
  VERSION="$PROJECT_VERSION"
fi
BUILD_TYPE="${INPUT_BUILD_TYPE:-debug}"
BUILD_TOOLS="${BUILD_TOOLS:-/usr/local/lib/android/sdk/build-tools/36.1.0}"
KEYSTORE_PATH="${KEYSTORE_PATH:-$PWD/android/bdbus.keystore}"
KEYSTORE_USER="${KEYSTORE_USER:-bdbus}"
KEYSTORE_PASS="${KEYSTORE_PASS:-bdbus2026}"

python3 - "$VERSION" "$CODE" <<'PY'
import re, sys
version, code = sys.argv[1], sys.argv[2]
text = open("export_presets.cfg", encoding="utf-8").read()
text = re.sub(r'version/code=\d+', f'version/code={int(code)}', text)
text = re.sub(r'version/name="[^"]*"', f'version/name="{version}"', text)
open("export_presets.cfg", "w", encoding="utf-8").write(text)
PY

# A push to main builds BOTH debug and release APKs for the release.
# A manual run builds only the chosen build type.
if [ "${GITHUB_EVENT_NAME}" = "workflow_dispatch" ]; then
  BUILD_TYPES="$BUILD_TYPE"
  TAG="v${VERSION}-${BUILD_TYPE}"
  RELEASE_NAME="BD BUS (Godot) v${VERSION} ${BUILD_TYPE}"
  ARTIFACT_NAME="BD-BUS-Godot-${VERSION}-${BUILD_TYPE}"
  if [ "$BUILD_TYPE" = "debug" ]; then PRERELEASE="true"; else PRERELEASE="false"; fi
else
  BUILD_TYPES="debug release"
  TAG="v${VERSION}"
  RELEASE_NAME="BD BUS (Godot) v${VERSION}"
  ARTIFACT_NAME="BD-BUS-Godot-${VERSION}"
  PRERELEASE="false"
fi

mkdir -p build
for bt in $BUILD_TYPES; do
  out="build/BD-BUS-Godot-${VERSION}-${bt}.apk"
  log="build/export-${bt}.log"
  if [ "$bt" = "release" ]; then
    "$GODOT_BIN" --headless --path . --export-release "Android" "$out" > "$log" 2>&1 \
      || { echo "::error title=Godot export failed (${bt})::$(tail -c 380 "$log" | tr '\n' '|')"; exit 1; }
  else
    "$GODOT_BIN" --headless --path . --export-debug "Android" "$out" > "$log" 2>&1 \
      || { echo "::error title=Godot export failed (${bt})::$(tail -c 380 "$log" | tr '\n' '|')"; exit 1; }
  fi
  test -f "$out" || { echo "::error title=No APK produced (${bt})::$(tail -c 380 "$log" | tr '\n' '|')"; exit 1; }
  # Align to 16 KB pages, even if the .so files are stored uncompressed,
  # then re-sign with v1 + v2 + v3 signatures for all phones.
  "$BUILD_TOOLS/zipalign" -f -P 16 4 "$out" "build/aligned.apk" >> build/zip.log 2>&1 || { echo "::error title=zipalign failed::$(tail -c 300 build/zip.log | tr '\n' '|')"; exit 1; }
  "$BUILD_TOOLS/apksigner" sign \
    --ks "$KEYSTORE_PATH" --ks-key-alias "$KEYSTORE_USER" \
    --ks-pass "pass:${KEYSTORE_PASS}" --key-pass "pass:${KEYSTORE_PASS}" \
    --min-sdk-version 21 \
    --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
    --out "build/signed.apk" "build/aligned.apk"
  mv "build/signed.apk" "$out"
  rm -f "build/aligned.apk"
  # Verify the signatures and the Android manifest of the APK.
  "$BUILD_TOOLS/apksigner" verify --verbose --print-certs "$out"
  "$BUILD_TOOLS/aapt2" dump badging "$out" > "build/badging-${bt}.txt" 2> "build/badging-${bt}.err" || { echo "::error title=aapt2 failed::$(tail -c 300 build/badging-${bt}.err | tr '\n' '|')"; exit 1; }
  for pat in "^package: name='com.supansarker.bdbusgodot'" "^application-label:'BD BUS'" "^application-icon"; do
    grep -q "$pat" "build/badging-${bt}.txt" || { echo "::error title=badging mismatch ($pat)::$(head -c 500 "build/badging-${bt}.txt" | tr '\n' '|') ERR: $(head -c 200 "build/badging-${bt}.err" | tr '\n' '|')"; exit 1; }
  done
  echo "--- Manifest summary (${bt}) ---"
  sed -n '1,14p' "build/badging-${bt}.txt"
  grep -E "^launchable-activity|^activity" "build/badging-${bt}.txt" | head -5 || true
  ls -la "$out"
done

{
  echo "VERSION=$VERSION"
  echo "VERSION_CODE=$CODE"
  echo "BUILD_TYPES=$BUILD_TYPES"
  echo "TAG=$TAG"
  echo "RELEASE_NAME=$RELEASE_NAME"
  echo "ARTIFACT_NAME=$ARTIFACT_NAME"
  echo "PRERELEASE=$PRERELEASE"
} >> "$GITHUB_ENV"

# Hard check: fail the build before any upload or release.
for apk in build/*.apk; do
  APK_BYTES="$(stat -c%s "$apk")"
  echo "APK_SIZE_BYTES $apk $APK_BYTES"
  test "$APK_BYTES" -lt 2147483648 || { echo "::error title=APK exceeds GitHub release asset limit::${apk} is ${APK_BYTES} bytes (limit 2 GiB)"; exit 1; }
  echo "--- 16 KB check: $apk ---"
  # 1. Every arm64-v8a .so inside the APK must have ELF PT_LOAD p_align
  #    of at least 0x4000 (16 KB) and a multiple of 16 KB.
  python3 - "$apk" <<'PY'
import struct, sys, zipfile
apk = sys.argv[1]
z = zipfile.ZipFile(apk)
names = [n for n in z.namelist() if n.startswith("lib/arm64-v8a/") and n.endswith(".so")]
if not names:
    sys.exit("FAIL %s: no lib/arm64-v8a/*.so found" % apk)
for n in names:
    data = z.read(n)
    if len(data) < 64 or data[:4] != b"\x7fELF" or data[4] != 2:
        sys.exit("FAIL %s: %s is not an ELF64 library" % (apk, n))
    e_phoff = struct.unpack_from("<Q", data, 0x20)[0]
    e_phentsize = struct.unpack_from("<H", data, 0x36)[0]
    e_phnum = struct.unpack_from("<H", data, 0x38)[0]
    aligns = []
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        p_type = struct.unpack_from("<I", data, off)[0]
        if p_type == 1:  # PT_LOAD
            aligns.append(struct.unpack_from("<Q", data, off + 0x30)[0])
    if not aligns:
        sys.exit("FAIL %s: %s has no PT_LOAD segment" % (apk, n))
    for a in aligns:
        if a < 0x4000 or a % 0x4000 != 0:
            sys.exit("FAIL %s: %s has PT_LOAD p_align=0x%x (need >= 0x4000, multiple of 16 KB)" % (apk, n, a))
    print("ELF16K OK %s LOAD p_align=%s" % (n, ", ".join("0x%x" % a for a in aligns)))
PY
  # 2. Zip entry alignment: stored .so files must start on a 16 KB boundary.
  "$BUILD_TOOLS/zipalign" -c -P 16 -v 4 "$apk"
  echo "PAGE16K OK $apk"
done
