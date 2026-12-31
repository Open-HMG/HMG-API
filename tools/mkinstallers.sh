#!/bin/sh
# Make HMG-API's install downloads in out/dist/:
#   hmgapi-<v>.img.xz       the USB-entry stick, installation and update: nothing has to be on
#                           the head unit first (tools/mkusbentry.py, 260 packages). A whole
#                           stick, to write with a USB image writer (tools/mkstick.py). The
#                           install download a release has (.github/workflows/release.yml),
#                           beside the signed update (hmgapi-<v>-update.zip) and the mod SDK
#   hmgapi-<v>.tar.xz       the same stick's files, for an owner who'd rather copy them
#   hmgapi-<v>-uninstall.img.xz, .tar.xz  the same route built to uninstall (tools/mkusbentry.py
#                           --uninstall), for an owner with no working app and no adb. In a
#                           release too
#                           Both sticks are .xz, not .zip: a zip can't see that the 260 packages
#                           hold one payload, so it's about 390 MB where these are about 2 MB
#   hmgapi-<v>-usb.zip      in a release unlisted (the fallback for a car that doesn't read the
#                           USB stick, #468), and for maintainers and testers: the DSP OTA stick
#                           (install, update, uninstall) and the app's HMGAPI/updates. No
#                           NEMESIS.data: NEMESIS offering the same package from the stick
#                           could start a second install at once
#   hmgapi-<v>-adb.zip      for maintainers and testers, never in a release: hmgapi-adb.sh and
#                           the payload
# No NEMESIS downloads: HMG-API 2.0 doesn't install through NEMESIS (install/nemesis/README.md).
# Every one carries the same payload (out/payload) and ends in install/common/install.sh.
# No stick carries mods (2.0): owners get them from Get mods, or a mod's own release zip in
# HMGAPI/updates. Both sticks' HMGAPI/updates have the signed release (tools/mkrelease.sh, if
# the release key is here) and nothing else, so the app's Check the USB stick finds the update
# on the one download owners are given (a 1.1.0 unit's Check USB updates too).
set -e
cd "$(dirname "$0")/.."
./build.sh payload >/dev/null
V=$(cat out/payload/VERSION)
D=$PWD/out/dist
mkdir -p "$D"
rm -f "$D/hmgapi-$V.img.xz" "$D/hmgapi-$V.tar.xz" "$D/hmgapi-$V-uninstall.img.xz" "$D/hmgapi-$V-uninstall.tar.xz" \
    "$D/hmgapi-$V.zip" "$D/hmgapi-$V-uninstall.zip" "$D/hmgapi-$V-usb.zip" "$D/hmgapi-$V-adb.zip"   # the sticks' .zip: an older build's
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT

# zipdir <dir> <zip>: fixed order and times, so the same input gives the same zip on any machine
# (UTC and the C locale for all of it: zip writes local times, sort follows the locale).
zipdir() { (cd "$1" && export TZ=UTC LC_ALL=C && find . -type f | xargs touch -d 2026-01-01T00:00:00 && find . -type f | sed 's#^\./##' | sort | zip -q -X -D "$2" -@); }
readme() { sed "s/@VERSION@/$V/" "$1" > "$2"; }

# the signed release, for both sticks' HMGAPI/updates as hmgapi-<v>-update.zip: the name the
# release attaches it by (the app's home Wi-Fi update downloads it by that name), so it isn't
# mixed up with the stick's own download. The app finds it by what's in it, not its name.
RK=${HMGAPI_RELEASE_KEY:-$HOME/hmg-private/keys/leafia-release.key}
REL=
if [ -f "$RK" ]; then REL=$(tools/mkrelease.sh "$RK" | tail -1); else echo "no release key here: HMGAPI/updates has no HMG-API release"; fi

# adb
A=$W/adb/hmgapi-$V-adb
mkdir -p "$A"
cp install/adb/hmgapi-adb.sh "$A/" && chmod 755 "$A/hmgapi-adb.sh"
cp -r out/payload "$A/payload"
readme install/adb/README.txt "$A/README.txt"
zipdir "$W/adb" "$D/hmgapi-$V-adb.zip"

# USB stick
U=$W/usb
mkdir -p "$U/HMGAPI/install" "$U/HMGAPI/updates"
python3 - install/usb/troubleShooter "$U/ota_package.tar" <<'PY'
import io, sys, tarfile
data = open(sys.argv[1], "rb").read()
# what the DSP agent runs reliably: one regular file, troubleShooter, 0755, root (no ./map/new_one)
with tarfile.open(sys.argv[2], "w", format=tarfile.GNU_FORMAT) as t:
    i = tarfile.TarInfo("troubleShooter"); i.size = len(data); i.mode = 0o755; i.uid = i.gid = 0; i.mtime = 0
    t.addfile(i, io.BytesIO(data))
PY
cp -r out/payload "$U/HMGAPI/install/payload"
if [ -n "$REL" ]; then cp "$REL" "$U/HMGAPI/updates/hmgapi-$V-update.zip"; fi
readme install/usb/README.txt "$U/README.txt"
zipdir "$U" "$D/hmgapi-$V-usb.zip"

# USB-entry stick, hmgapi-<v>.img.xz and .tar.xz: the one route owners are given, for installs and updates. The head unit's own update extractor
# stages the agent and the payload, and the unit's factory init slot installs at the next
# restart, so it needs nothing on the unit first. All 260 package names, because the
# extractor picks by filename and only the car knows which is its own. No --template: every
# byte in these tars is ours (tools/mkusbentry.py).
./build.sh usbentry >/dev/null
rm -rf "$W/usbentry"
python3 tools/mkusbentry.py --out "$W/usbentry" >/dev/null
if [ -n "$REL" ]; then mkdir -p "$W/usbentry/HMGAPI/updates" && cp "$REL" "$W/usbentry/HMGAPI/updates/hmgapi-$V-update.zip"; fi
python3 tools/mkstick.py "$W/usbentry" --image "$D/hmgapi-$V.img.xz" --tar "$D/hmgapi-$V.tar.xz" >/dev/null

# the uninstall stick, hmgapi-<v>-uninstall.img.xz and .tar.xz: the same route, its agent running HMG-API's
# uninstaller. Nothing in HMGAPI/updates: it isn't for updating.
rm -rf "$W/uninstall"
python3 tools/mkusbentry.py --uninstall --out "$W/uninstall" >/dev/null
python3 tools/mkstick.py "$W/uninstall" --image "$D/hmgapi-$V-uninstall.img.xz" --tar "$D/hmgapi-$V-uninstall.tar.xz" >/dev/null

for z in "$D/hmgapi-$V.img.xz" "$D/hmgapi-$V.tar.xz" "$D/hmgapi-$V-uninstall.img.xz" "$D/hmgapi-$V-uninstall.tar.xz" "$D/hmgapi-$V-usb.zip" "$D/hmgapi-$V-adb.zip"; do echo "$z $(du -k "$z" | cut -f1) KB"; done
