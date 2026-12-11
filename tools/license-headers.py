#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VysseCodes
# SPDX-License-Identifier: AGPL-3.0-or-later

"""License headers (SPDX, the REUSE layout): who wrote each file, from git, and its licence.

  license-headers.py --check         every tracked file has a licence: a header with the right
                                     SPDX-License-Identifier, or REUSE.toml covers it (CI, PRs)
  license-headers.py --stale         headers whose contributor lines no longer match git (release)
  license-headers.py --fix [path...] write the headers (all files, or the ones named)
  license-headers.py --show path...  print the header a file would get

A contributor is anyone (through .mailmap, so a GitHub handle) with 5 or more lines added or
removed in that file over its history (git log --follow), merges left out (in a file too
small for anyone to reach that, whoever changed the most lines). Bots are skipped;
commits an AI assistant authored count for the person whose pull request brought them in
(ASSISTED). Lines in EXTRA are for code taken from another project (NOTICE.md).
"""

import fnmatch
import os
import re
import subprocess
import sys
try:
    import tomllib   # Python 3.11+
except ImportError:   # older Pythons (a Mac's system python3 is 3.9): tomli, else read_reuse_toml below
    try:
        import tomli as tomllib
    except ImportError:
        tomllib = None

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MIN_LINES = 5
# split so that REUSE tools reading this file don't take these for its own header
COPYRIGHT = "SPDX-" "FileCopyrightText:"
LICENSE_ID = "SPDX-" "License-Identifier:"
MOD_EXCEPTION = "AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception"

# First match wins (a path, or a folder ending in /). Everything else: AGPL-3.0-or-later.
LICENSES = [
    ("core/hmgapid/hmgapid.c", "AGPL-3.0-only"),   # from NEMESIS (AGPL 3.0, no "or later")
    ("core/client/", "MPL-2.0"),                    # bundled in mods' apps
    ("tools/sdk/", "MPL-2.0"),
    ("mods/examples/", "MPL-2.0"),                  # meant to be copied into mods
    ("install/nemesis/mod/", "MPL-2.0"),            # template inside every mod's NEMESIS package
    (".github/workflows/mod.yml", "MPL-2.0"),       # mod repos' CI
    ("core/runtime/", MOD_EXCEPTION),               # the mod API mods build against
    ("core/loader/", MOD_EXCEPTION),                # loads mods into the same process
]
DEFAULT_LICENSE = "AGPL-3.0-or-later"

EXTRA = {
    "core/hmgapid/hmgapid.c": ["xwtk (NEMESIS)"],
}

# commit (prefix) -> handle, for commits authored by an AI assistant
ASSISTED = {
    "cfa79a0c": "DeFlight", "00e3dde0": "DeFlight", "e121f981": "DeFlight", "1251d062": "DeFlight",
    "449fbbd0": "VysseCodes", "b7f209b2": "VysseCodes", "27edf0d8": "VysseCodes",
    "5eb69465": "VysseCodes", "cf956dd6": "VysseCodes", "0a016025": "VysseCodes",
    "39940e2d": "VysseCodes", "d0c4d7b3": "VysseCodes", "caddde2f": "VysseCodes",
    "6554d51e": "VysseCodes", "406e1ac6": "VysseCodes", "6ba3e2a7": "VysseCodes",
}
ASSISTANT_EMAILS = {"noreply@anthropic.com"}

COMMENT = {".java": "//", ".c": "//", ".h": "//", ".sh": "#", ".py": "#"}
FALLBACK = "HMG-API contributors"   # a file with no qualifying commit yet (new, not committed)


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], check=True, capture_output=True,
                          text=True).stdout


def tracked():
    return [p for p in git("ls-files", "-z").split("\0") if p and os.path.isfile(os.path.join(ROOT, p))]


def license_of(path):
    for prefix, lic in LICENSES:
        if path == prefix or (prefix.endswith("/") and path.startswith(prefix)):
            return lic
    return DEFAULT_LICENSE


def comment_of(path):
    """The comment marker for a file that carries its own header, else None (REUSE.toml)."""
    ext = os.path.splitext(path)[1]
    if ext in COMMENT:
        return COMMENT[ext]
    if path.startswith(".github/workflows/") and ext == ".yml":
        return "#"
    if not ext:
        try:
            with open(os.path.join(ROOT, path), "rb") as f:
                if f.readline().startswith(b"#!"):
                    return "#"
        except OSError:
            pass
    return None


def read_reuse_toml(text):
    """The subset of TOML that REUSE.toml uses here, for a Python with no tomllib or tomli:
    whole-line comments, [[annotations]] tables, and keys whose values are strings or lists
    of strings (a list may span lines)."""
    data, target, pending = {}, None, None
    strings = re.compile(r'"((?:[^"\\]|\\.)*)"')
    for raw in text.splitlines():
        line = raw.strip()
        if pending is not None:   # a list that started on an earlier line
            key, buf = pending
            buf += " " + line
            if "]" in line:
                (target if target is not None else data)[key] = strings.findall(buf[buf.index("[") + 1:buf.rindex("]")])
                pending = None
            else:
                pending = (key, buf)
            continue
        if not line or line.startswith("#"):
            continue
        if line == "[[annotations]]":
            target = {}
            data.setdefault("annotations", []).append(target)
            continue
        key, _, value = line.partition("=")
        key, value = key.strip(), value.strip()
        into = target if target is not None else data
        if value.startswith("[") and "]" not in value:
            pending = (key, value)
        elif value.startswith("["):
            into[key] = strings.findall(value[1:value.rindex("]")])
        elif value.startswith('"'):
            into[key] = value[1:value.rindex('"')]
        else:
            into[key] = int(value) if value.isdigit() else value
    return data


def reuse_patterns():
    path = os.path.join(ROOT, "REUSE.toml")
    if tomllib is not None:
        with open(path, "rb") as f:
            data = tomllib.load(f)
    else:
        with open(path, encoding="utf-8") as f:
            data = read_reuse_toml(f.read())
    out = []
    for a in data.get("annotations", []):
        paths = a["path"] if isinstance(a["path"], list) else [a["path"]]
        out += [(p, a["SPDX-License-Identifier"]) for p in paths]
    return out


def reuse_match(path, patterns):
    """REUSE.toml globbing: * stays in one folder, ** crosses folders. Last match wins."""
    hit = None
    for pat, lic in patterns:
        rx = re.escape(pat).replace(r"\*\*", "\0").replace(r"\*", "[^/]*").replace("\0", ".*")
        if re.fullmatch(rx, path):
            hit = lic
    return hit


def handle(sha, name, email):
    """Who a commit counts for: the .mailmap name, the PR's author for an assistant's commit,
    None for a bot."""
    if email in ASSISTANT_EMAILS:
        who = next((h for c, h in ASSISTED.items() if sha.startswith(c)), None)
        if who is None:
            print(f"note: {sha[:8]} (AI assistant) has no ASSISTED entry, skipped", file=sys.stderr)
        return who
    return None if "[bot]" in name else name


def contributors(path):
    """[(handle, first year, last year)], in order of first contribution."""
    out = git("log", "--follow", "--no-merges", "-p", "--no-color", "--no-ext-diff", "-U0",
              "--date=format:%Y", "--format=%x01%H\t%aN\t%aE\t%ad", "--", path)
    lines, years, first = {}, {}, {}
    # newest first; per commit, the lines it added or removed, leaving out blank lines and the
    # SPDX header lines themselves (so the commits that write headers count for no one)
    for i, commit in enumerate(out.split("\x01")[1:]):
        meta, _, diff = commit.partition("\n")
        sha, name, email, year = meta.split("\t")
        n = sum(1 for l in diff.splitlines()
                if l[:1] in "+-" and l[:3] not in ("+++", "---") and l[1:].strip()
                and COPYRIGHT not in l and LICENSE_ID not in l)
        who = handle(sha, name, email) if n else None
        if who:
            lines[who] = lines.get(who, 0) + n
            years.setdefault(who, set()).add(int(year))
            first[who] = -i   # the last one seen is the earliest
    keep = [h for h in years if lines.get(h, 0) >= MIN_LINES]
    if not keep and lines:   # a file too small for anyone to reach the minimum: its main author
        keep = [max(lines, key=lines.get)]
    keep.sort(key=lambda h: first[h])
    return [(h, min(years[h]), max(years[h])) for h in keep]


def header_lines(path):
    c = comment_of(path)
    people = contributors(path)
    held = [f"{y0}-{y1} {h}" if y0 != y1 else f"{y0} {h}" for h, y0, y1 in people]
    if not people:
        held = [FALLBACK]
    held += EXTRA.get(path, [])
    return [f"{c} {COPYRIGHT} {x}" for x in held] + [f"{c} {LICENSE_ID} {license_of(path)}"]


def split(text, c):
    """(shebang, current SPDX header lines, the rest)."""
    lines = text.split("\n")
    shebang = []
    if lines and lines[0].startswith("#!"):
        shebang, lines = lines[:1], lines[1:]
    n = 0
    while n < len(lines) and lines[n].startswith(f"{c} SPDX-"):
        n += 1
    head, rest = lines[:n], lines[n:]
    if head and rest and rest[0] == "":
        rest = rest[1:]
    return shebang, head, rest


def fix(path):
    c = comment_of(path)
    full = os.path.join(ROOT, path)
    with open(full, encoding="utf-8", newline="") as f:
        text = f.read()
    shebang, _, rest = split(text, c)
    new = "\n".join(shebang + header_lines(path) + [""] + rest)
    if new != text:
        with open(full, "w", encoding="utf-8", newline="") as f:
            f.write(new)
        return True
    return False


def current_header(path):
    with open(os.path.join(ROOT, path), encoding="utf-8", newline="") as f:
        return split(f.read(), comment_of(path))[1]


def check():
    patterns = reuse_patterns()
    bad, used = [], set()
    for p in tracked():
        if p.startswith("LICENSES/") or p in ("LICENSE", "REUSE.toml"):
            continue
        c = comment_of(p)
        if c is None:
            lic = reuse_match(p, patterns)
            if lic is None:
                bad.append(f"{p}: no header and REUSE.toml doesn't cover it")
            else:
                used.update(re.findall(r"[A-Za-z0-9.+-]+", lic.replace(" WITH ", " ")))
            continue
        head = current_header(p)
        want = license_of(p)
        ids = [l.split(LICENSE_ID, 1)[1].strip() for l in head if LICENSE_ID in l]
        if not any(COPYRIGHT in l for l in head) or not ids:
            bad.append(f"{p}: no license header (tools/license-headers.py --fix {p})")
        elif ids != [want]:
            bad.append(f"{p}: licence {', '.join(ids)}, expected {want}")
        used.add(want)
    have = {os.path.splitext(f)[0] for f in os.listdir(os.path.join(ROOT, "LICENSES"))}
    need = set()
    for lic in used:
        need.update(x for x in lic.split() if x not in ("WITH", "AND", "OR"))
    for lic in sorted(need - have):
        bad.append(f"LICENSES/{lic}.txt is missing")
    for b in bad:
        print(b)
    print(f"license check: {'FAIL, ' + str(len(bad)) + ' problem(s)' if bad else 'ok'}")
    return 1 if bad else 0


def stale():
    out = [p for p in tracked() if comment_of(p) and current_header(p) != header_lines(p)]
    for p in out:
        print(p)
    print(f"{len(out)} header(s) out of date (tools/license-headers.py --fix, then commit)"
          if out else "headers up to date")
    return 1 if out else 0


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0 if argv else 2
    mode, paths = argv[0], [os.path.relpath(os.path.abspath(p), ROOT) for p in argv[1:]]
    if mode == "--check":
        return check()
    if mode == "--stale":
        return stale()
    if mode == "--show":
        for p in paths:
            print(f"== {p}\n" + "\n".join(header_lines(p)))
        return 0
    if mode == "--fix":
        files = paths or [p for p in tracked() if comment_of(p)]
        n = sum(fix(p) for p in files if comment_of(p))
        print(f"{n} file(s) updated")
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
