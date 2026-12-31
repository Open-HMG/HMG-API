#!/bin/sh
# tools/mkstick.py: the stick image and the .7z. The image is read back here by the exFAT
# format's own rules, sharing no code with what wrote it, and by fsck.exfat where that's installed.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
# a stick in small: 260 packages with one payload, a folder in a folder, an empty file, sizes around a cluster
python3 - "$T/s" <<'PY'
import os, random, sys
s = sys.argv[1]; r = random.Random(1)
os.makedirs(s + "/HMGAPI/updates")
blob = r.randbytes(200000)
for i in range(260):
    with open(s + "/new_system_package_BRAND%03d.USA.0000.V099.999.999999.tar" % i, "wb") as f:
        f.write((b"SWVERSION - %d\n" % i).ljust(512, b"\0") + blob)
for name, n in (("README.txt", 5), ("empty", 0), ("HMGAPI/updates/one", 32768), ("HMGAPI/updates/more", 32769), ("123456789012345", 1), ("1234567890123456", 1)):
    with open(s + "/" + name, "wb") as f: f.write(r.randbytes(n))
PY
cat > "$T/read.py" <<'PY'
"""an exFAT image's files, out into a folder; stops at anything that isn't as the format has it"""
import os, struct, sys
d = open(sys.argv[1], "rb").read(); out = sys.argv[2]
assert d[510:512] == b"\x55\xaa", "MBR signature"
typ, start, n = d[450], *struct.unpack_from("<II", d, 454)
assert typ == 7 and d[462:510] == bytes(48), "one partition, type 7"
assert (start + n) * 512 == len(d), "the partition ends where the image does"
v = d[start * 512:]
assert v[3:11] == b"EXFAT   " and v[11:64] == bytes(53), "boot sector"
off, vol, fat, fatn, heap, count, root = struct.unpack_from("<QQIIIII", v, 64)
assert (off, vol) == (start, n) and v[:6144] == v[6144:12288], "offsets, the backup boot region"
c = 0
for i, x in enumerate(v[:11 * 512]):
    if i not in (106, 107, 112): c = ((c << 31 | c >> 1) + x) & 0xffffffff
assert v[11 * 512:12 * 512] == struct.pack("<I", c) * 128, "boot checksum"
cs = 512 << v[109]
assert (heap * 512 + count * cs) == len(v) and fatn * 512 >= (count + 2) * 4, "the cluster heap fits"
F = struct.unpack_from("<%dI" % (count + 2), v, fat * 512)
at = lambda c: heap * 512 + (c - 2) * cs
seen = set()
def data(c, size, whole):
    got = b""; k = (size + cs - 1) // cs if size is not None else None
    while c != 0xffffffff and (k is None or k > 0):
        assert 2 <= c < count + 2 and c not in seen, "cluster %d: outside, or used twice" % c
        seen.add(c); got += v[at(c):at(c) + cs]
        c = c + 1 if whole else F[c]
        if k is not None: k -= 1
    return got if size is None else got[:size]
bitmap = None
def folder(b, path):
    global bitmap
    os.makedirs(path, exist_ok=True); i = 0
    while b[i]:
        t = b[i]
        if t == 0x81: bitmap = data(*struct.unpack_from("<IQ", b, i + 20), False); i += 32
        elif t == 0x82:
            u = data(*struct.unpack_from("<IQ", b, i + 20), False); c = 0
            for x in u: c = ((c << 31 | c >> 1) + x) & 0xffffffff
            assert c == struct.unpack_from("<I", b, i + 4)[0], "up-case checksum"; i += 32
        elif t == 0x83: assert b[i + 2:i + 2 + 2 * b[i + 1]].decode("utf-16le") == "HMGAPI"; i += 32
        else:
            assert t == 0x85, "entry %#x" % t
            k = b[i + 1] + 1; e = b[i:i + 32 * k]; c = 0
            for j, x in enumerate(e):
                if j not in (2, 3): c = ((c << 15 | c >> 1) + x) & 0xffff
            assert c == struct.unpack_from("<H", e, 2)[0], "entry checksum"
            fl, ln, h, valid, first, size = struct.unpack_from("<BxBH2xQ4xIQ", e, 33)
            name = b"".join(e[32 * j + 2:32 * j + 32] for j in range(2, k))[:2 * ln].decode("utf-16le")
            c = 0
            for x in name.upper().encode("utf-16le"): c = ((c << 15 | c >> 1) + x) & 0xffff
            assert c == h and valid == size, name + ": name hash, length"
            body = data(first, size, fl & 2) if size else b""
            p = os.path.join(path, name)
            if e[4] & 0x10: folder(body, p)
            else: open(p, "wb").write(body)
            i += 32 * k
folder(data(root, None, False), out)
used = {i + 2 for i in range(count) if bitmap[i >> 3] >> (i & 7) & 1}
assert used == seen, "the bitmap is what's used"
print("free", (count - len(used)) * cs >> 20)
PY
Z=$(command -v 7zz || command -v 7z)
# two <folder> <name>: both downloads, or the image alone where there's no 7-Zip
two() { if [ -n "$Z" ]; then python3 tools/mkstick.py "$1" --image "$T/$2.img.xz" --files "$T/$2.7z"; else python3 tools/mkstick.py "$1" --image "$T/$2.img.xz"; fi; }
two "$T/s" a > "$T/log" || { cat "$T/log"; echo "FAIL  mkstick.py runs"; exit 1; }
python3 -c 'import lzma,shutil,sys; shutil.copyfileobj(lzma.open(sys.argv[1]), open(sys.argv[2], "wb"))' "$T/a.img.xz" "$T/a.img"
check "the image reads back by the format's rules, with 32 MiB free" "free 32" "$(python3 "$T/read.py" "$T/a.img" "$T/o" 2>&1 | tail -1)"
check "... every file byte for byte" "" "$(diff -r "$T/s" "$T/o" 2>&1)"
if command -v fsck.exfat >/dev/null; then
    dd if="$T/a.img" of="$T/p.img" bs=1048576 skip=1 2>/dev/null
    fsck.exfat -n "$T/p.img" > "$T/fsck" 2>&1; check "fsck.exfat: clean" 0 $?
else echo "skip  fsck.exfat isn't installed (exfatprogs)"; fi
if [ -n "$Z" ]; then
    "$Z" x -bd -bso0 -o"$T/t" "$T/a.7z"
    check "the .7z has every file, at its top level" "" "$(diff -r "$T/s" "$T/t" 2>&1)"
else echo "skip  the .7z: no 7zz or 7z here"; fi
# the point of it: 260 copies of one payload cost about as much as one (200 KB here, 52 MB as copies)
for f in a.img.xz a.7z; do
    [ -f "$T/$f" ] || continue
    check "$f: the 260 payloads packed as one" yes "$([ "$(wc -c < "$T/$f")" -lt 600000 ] && echo yes || wc -c < "$T/$f")"
done
cp -r "$T/s" "$T/s2"; touch "$T/s2/README.txt"; chmod 600 "$T/s2/README.txt"
two "$T/s2" b >/dev/null
check "the same files give the same downloads" yes "$(cmp -s "$T/a.img.xz" "$T/b.img.xz" && { [ -z "$Z" ] || cmp -s "$T/a.7z" "$T/b.7z"; } && echo yes)"
sig() { python3 -c 'import lzma,sys; print(lzma.open(sys.argv[1]).read(444)[440:].hex())' "$1"; }
echo x > "$T/s2/README.txt"; python3 tools/mkstick.py "$T/s2" --image "$T/b.img.xz" >/dev/null
check "other files: another disk signature (Windows takes two alike for one disk)" yes "$([ "$(sig "$T/a.img.xz")" != "$(sig "$T/b.img.xz")" ] && echo yes)"
mkdir "$T/bad"; : > "$T/bad/a:b"
python3 tools/mkstick.py "$T/bad" --image "$T/c.img.xz" >/dev/null 2>&1; check "a name exFAT can't have: refused" 1 $?
mkdir "$T/none"
python3 tools/mkstick.py "$T/none" --image "$T/c.img.xz" >/dev/null 2>&1; check "an empty folder: refused" "1 no" "$? $([ -e "$T/c.img.xz" ] && echo yes || echo no)"
exit $fail
