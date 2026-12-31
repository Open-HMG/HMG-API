#!/usr/bin/env python3
"""A stick's folder as the two small downloads a release has for it (tools/mkinstallers.sh).

    tools/mkstick.py <folder> [--image out.img.xz] [--tar out.tar.xz] [--free MiB]

--image: the whole stick, ready to write with Rufus, balenaEtcher or USBImager: an MBR partition
table and one exFAT partition with the folder's files, which is what the head unit reads. The
owner formats nothing, copies nothing, and nothing older is left on the stick.
--tar: the same files to copy by hand.

Why .xz and not .zip: a USB-entry stick is 260 packages with the same payload in each
(tools/mkusbentry.py). Zip packs each file on its own, so 260 copies stay 260 copies (about
390 MB). xz looks back over the last DICT bytes, further than one package, so every copy after
the first costs next to nothing (about 2 MB).

No root, no mount and nothing but Python, and the same folder gives the same bytes. A file name
ending in .img or .tar instead writes it uncompressed.
"""
import argparse
import hashlib
import io
import lzma
import os
import shutil
import struct
import sys
import tarfile
import tempfile

SEC, SPC = 512, 64          # 32 KiB clusters
CLU = SEC * SPC
PART = 2048                 # the partition starts at 1 MiB
FAT_AT = 128                # sectors into the partition, after the two boot regions
EOC = 0xFFFFFFFF
LABEL = "HMGAPI"
MTIME = 1767225600          # 2026-01-01 00:00 UTC, as mkinstallers.sh's zipdir
STAMP = (2026 - 1980) << 25 | 1 << 21 | 1 << 16   # the same, as exFAT writes it
# further back than one package (about 1.7 MB) with room to grow. The fast match finder: as small
# as xz -6 on these files and five times quicker
DICT = 16 << 20
XZ = [{"id": lzma.FILTER_LZMA2, "preset": 6, "dict_size": DICT, "mf": lzma.MF_HC4,
       "mode": lzma.MODE_FAST, "nice_len": 273, "depth": 48}]


def clusters(size):
    return (size + CLU - 1) // CLU


def csum(data, bits, skip=()):
    """exFAT's rotate-and-add checksum, 16 or 32 bits"""
    c, mask, top = 0, (1 << bits) - 1, bits - 1
    for i, x in enumerate(data):
        if i not in skip:
            c = ((c << top | c >> 1) + x) & mask
    return c


def upcase():
    """the up-case table: every UTF-16 unit's capital, runs of unchanged ones packed (0xFFFF, count)"""
    m = []
    for c in range(0x10000):
        u = chr(c).upper() if not 0xD800 <= c < 0xE000 else chr(c)
        m.append(ord(u) if len(u) == 1 and ord(u) < 0x10000 else c)
    out, i = [], 0
    while i < 0x10000:
        j = i
        while j < 0x10000 and m[j] == j:
            j += 1
        if i >= 128 and j - i > 2:   # the first 128 are written out, as the format asks
            n = min(j - i, 0xFFFF)
            out += [0xFFFF, n]
            i += n
        else:
            out.append(m[i])
            i += 1
    return struct.pack("<%dH" % len(out), *out)


class Image:
    """The stick, laid out: every file and folder in one piece, bitmap first, free space last."""

    def __init__(self, folder, free):
        self.folder = folder
        self.up = upcase()
        need = self.need(folder) + clusters(len(self.up)) + clusters(free << 20)
        self.count = need + 1
        while self.count < need + clusters((self.count + 7) // 8):
            self.count += 1
        self.next = 2
        self.items = []          # (first cluster, bytes or a file's path)
        self.chains = []         # (first cluster, clusters): what's read through the FAT
        self.id = hashlib.sha256()
        self.bitmap_len = (self.count + 7) // 8
        self.bitmap_at = self.take(self.bitmap_len, chain=True)
        up_at = self.take(len(self.up), chain=True)
        self.items.append((up_at, self.up))
        root = struct.pack("<BB30s", 0x83, len(LABEL), LABEL.encode("utf-16le"))
        root += struct.pack("<BB18xIQ", 0x81, 0, self.bitmap_at, self.bitmap_len)
        root += struct.pack("<B3xI12xIQ", 0x82, csum(self.up, 32), up_at, len(self.up))
        root += self.entries(folder)
        self.root_at = self.take(len(root) + 32, chain=True)   # + 32: the entry that ends it
        self.items.append((self.root_at, root))
        self.used = self.next - 2
        # Windows takes two sticks with one signature for the same disk, so it's from what's on it
        self.serial = struct.unpack("<I", self.id.digest()[:4])[0] or 1

    @staticmethod
    def slots(name):
        """32-byte entries a name takes: the file's, its stream's, and 15 characters in each after"""
        return 2 + (len(name) + 14) // 15

    def need(self, folder, root=True):
        size, total = 32 + (96 if root else 0), 0
        for name in os.listdir(folder):
            full = os.path.join(folder, name)
            if not name.isascii() or len(name) > 255 or any(c in '<>:"/\\|?*' or c < " " for c in name):
                sys.exit(f"{full}: not a name for the stick")
            size += 32 * self.slots(name)
            total += self.need(full, False) if os.path.isdir(full) else clusters(os.path.getsize(full))
        return total + clusters(size)

    def take(self, size, chain=False):
        at, n = self.next, clusters(size)
        self.next += n
        if chain:
            self.chains.append((at, n))
        return at

    def entries(self, folder):
        out = b""
        for name in sorted(os.listdir(folder)):
            full = os.path.join(folder, name)
            if os.path.isdir(full):
                data, attr = self.entries(full), 0x10
                size = clusters(len(data) + 32) * CLU
                src = data
            else:
                src, attr, size = full, 0x20, os.path.getsize(full)
                self.id.update(f"{name} {size}\n".encode())
                with open(full, "rb") as f:
                    for part in iter(lambda: f.read(1 << 20), b""):
                        self.id.update(part)
            at = self.take(size) if size else 0
            if size:
                self.items.append((at, src))
            wide = name.encode("utf-16le")
            e = bytearray(struct.pack("<BBHH2xIIIBBBBB7x", 0x85, self.slots(name) - 1, 0, attr,
                                      STAMP, STAMP, STAMP, 0, 0, 0x80, 0x80, 0x80))   # 0x80: UTC
            # 3: allocated, in one piece (no FAT chain to follow), as Windows writes them
            e += struct.pack("<BBxBH2xQ4xIQ", 0xC0, 3 if size else 1, len(name),
                             csum(name.upper().encode("utf-16le"), 16), size, at, size)
            for i in range(0, len(wide), 30):
                e += struct.pack("<BB30s", 0xC1, 0, wide[i:i + 30])
            struct.pack_into("<H", e, 2, csum(e, 16, (2, 3)))
            out += bytes(e)
        return out

    def write(self, f):
        fat_len = ((self.count + 2) * 4 + SEC - 1) // SEC
        heap = (FAT_AT + fat_len + SPC - 1) // SPC * SPC
        volume = heap + self.count * SPC
        boot = bytearray(SEC)
        boot[0:11] = b"\xEB\x76\x90EXFAT   "
        struct.pack_into("<QQIIIIIIHHBBBBB", boot, 64, PART, volume, FAT_AT, fat_len, heap, self.count,
                         self.root_at, self.serial, 0x100, 0, 9, 6, 1, 0x80, 100 * self.used // self.count)
        boot[120:510] = b"\xF4" * 390
        boot[510:] = b"\x55\xAA"
        region = bytes(boot) + (bytes(508) + b"\0\0\x55\xAA") * 8 + bytes(SEC * 2)
        region += struct.pack("<I", csum(region, 32, (106, 107, 112))) * (SEC // 4)
        mbr = bytearray(SEC)
        struct.pack_into("<I", mbr, 440, self.serial)
        struct.pack_into("<B3sB3sII", mbr, 446, 0, b"\xFE\xFF\xFF", 7, b"\xFE\xFF\xFF", PART, volume)
        mbr[510:] = b"\x55\xAA"
        fat = [0xFFFFFFF8, EOC] + [0] * self.count
        for at, n in self.chains:
            for i in range(at, at + n):
                fat[i] = i + 1 if i < at + n - 1 else EOC
        bitmap = bytearray(self.bitmap_len)
        for i in range(self.used):
            bitmap[i >> 3] |= 1 << (i & 7)
        p = PART * SEC
        f.truncate(p + volume * SEC)
        f.write(mbr)
        f.seek(p)
        f.write(region * 2)      # and its backup
        f.seek(p + FAT_AT * SEC)
        f.write(struct.pack("<%dI" % len(fat), *fat))
        for at, src in [(self.bitmap_at, bytes(bitmap))] + self.items:
            f.seek(p + heap * SEC + (at - 2) * CLU)
            if isinstance(src, bytes):
                f.write(src)
            else:
                with open(src, "rb") as s:
                    shutil.copyfileobj(s, f, 1 << 20)


def write_tar(folder, f):
    names = []
    for root, dirs, files in os.walk(folder):
        names += [os.path.relpath(os.path.join(root, n), folder).replace(os.sep, "/") for n in files]
    with tarfile.open(fileobj=f, mode="w", format=tarfile.GNU_FORMAT) as t:
        for name in sorted(names):
            i = tarfile.TarInfo(name)
            i.size, i.mode, i.mtime = os.path.getsize(os.path.join(folder, name)), 0o644, MTIME
            with open(os.path.join(folder, name), "rb") as s:
                t.addfile(i, s)


def digest(f):
    h = hashlib.sha256()
    for part in iter(lambda: f.read(1 << 20), b""):
        h.update(part)
    return h.hexdigest()


def save(out, write):
    """write(<file>) into <out>, compressed when it ends in .xz, and read back before it counts"""
    d = os.path.dirname(os.path.abspath(out))
    os.makedirs(d, exist_ok=True)
    with tempfile.TemporaryFile(dir=d) as raw:
        write(raw)
        size = raw.seek(0, io.SEEK_END)
        raw.seek(0)
        with (lzma.open(out, "wb", filters=XZ, check=lzma.CHECK_CRC64) if out.endswith(".xz") else open(out, "wb")) as f:
            shutil.copyfileobj(raw, f, 1 << 20)
        raw.seek(0)
        with (lzma.open(out) if out.endswith(".xz") else open(out, "rb")) as f:
            if digest(f) != digest(raw):
                os.remove(out)
                sys.exit(f"{out}: doesn't read back as it was written")
    print(f"{out}: {os.path.getsize(out) // 1024} KiB, {size // 1024} KiB unpacked")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder")
    ap.add_argument("--image", metavar="OUT.img.xz")
    ap.add_argument("--tar", metavar="OUT.tar.xz")
    ap.add_argument("--free", type=int, default=32, metavar="MiB",
                    help="room left in the image, for the ready file, the log and the recovery copy (32)")
    a = ap.parse_args()
    if not os.path.isdir(a.folder) or not os.listdir(a.folder):
        sys.exit(f"{a.folder}: not a folder with files in it")
    if not (a.image or a.tar):
        ap.error("--image, --tar or both")
    if a.image:
        save(a.image, Image(a.folder, a.free).write)
    if a.tar:
        save(a.tar, lambda f: write_tar(a.folder, f))


if __name__ == "__main__":
    main()
