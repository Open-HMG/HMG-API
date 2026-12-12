#!/bin/sh
# SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
# SPDX-License-Identifier: AGPL-3.0-or-later

# tools/license-headers.py on a made-up repo: who gets a line (the 5-line minimum, GitHub
# usernames, bots, an assistant's commit), each folder's licence, shebangs kept, --check and
# --stale. GitHub is never asked: HMGAPI_GITHUB_LOGINS stands in for its answers.
# REUSE-IgnoreStart (the SPDX lines below are test data, not this file's licence)
set -e
cd "$(dirname "$0")/.."
SRC=$PWD
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { if grep -qF -- "$2" "$T/r/$3"; then echo "ok    $1"; else echo "FAIL  $1: no [$2] in $3"; fail=1; fi; }
hasnt() { if grep -qF -- "$2" "$T/r/$3"; then echo "FAIL  $1: [$2] in $3"; fail=1; else echo "ok    $1"; fi; }

mkdir -p "$T/r/tools" "$T/r/LICENSES" "$T/r/core/client" "$T/r/core/runtime" "$T/r/docs"
cp tools/license-headers.py "$T/r/tools/"
cp LICENSES/*.txt "$T/r/LICENSES/"
cat > "$T/r/REUSE.toml" <<'EOF'
version = 1
[[annotations]]
path = ["**.md"]
SPDX-FileCopyrightText = "2026 HMG-API contributors"
SPDX-License-Identifier = "AGPL-3.0-or-later"
EOF
# what GitHub would answer: the account behind each author email (frank's noreply address names
# his own; gina's GitHub can't name)
printf 'alice@old.example.com alice\nbob@example.com bob\ncarol@example.com carol\ndave@example.com dave\neve@example.com eve\ntools@example.com tools\n' > "$T/logins"
HMGAPI_GITHUB_LOGINS=$T/logins HMGAPI_GITHUB_OFFLINE=1; export HMGAPI_GITHUB_LOGINS HMGAPI_GITHUB_OFFLINE
cd "$T/r"
git init -q
c() { git add -A && GIT_AUTHOR_DATE=2026-01-01T00:00:00 git -c user.name="$1" -c user.email="$2" commit -qm "$3"; }

c tools tools@example.com "tools"   # the tool itself, LICENSES, REUSE.toml
printf '#!/bin/sh\n# a script\n' > run.sh
for i in 1 2 3 4 5 6; do echo "echo $i" >> run.sh; done
c alice alice@old.example.com "run.sh"
for i in 1 2; do echo "echo b$i" >> run.sh; done
c bob bob@example.com "two lines from bob"
for i in 1 2 3 4 5 6 7; do echo "echo d$i" >> run.sh; done
c "dependabot[bot]" "1+dependabot[bot]@users.noreply.github.com" "a bot"
printf 'class A {\n}\n' > core/client/A.java
printf 'class B {\n}\n' > core/runtime/B.java
printf 'print(1)\n' > small.py
printf '# docs\n' > docs/x.md
c carol carol@example.com "client, runtime, a small file"

python3 tools/license-headers.py --fix >/dev/null
check "shebang stays first" "#!/bin/sh" "$(sed -n 1p run.sh)"
check "header after the shebang, the GitHub username linked" "# SPDX-FileCopyrightText: 2026 alice <https://github.com/alice>" "$(sed -n 2p run.sh)"
check "the file's own comment after a blank line" "# a script" "$(sed -n 5p run.sh)"
hasnt "under 5 lines: no line" "bob" run.sh
hasnt "bots: no line" "dependabot" run.sh
has "an old email of the same account: the same username" "2026 alice <https://github.com/alice>" run.sh
has "default licence" "SPDX-License-Identifier: AGPL-3.0-or-later" run.sh
has "core/client: MPL-2.0" "// SPDX-License-Identifier: MPL-2.0" core/client/A.java
has "core/runtime: the mod exception" "AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception" core/runtime/B.java
has "too small for the minimum: its author" "# SPDX-FileCopyrightText: 2026 carol" small.py
cp run.sh "$T/once"; python3 tools/license-headers.py --fix >/dev/null
check "--fix twice changes nothing" "" "$(cmp run.sh "$T/once" 2>&1)"
c tools tools@example.com "headers"
check "--check ok" "license check: ok" "$(python3 tools/license-headers.py --check | sed -n '$p')"
check "--stale: up to date" "headers up to date" "$(python3 tools/license-headers.py --stale 2>/dev/null | sed -n '$p')"

for i in 1 2 3 4 5; do echo "echo b$i" >> run.sh; done
c bob bob@example.com "five more lines from bob"
check "--stale: a new contributor" "run.sh" "$(python3 tools/license-headers.py --stale 2>/dev/null | sed -n 1p)"
python3 tools/license-headers.py --fix run.sh >/dev/null
check "--fix: bob after alice" "# SPDX-FileCopyrightText: 2026 bob <https://github.com/bob>" "$(sed -n 3p run.sh)"
c tools tools@example.com "headers again"

# credit follows the lines that are still there (git blame), not lines ever added or removed
grep -v '^echo d' run.sh > run.sh.new && cat run.sh.new > run.sh && rm run.sh.new   # the bot's 7 lines
c dave dave@example.com "dave only removes lines"
python3 tools/license-headers.py --fix run.sh >/dev/null
hasnt "removing lines earns no line" "dave" run.sh
sed -i.bak 's/^echo b\([0-9]\)$/echo e\1 rewritten/' run.sh && rm -f run.sh.bak   # every one of bob's lines
c eve eve@example.com "eve rewrites bob's lines"
python3 tools/license-headers.py --fix run.sh >/dev/null
hasnt "lines all rewritten by someone else: no line any more" "2026 bob" run.sh
has "... the one who rewrote them gets it" "2026 eve" run.sh
has "... the original author keeps theirs" "2026 alice" run.sh

# identities: a GitHub noreply address names its account; an author GitHub can't name counts as
# "HMG-API contributors"; no email address is ever written
for i in 1 2 3 4 5 6; do echo "f$i = $i" >> by_frank.py; done
c frank 12345+frank@users.noreply.github.com "frank's file"
for i in 1 2 3 4 5 6; do echo "g$i = $i" >> by_gina.py; done
c gina gina@nowhere.example "gina's file"
python3 tools/license-headers.py --fix by_frank.py by_gina.py 2>/dev/null >/dev/null
check "a noreply address: its account, linked" "# SPDX-FileCopyrightText: 2026 frank <https://github.com/frank>" "$(sed -n 1p by_frank.py)"
check "an author GitHub can't name: HMG-API contributors, no link" "# SPDX-FileCopyrightText: 2026 HMG-API contributors" "$(sed -n 1p by_gina.py)"
check "no email address in any header" "" "$(grep -h 'SPDX-FileCopyrightText' run.sh by_frank.py by_gina.py core/client/A.java small.py | grep '@' || true)"

# never an AI: an AI's commit counts for the person who committed it; committed by the AI too,
# for whoever's pull request brought it in (GitHub; ASSISTED offline), here no one; a person's
# commit with an AI as co-author counts for the person
for i in 1 2 3 4 5 6; do echo "h$i = $i" >> by_ai.py; done
git add -A && GIT_COMMITTER_NAME=alice GIT_COMMITTER_EMAIL=alice@old.example.com GIT_AUTHOR_DATE=2026-01-01T00:00:00 \
    git -c user.name=Claude -c user.email=noreply@anthropic.com commit -qm "an AI's commit, committed by alice"
for i in 1 2 3 4 5 6; do echo "k$i = $i" >> by_ai_only.py; done
git add -A && GIT_COMMITTER_NAME=Claude GIT_COMMITTER_EMAIL=noreply@anthropic.com GIT_AUTHOR_DATE=2026-01-01T00:00:00 \
    git -c user.name=Claude -c user.email=noreply@anthropic.com commit -qm "an AI's commit, committed by the AI"
for i in 1 2 3 4 5 6; do echo "m$i = $i" >> co_authored.py; done
git add -A && GIT_AUTHOR_DATE=2026-01-01T00:00:00 git -c user.name=carol -c user.email=carol@example.com \
    commit -qm "carol, with help" -m "Co-authored-by: Claude <noreply@anthropic.com>"
python3 tools/license-headers.py --fix by_ai.py by_ai_only.py co_authored.py 2>"$T/ai.err" >/dev/null
check "an AI's commit: the person who committed it" "# SPDX-FileCopyrightText: 2026 alice <https://github.com/alice>" "$(sed -n 1p by_ai.py)"
check "committed by the AI too, no pull request to ask about: no one (never the AI)" "# SPDX-FileCopyrightText: HMG-API contributors" "$(sed -n 1p by_ai_only.py)"
check "... and it says so" yes "$(grep -q 'made by an AI assistant' "$T/ai.err" && echo yes || echo no)"
check "a person's commit with an AI co-author: the person" "# SPDX-FileCopyrightText: 2026 carol <https://github.com/carol>" "$(sed -n 1p co_authored.py)"
check "no AI named in any header" "" "$(grep -h 'SPDX-FileCopyrightText' by_ai.py by_ai_only.py co_authored.py | grep -i -E 'claude|anthropic' || true)"

sed -i.bak 's/MPL-2.0/AGPL-3.0-or-later/' core/client/A.java && rm -f core/client/A.java.bak
printf 'x = 1\n' > new.py
printf 'data\n' > data.bin
git add -A
out=$(python3 tools/license-headers.py --check || true)
case "$out" in *"core/client/A.java: licence AGPL-3.0-or-later, expected MPL-2.0"*) echo "ok    --check: wrong licence";; *) echo "FAIL  --check: wrong licence: $out"; fail=1;; esac
case "$out" in *"new.py: no license header"*) echo "ok    --check: no header";; *) echo "FAIL  --check: no header: $out"; fail=1;; esac
case "$out" in *"data.bin: no header and REUSE.toml doesn't cover it"*) echo "ok    --check: not in REUSE.toml";; *) echo "FAIL  --check: REUSE.toml: $out"; fail=1;; esac
python3 tools/license-headers.py --fix new.py >/dev/null
check "a file with no commit yet" "# SPDX-FileCopyrightText: HMG-API contributors" "$(sed -n 1p new.py)"
# a Python with no tomllib or tomli (a Mac's system python3, 3.9): the small REUSE.toml reader
out=$(python3 -I -c "import sys,runpy; sys.modules['tomllib']=None; sys.modules['tomli']=None; sys.argv=['license-headers.py','--check']; runpy.run_path('tools/license-headers.py', run_name='__main__')" 2>&1 || true)
case "$out" in *"data.bin: no header and REUSE.toml doesn't cover it"*) echo "ok    --check without tomllib: REUSE.toml still read";; *) echo "FAIL  --check without tomllib: $out"; fail=1;; esac
case "$out" in *"core/client/A.java: licence AGPL-3.0-or-later, expected MPL-2.0"*) echo "ok    ... and the folder rules the same";; *) echo "FAIL  ... folder rules without tomllib: $out"; fail=1;; esac

# REUSE-IgnoreEnd
exit $fail
