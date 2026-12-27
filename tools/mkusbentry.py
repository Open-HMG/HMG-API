#!/usr/bin/env python3
"""Build the USB-entry install stick: HMG-API installs with the stick plugged in.

    tools/mkusbentry.py [--out out/dist] [--uninstall]

--uninstall builds the uninstall stick instead: the same files, with the agent stamped to run
HMG-API's uninstaller rather than install.sh (install/usbentry/matagent, MODE), and its own
README (install/usbentry/README-uninstall.txt). It's for an owner with no working app and no
adb: the stick is out of the port when the agent runs, so no file put on an install stick
could ask for an uninstall.

The head unit's own update extractor stages three files under /data, and the unit's own
factory init slot runs the agent as root at the next restart. install/usbentry/README.txt
is the owner-facing flow; install/usbentry/matagent is what ends up running.

What goes in each tar (nothing else, and nothing in /system):

    /data/local/tmp/MAT/matagent        the agent (install/usbentry/matagent)
    /data/local/tmp/MAT/matagent.md5    its md5, for the setup app to check it by
    /data/local/tmp/MAT/payload.tgz     out/payload, gzipped
    /data/app/hmgapi-entry.apk          the setup app, which arms the slot once
    <each USB mount>/HMGAPI-usbentry-ready.txt   a marker, so the owner can see it worked

Every byte written here is ours: the descriptor below, the release-note directories the
traversal escapes from, and HMG-API's own files. No manufacturer file is read or shipped,
so no update package is needed to build a stick.

The extractor picks a package by FILENAME and takes exactly one of the 260 combinations,
the one matching the car, so the stick carries them all and the unit chooses; --only
names one if it is already known (a tester's second stick).

--template takes a genuine new_system_package_*.tar and clones its ./update.info,
./update_info and ./usb_news instead. It is optional and only for comparing against a
real package in testing: it makes the stick carry manufacturer bytes, so it is never how
a release is built.
"""

import argparse
import gzip
import hashlib
import io
import os
import posixpath
import sys
import tarfile

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# The extractor's working directory, and the hops out of the release-note folder in it.
EXTRACT_CWD = "/storage/upgrade"
TRAVERSAL_PREFIX = "./usb_news/../../.."

# Above every real build, so the unit's "is this newer than me?" check passes anywhere.
VERSION = "V099.999.999999"

# Every brand code and region seen in Gen5W firmware, and both variants. 13 x 10 x 2 = 260.
# SGP and GEN are in the list because cars run them: the Singapore Ioniq 6 is
# CEEV.SGP. (maps/hyundai/ceev/sgp/260907), and GEN ("General") is the build import
# cars get where no region of their own exists. tools/car-triage.py has every code.
BRANDS = ["HMC", "KMC", "HMCSE", "KMCSE", "ECOHMC", "ECOHMCSE", "ECOKMC", "ECOKMCSE",
          "GENESIS", "GENESISSE", "ECOGENESIS", "ECOGENESISSE", "HYUNDAISE"]
REGIONS = ["USA", "CAN", "KOR", "MES", "BRA", "IDN", "IND", "JPN", "SGP", "GEN"]
VARIANTS = ["0000", "1000"]

# Cloned from the template, and nothing else: all the rest of a real package is
# gigabytes of flashable images that belong nowhere near this stick.
SCAFFOLD_KEEP = ("./update.info", "./update_info", "./usb_news")
SCAFFOLD_MAX = 256 * 1024

AGENT_DIR = "/data/local/tmp/MAT"           # fixed by the unit's init.daudio.rc
APK_PATH = "/data/app/hmgapi-entry.apk"
USB_MOUNTS = ["/storage/usb0", "/storage/usb1", "/storage/usb2"]
MARKER_NAME = "HMGAPI-usbentry-ready.txt"

# A descriptor we write must never name any of these: each one flashes firmware that a
# failed write can leave permanently broken.
DESCRIPTOR_FORBIDDEN = ("micom", "modem", "ffu", "gps", "/vr", "./vr",
                        "amp_module", "audio_map")
# A member that looks like a firmware image is a bug in this script, never an intention.
FLASHABLE = ("enc_", "micom", "modem", "navi", "recovery", "boot.img", "lk.rom",
             "ffu", ".ext4", ".img", "splash", "troubleShooter")


def md5(data: bytes) -> str:
    return hashlib.md5(data).hexdigest()


def descriptor(swversion: str) -> bytes:
    """./update.info, written here rather than cloned from the template.

    A stock descriptor declares every component of a real update, including the MICOM,
    modem and eMMC firmware this stick does not carry. Declaring only what we carry is
    plain honesty. So: one file, in the first section, with an all-zero SHA224 that
    cannot match. Verification fails inside ./system and the later sections never come
    up -- and by then the members are already extracted, which is all this needs.
    """
    text = (f"SWVERSION - {swversion}\n"
            "\n"
            "./system\n"
            f": hmgapi_usbentry_absent.bin:{'0' * 56}\n")
    low = text.lower()
    for bad in DESCRIPTOR_FORBIDDEN:
        if bad in low:
            sys.exit(f"refusing to build: the descriptor names {bad!r}")
    return text.encode("ascii")


def scaffold_ours():
    """The scaffold, written here: the release-note directories and nothing else.

    What the extractor needs is `./usb_news`, because that is the directory our members
    escape from -- `./usb_news/../../..` only resolves if the path exists. Seen on an
    emulated head unit with a UNECE build, not yet on a car: with no `./update_info` at
    all the updater notes it missing, carries on, and extracts `./usb_news/` with the
    escaping members anyway, failing only
    afterwards. The release notes a stock package puts in there are not read either.

    `ca` and `us` are kept because that is the shape the tested tar had; only `./usb_news`
    itself is load-bearing.
    """
    out = []
    for name in ("./usb_news", "./usb_news/ca", "./usb_news/us"):
        ti = tarfile.TarInfo(name)
        ti.type, ti.mode, ti.mtime = tarfile.DIRTYPE, 0o755, 0
        ti.uid, ti.gid, ti.uname, ti.gname = 0, 0, "root", "root"
        out.append((ti, b""))
    ti = tarfile.TarInfo("./update.info")       # write_tar fills in the descriptor
    ti.type, ti.mode, ti.mtime = tarfile.REGTYPE, 0o644, 0
    ti.uid, ti.gid, ti.uname, ti.gname = 0, 0, "root", "root"
    out.append((ti, b""))
    return out


def scaffold(template: str):
    """--template only: the three small stock members, verbatim; everything else dropped.

    Cloning these is not needed (see scaffold_ours) and puts manufacturer bytes on the
    stick, so this path exists for testing against a real package and nothing else.
    """
    kept = []
    with tarfile.open(template, "r") as tar:
        for m in tar:
            name = m.name.rstrip("/")
            if m.name.startswith(TRAVERSAL_PREFIX) or ".." in name.split("/"):
                continue   # a payload from an earlier build, if the template was reused
            if not (m.isreg() or m.isdir()):
                continue
            if not any(name == k or name.startswith(k + "/") for k in SCAFFOLD_KEEP):
                continue
            if m.isreg() and m.size > SCAFFOLD_MAX:
                continue
            kept.append((m, tar.extractfile(m).read() if m.isreg() else b""))
    for want in ("./update.info", "./update_info"):
        if not any(m.name.rstrip("/") == want for m, _ in kept):
            sys.exit(f"{os.path.basename(template)}: no {want}. Is this a "
                     "new_system_package_*.tar from an update for this car?")
    return kept


def check_members(names):
    """Refuse to write a tar that could touch anything we did not intend.

    Every escaping member must land in one of exactly three places: the agent's own
    directory, the setup app in /data/app, or a marker on a USB mount point. Anything
    else is a mistake in this script, and a stick is the wrong place to find it.
    """
    markers = {m + "/" + MARKER_NAME for m in USB_MOUNTS}
    for name in names:
        resolved = posixpath.normpath(posixpath.join(EXTRACT_CWD, name))
        if resolved == EXTRACT_CWD or resolved.startswith(EXTRACT_CWD + "/"):
            continue   # a scaffold member, staying where it belongs
        if resolved == AGENT_DIR or resolved.startswith(AGENT_DIR + "/"):
            continue
        if resolved == APK_PATH or resolved in markers:
            continue
        sys.exit(f"refusing to build: member {name!r} would land at {resolved}")
    for name in names:
        low = posixpath.basename(name).lower()
        if any(bad in low for bad in FLASHABLE):
            sys.exit(f"refusing to build: member {name!r} looks like firmware")


def agent_text(version: str, payload_md5: str, mode: str = "install") -> bytes:
    """install/usbentry/matagent with its build-time values filled in."""
    if mode not in ("install", "uninstall"):
        sys.exit(f"mode {mode!r}: install or uninstall")
    text = open(os.path.join(HERE, "install", "usbentry", "matagent")).read()
    for ph, value in (("@VERSION@", version), ("@PAYLOAD_MD5@", payload_md5), ("@MODE@", mode)):
        if ph not in text:
            sys.exit(f"install/usbentry/matagent: no {ph} to fill in")
        text = text.replace(ph, value)
    return text.encode("utf-8")


def payload_tgz(payload: str) -> bytes:
    """out/payload as one gzip blob: ~1 MB (0.96 MB for 1.1.0), against ~4.5 MB unpacked, in each of 260
    tars. Fixed times and sorted names, so the same payload gives the same bytes."""
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode="w", format=tarfile.GNU_FORMAT) as tar:
        for root, dirs, files in os.walk(payload):
            dirs.sort()
            for name in sorted(files):
                full = os.path.join(root, name)
                rel = os.path.relpath(full, payload)
                ti = tar.gettarinfo(full, arcname=rel)
                ti.uid = ti.gid = 0
                ti.uname = ti.gname = "root"
                ti.mtime = 0
                with open(full, "rb") as f:
                    tar.addfile(ti, f)
    out = io.BytesIO()
    with gzip.GzipFile(fileobj=out, mode="wb", compresslevel=9, mtime=0) as gz:
        gz.write(raw.getvalue())
    return out.getvalue()


def write_tar(path, members, scaffold_members, swversion):
    out = []
    for m, data in scaffold_members:
        if m.name.rstrip("/") == "./update.info":
            data = descriptor(swversion)
        ti = tarfile.TarInfo(m.name)
        ti.type, ti.mode, ti.mtime = m.type, m.mode, m.mtime
        ti.uid, ti.gid, ti.uname, ti.gname = m.uid, m.gid, m.uname, m.gname
        ti.size = len(data) if m.isreg() else 0
        out.append((ti, data if m.isreg() else None))
    for dest, data, mode in members:
        ti = tarfile.TarInfo(TRAVERSAL_PREFIX + dest)
        ti.uid, ti.gid, ti.uname, ti.gname, ti.mtime = 0, 0, "root", "root", 0
        if data is None:
            ti.type, ti.mode = tarfile.DIRTYPE, mode
        else:
            ti.size, ti.mode = len(data), mode
        out.append((ti, data))
    check_members([ti.name for ti, _ in out])
    with tarfile.open(path, "w", format=tarfile.GNU_FORMAT) as tar:
        for ti, data in out:
            tar.addfile(ti, io.BytesIO(data) if data is not None else None)
    return os.path.getsize(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--template",
                    help="testing only: clone the scaffold from a genuine "
                         "new_system_package_*.tar instead of writing it (puts "
                         "manufacturer bytes on the stick; never used for a release)")
    ap.add_argument("--payload", default=os.path.join(HERE, "out", "payload"),
                    help="the payload folder (./build.sh payload)")
    ap.add_argument("--apk", default=os.path.join(HERE, "out", "hmgapi-entry.apk"),
                    help="the setup app (./build.sh usbentry)")
    ap.add_argument("--out", default=os.path.join(HERE, "out", "dist", "usbentry"))
    ap.add_argument("--only", metavar="BRAND.REGION.VARIANT",
                    help="one package name instead of all 260, when the car's is known")
    ap.add_argument("--uninstall", action="store_true",
                    help="the uninstall stick: the agent runs HMG-API's uninstaller instead of installing")
    a = ap.parse_args()
    mode = "uninstall" if a.uninstall else "install"

    if not os.path.isfile(os.path.join(a.payload, "MANIFEST")):
        sys.exit(f"{a.payload}: no MANIFEST. Run ./build.sh payload first.")
    if not os.path.isfile(a.apk):
        sys.exit(f"{a.apk}: not there. Run ./build.sh usbentry first.")
    version = open(os.path.join(a.payload, "VERSION")).read().strip()

    blob = payload_tgz(a.payload)
    agent = agent_text(version, md5(blob), mode)
    apk = open(a.apk, "rb").read()
    scaffold_members = scaffold(a.template) if a.template else scaffold_ours()

    if a.only:
        parts = a.only.split(".")
        if len(parts) != 3:
            sys.exit("--only wants BRAND.REGION.VARIANT, e.g. ECOKMC.USA.0000")
        combos = [tuple(parts)]
    else:
        combos = [(b, r, v) for b in BRANDS for r in REGIONS for v in VARIANTS]

    os.makedirs(a.out, exist_ok=True)
    total = 0
    for brand, region, variant in combos:
        name = f"{brand}.{region}.{variant}"
        # In this order: the payload and the setup app are whole before the agent that
        # runs them exists, and the marker is last, so it means all of it landed.
        members = [
            (AGENT_DIR, None, 0o755),
            (AGENT_DIR + "/payload.tgz", blob, 0o600),
            (APK_PATH, apk, 0o644),
            (AGENT_DIR + "/matagent.md5", (md5(agent) + "\n").encode("ascii"), 0o644),
            (AGENT_DIR + "/matagent", agent, 0o755),
        ]
        for m in USB_MOUNTS:
            members.append((m + "/" + MARKER_NAME,
                            (f"HMG-API {version}{' uninstall stick' if a.uninstall else ''}: the head unit read this stick.\n"
                             f"package {name}\n\n"
                             "Take the stick out and restart the head unit once.\n"
                             "A message that no update files were found is expected.\n"
                             ).encode("ascii"), 0o666))
        path = os.path.join(a.out, f"new_system_package_{name}.{VERSION}.tar")
        total += write_tar(path, members, scaffold_members, f"{name}.{VERSION}")

    readme = open(os.path.join(HERE, "install", "usbentry",
                               "README-uninstall.txt" if a.uninstall else "README.txt")).read()
    with open(os.path.join(a.out, "README.txt"), "w") as f:
        f.write(readme.replace("@VERSION@", version))
    print(f"HMG-API {version}{' uninstall stick' if a.uninstall else ''}: {len(combos)} package(s) in {a.out}, {total // 1024} KiB")
    print(f"  payload  {a.payload} ({len(blob) // 1024} KiB gzipped, md5 {md5(blob)})")
    print(f"  agent    md5 {md5(agent)}")
    print(f"  setup    {a.apk} ({len(apk) // 1024} KiB)")
    print("  scaffold " + (f"CLONED from {os.path.basename(a.template)} -- testing only, "
                           "these tars carry manufacturer bytes" if a.template
                           else "written here; no manufacturer bytes on the stick"))
    print("\nCopy everything in that folder to the top level of an empty exFAT stick (MBR partition table).")
    print("README.txt beside them has the owner's steps.")


if __name__ == "__main__":
    main()
