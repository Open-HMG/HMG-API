#!/bin/sh
# SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
# SPDX-License-Identifier: AGPL-3.0-or-later

# tools/changelog.py: show, release and check, on a throwaway git repo.
cd "$(dirname "$0")/.."
TOOL=$PWD/tools/changelog.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() {  # name, expected, actual
    if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi
}
has() {  # name, expected substring, actual
    case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac
}
R=$T/repo
mkdir -p "$R/changelog.d"
g() { git -C "$R" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
cl() { HMGAPI_CHANGELOG_REPO=$R python3 "$TOOL" "$@" 2>&1; }
g init -q -b main
cat > "$R/CHANGELOG.md" <<'EOF'
# Changelog

## Unreleased

- **Old style.** Written into the file
  before entries had files.
- **Two paragraphs.** The first.

  The second, after a blank line.

## 1.0.0 (2026-01-01)

- First.
EOF
echo "# readme" > "$R/changelog.d/README.md"
g add -A && g commit -qm base

# a PR with an entry file
g switch -qc pr1
printf -- '- **First fragment.** Two\n  lines.\n' > "$R/changelog.d/one.md"
g add -A && g commit -qm one
out=$(cl check --base main); rc=$?
check "check: a PR with an entry file passes" 0 "$rc"
has "... and names it" "changelog.d/one.md" "$out"

# a PR that writes into CHANGELOG.md instead
g switch -qc pr2 main
awk '{ print } /^## Unreleased$/ { print ""; print "- **Edited in.** Not a file." }' "$R/CHANGELOG.md" > "$T/c" && cp "$T/c" "$R/CHANGELOG.md"
g add -A && g commit -qm two
out=$(cl check --base main); rc=$?
check "check: a new entry in CHANGELOG.md fails" 1 "$rc"
has "... saying where it goes" "Put each in a file of its own in changelog.d/" "$out"
has "... and that it has no file" "no changelog.d/ entry" "$out"
out=$(cl check --base main --skip); rc=$?
check "check: no-changelog doesn't excuse an entry in CHANGELOG.md" 1 "$rc"

# rewording an entry that's already there is fine (no new entry)
g switch -qc pr3 main
sed 's/Written into the file/Written into the file itself/' "$R/CHANGELOG.md" > "$T/c" && cp "$T/c" "$R/CHANGELOG.md"
g add -A && g commit -qm three
out=$(cl check --base main --skip); rc=$?
check "check: rewording an old entry, with the label, passes" 0 "$rc"
out=$(cl check --base main); rc=$?
check "check: no entry file and no label fails" 1 "$rc"

# a file that isn't an entry
g switch -qc pr4 main
printf '## Heading\nText\n' > "$R/changelog.d/bad.md"
g add -A && g commit -qm four
out=$(cl check --base main); rc=$?
check "check: a file that isn't an entry fails" 1 "$rc"
has "... saying why" 'starts with "- "' "$out"

# show and release: the old entries first, then the files oldest first
g switch -q pr1
sleep 1
printf -- '- **Second fragment.**\n' > "$R/changelog.d/a-later.md"
g add -A && g commit -qm later
out=$(cl show)
check "show: old entries (a second paragraph kept), then files oldest first (not by name)" "- **Old style.** Written into the file
  before entries had files.
- **Two paragraphs.** The first.

  The second, after a blank line.
- **First fragment.** Two
  lines.
- **Second fragment.**" "$out"
g switch -q main && g merge -q --no-edit pr1 && g switch -qc release-pr   # pr1 merged, then the release PR
out=$(cl release 1.1.0 --date 2026-02-02); rc=$?
check "release runs" 0 "$rc"
check "... CHANGELOG.md" "# Changelog

## Unreleased

## 1.1.0 (2026-02-02)

- **Old style.** Written into the file
  before entries had files.
- **Two paragraphs.** The first.

  The second, after a blank line.
- **First fragment.** Two
  lines.
- **Second fragment.**

## 1.0.0 (2026-01-01)

- First." "$(cat "$R/CHANGELOG.md")"
check "... entry files gone, README kept" "README.md" "$(ls "$R/changelog.d")"
g add -A && g commit -qm release
out=$(cl check --base main); rc=$?
check "check: the release PR (files removed, entries under a version) passes" 0 "$rc"
out=$(cl release 1.1.1); rc=$?
check "release with nothing unreleased refuses" 1 "$rc"
exit $fail
