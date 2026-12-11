#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
# SPDX-License-Identifier: AGPL-3.0-or-later

"""License headers (SPDX, the REUSE layout): who wrote each file, from git, and its licence.

  license-headers.py --check         every tracked file has a licence: a header with the right
                                     SPDX-License-Identifier, or REUSE.toml covers it (CI, PRs)
  license-headers.py --stale         headers whose contributor lines no longer match git (release)
  license-headers.py --fix [path...] write the headers (all files, or the ones named)
  license-headers.py --show path...  print the header a file would get

A contributor is anyone (by GitHub username, linked) with 5 or more lines in the
file as it is now (git blame: lines since removed or rewritten don't count), merges' own
lines left out (in a file too small for anyone to reach that, whoever has the most lines). Never an AI: an AI's commit
counts for the person it shows as committing it, else for whoever opened the pull request that
brought it in (ASSISTED, offline). Bots are skipped. Lines in EXTRA are for code taken from another project (NOTICE.md).
"""

import fnmatch
import os
import re
import subprocess
import sys
import time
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
    "core/hmgapid/hmgapid.c": ["xwtk (NEMESIS) <https://github.com/xwtk>"],
}

# Who gets the credit for a commit: never an AI. The person it shows: its author, or, when the
# author is an AI, its committer, if that's a person (not an AI, and not GitHub's own web-flow
# identity, which commits what's merged in the browser). When both are AIs: the person whose
# pull request brought it in, asked of GitHub; ASSISTED is the answer when GitHub can't be
# asked (offline). Bots get no credit.
# commit (prefix) -> handle, for commits whose author and committer are both an AI assistant
ASSISTED = {
    "cfa79a0c": "DeFlight", "00e3dde0": "DeFlight", "e121f981": "DeFlight", "1251d062": "DeFlight",
    "449fbbd0": "VysseCodes", "b7f209b2": "VysseCodes", "27edf0d8": "VysseCodes",
    "5eb69465": "VysseCodes", "cf956dd6": "VysseCodes", "0a016025": "VysseCodes",
    "39940e2d": "VysseCodes", "d0c4d7b3": "VysseCodes", "caddde2f": "VysseCodes",
    "6554d51e": "VysseCodes", "406e1ac6": "VysseCodes", "6ba3e2a7": "VysseCodes",
}
ASSISTANT_EMAILS = {"noreply@anthropic.com"}
NOT_A_PERSON = ASSISTANT_EMAILS | {"noreply@github.com"}   # GitHub's web-flow committer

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


REPO = os.environ.get("HMGAPI_GITHUB_REPO", "Open-HMG/HMG-API")
UNRESOLVED = "HMG-API contributors"   # an author GitHub couldn't name (offline, no gh): no link
NOREPLY = re.compile(r"^(?:\d+\+)?([A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)@users\.noreply\.github\.com$")
_LOGINS = {}


def github_login(sha, email):
    """The GitHub account behind a commit's author email: named by a noreply address itself,
    else asked of GitHub (the account that made the commit, `gh api`), once per email. No
    email is kept anywhere. None when GitHub can't say (offline, no gh, an unlinked email).
    HMGAPI_GITHUB_LOGINS (a file of "email login" lines) answers instead, for the tests;
    HMGAPI_GITHUB_OFFLINE=1 never asks."""
    if email in _LOGINS:
        return _LOGINS[email]
    login = None
    table = os.environ.get("HMGAPI_GITHUB_LOGINS")
    if table:
        with open(table, encoding="utf-8") as f:
            for l in f:
                e, _, who = l.strip().partition(" ")
                if e == email and who:
                    login = who.strip()
    if login is None:
        m = NOREPLY.match(email)
        if m:
            login = m.group(1)
    if login is None and os.environ.get("HMGAPI_GITHUB_OFFLINE") != "1":
        try:
            login = subprocess.run(["gh", "api", f"repos/{REPO}/commits/{sha}", "--jq", ".author.login // empty"],
                                   check=True, capture_output=True, text=True).stdout.strip() or None
        except (OSError, subprocess.CalledProcessError):
            login = None
    if login is None:
        print(f"note: no GitHub account found for the author of {sha[:8]}: their lines count for "
              f"\"{UNRESOLVED}\" (run with gh logged in to name them)", file=sys.stderr)
    _LOGINS[email] = login
    return login


_PR_AUTHORS = {}


def pr_author(sha):
    """The GitHub username of whoever opened the pull request that brought this commit in, asked
    of GitHub (once per commit); ASSISTED when GitHub can't be asked."""
    if sha not in _PR_AUTHORS:
        who = None
        if os.environ.get("HMGAPI_GITHUB_OFFLINE") != "1":
            try:
                who = subprocess.run(["gh", "api", f"repos/{REPO}/commits/{sha}/pulls", "--jq", ".[0].user.login // empty"],
                                     check=True, capture_output=True, text=True).stdout.strip() or None
            except (OSError, subprocess.CalledProcessError):
                who = None
        if who is None:
            who = next((h for c, h in ASSISTED.items() if sha.startswith(c)), None)
        _PR_AUTHORS[sha] = who
    return _PR_AUTHORS[sha]


def handle(sha, name, email, committer=None, committer_email=None):
    """Who a commit counts for (never an AI; see ASSISTED above): its author's GitHub username;
    for an AI's commit, its committer if that's a person, else the PR's author; None for a bot."""
    if "[bot]" in name:
        return None
    if email not in ASSISTANT_EMAILS:
        return github_login(sha, email) or UNRESOLVED
    if committer_email and committer_email not in NOT_A_PERSON and "[bot]" not in (committer or ""):
        return github_login(sha, committer_email) or UNRESOLVED
    who = pr_author(sha)
    if who is None:
        print(f"note: {sha[:8]} was made by an AI assistant and GitHub can't say whose pull request "
              f"brought it in: it counts for no one (add it to ASSISTED)", file=sys.stderr)
    return who


_MERGES = None


def merge_commits():
    """Every merge commit's sha, once per run: their own lines (conflict resolutions) count for no one."""
    global _MERGES
    if _MERGES is None:
        try:
            _MERGES = set(git("rev-list", "--merges", "HEAD").split())
        except subprocess.CalledProcessError:   # no commits yet
            _MERGES = set()
    return _MERGES


def contributors(path):
    """[(handle, first year, last year)], in order of first contribution.

    Counted from the lines that are in the file now (git blame), by GitHub username: copyright
    follows what's still there, so lines someone removed, or that were since rewritten, earn
    nothing. Lines moved within the file keep their author (-M); whitespace-only changes don't
    count (-w). Not -C: across files it credits imports, @Override and other boilerplate to
    whoever wrote similar lines elsewhere, which isn't authorship.
    Blank lines and the SPDX header lines count for no one, nor do merges' own lines."""
    try:
        out = git("blame", "--line-porcelain", "-w", "-M", "HEAD", "--", path)
    except subprocess.CalledProcessError:   # not committed yet
        return []
    lines, years, first = {}, {}, {}
    merges = merge_commits()
    sha = name = email = cname = cemail = None
    when = 0
    for l in out.splitlines():
        if l.startswith("\t"):   # the line itself, after its commit's details
            text = l[1:]
            if not text.strip() or COPYRIGHT in text or LICENSE_ID in text:
                continue
            if sha in merges or set(sha) == {"0"}:
                continue
            who = handle(sha, name, email, cname, cemail)
            if who:
                lines[who] = lines.get(who, 0) + 1
                year = time.gmtime(when).tm_year
                years.setdefault(who, set()).add(year)
                first[who] = min(first.get(who, when), when)
            continue
        key, _, value = l.partition(" ")
        if len(key) == 40 and all(c in "0123456789abcdef" for c in key):
            sha = key
        elif key == "author":
            name = value
        elif key == "author-mail":
            email = value.strip("<>")
        elif key == "committer":
            cname = value
        elif key == "committer-mail":
            cemail = value.strip("<>")
        elif key == "author-time":
            when = int(value)
    keep = [h for h in years if lines.get(h, 0) >= MIN_LINES]
    if not keep and lines:   # a file too small for anyone to reach the minimum: its main author
        keep = [max(lines, key=lines.get)]
    keep.sort(key=lambda h: first[h])
    return [(h, min(years[h]), max(years[h])) for h in keep]


def header_lines(path):
    c = comment_of(path)
    people = contributors(path)
    held = [(f"{y0}-{y1} " if y0 != y1 else f"{y0} ") + (h if h == UNRESOLVED else f"{h} <https://github.com/{h}>")
            for h, y0, y1 in people]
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
