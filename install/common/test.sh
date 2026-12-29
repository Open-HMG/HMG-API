#!/bin/sh
# EH: a printf format for the smallest ARM ELF32 binary in one piece (lib.sh is_runnable): the
# 52-byte header and one 84-byte loaded segment. The stand-ins' own text follows it.
EH='\177ELF\001\001\001\000\000\000\000\000\000\000\000\000\002\000\050\000\001\000\000\000\000\000\000\000\064\000\000\000\000\000\000\000\000\000\000\000\064\000\040\000\001\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\124\000\000\000\005\000\000\000\000\020\000\000'
# Off-car test of install/common/lib.sh (the boot hook) against a fake root.
# UNIT_SH: the shell to run it with (an ARM busybox ash is closest to the unit's mksh).
set -e
cd "$(dirname "$0")"
SH=${UNIT_SH:-sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
mkdir -p "$T/system/etc" "$T/bin" "$T/bak"
cat > "$T/bin/md5" <<'MD5'
#!/bin/sh
# the unit's toolbox md5: any number of files, "<md5>  <path>" each (two spaces, toolbox/md5.c, as
# md5sum), an error on stderr and no line for one it can't read
exec md5sum "$@"
MD5
chmod +x "$T/bin/md5"
L() { env PATH="$T/bin:$PATH" ROOT="$T" $SH -c ". $PWD/lib.sh; $*"; }
LM() { L "$@"; }
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"; chmod 755 "$T/system/etc/install-recovery.sh"
printf 'echo qb stock\n# NEMESIS_QB_HOOK\nnemesis watchdog\n' > "$T/system/etc/qb_runtime.sh"
IR=$(md5sum < "$T/system/etc/install-recovery.sh"); QB=$(md5sum < "$T/system/etc/qb_runtime.sh")

L hook_add /system/etc/install-recovery.sh top
check "block after the first line" "# HMGAPI_HOOK begin (HMG-API: starts hmgapid. HMG-API's uninstall removes this block.)" "$(sed -n 2p "$T/system/etc/install-recovery.sh")"
check "still ends with exit 0" "exit 0" "$(tail -1 "$T/system/etc/install-recovery.sh")"
check "NEMESIS lines kept" "1" "$(grep -c 'nemesis watchdog' "$T/system/etc/install-recovery.sh")"
check "stays executable" "yes" "$([ -x "$T/system/etc/install-recovery.sh" ] && echo yes)"
L hook_add /system/etc/install-recovery.sh top
check "adding twice keeps one block" "1" "$(grep -c 'HMGAPI_HOOK begin' "$T/system/etc/install-recovery.sh")"
L hook_add /system/etc/qb_runtime.sh end
check "qb block at the end" "# HMGAPI_HOOK end" "$(tail -1 "$T/system/etc/qb_runtime.sh")"
check "qb not made executable" "no" "$([ -x "$T/system/etc/qb_runtime.sh" ] && echo yes || echo no)"
sh -n "$T/system/etc/install-recovery.sh" && echo "ok    hooked script parses" || { echo "FAIL  hooked script syntax"; fail=1; }

L hook_remove /system/etc/install-recovery.sh
L hook_remove /system/etc/qb_runtime.sh
check "install-recovery.sh back byte for byte" "$IR" "$(md5sum < "$T/system/etc/install-recovery.sh")"
check "qb_runtime.sh back byte for byte" "$QB" "$(md5sum < "$T/system/etc/qb_runtime.sh")"

rm "$T/system/etc/install-recovery.sh"
L hook_add /system/etc/install-recovery.sh top
check "created when missing" "yes" "$([ -x "$T/system/etc/install-recovery.sh" ] && grep -q HMGAPI_CREATED "$T/system/etc/install-recovery.sh" && echo yes)"
L hook_remove /system/etc/install-recovery.sh
check "created file removed again" "no" "$([ -e "$T/system/etc/install-recovery.sh" ] && echo yes || echo no)"

# every line written back as it is: echo expanded backslashes in both mksh (the unit) and dash,
# and "\c" ended the output (the line cut short, the next joined to it: an unclosed quote)
# (in $SH, and in mksh when it's installed: its print -r is what the unit uses)
bs_checks() {
    B=$T/system/etc/bs.sh
    printf '#!/system/bin/sh\nV="x\\cY"; echo ok\nP="a\\\\b"\nE="\\x1b[1;31m\\n\\t\\0101"\n  indented\\\n-n\n-e\nexit 0\n' > "$B"; chmod 755 "$B"
    BS=$(md5sum < "$B")
    L hook_add /system/etc/bs.sh top
    check "[$SH] backslashes: block in once" "1" "$(grep -c 'HMGAPI_HOOK begin' "$B")"
    check "[$SH] ... the file minus the block is the file as it was" "$BS" "$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    check "[$SH] ... the line with backslash-c whole" 'V="x\cY"; echo ok' "$(grep -F 'V="x' "$B")"
    sh -n "$B" && echo "ok    ... still parses" || { echo "FAIL  ... backslash script syntax"; fail=1; }
    L hook_add /system/etc/bs.sh top
    check "[$SH] ... adding again: one block, nothing else changed" "1|$BS" "$(grep -c 'HMGAPI_HOOK begin' "$B")|$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    L hook_remove /system/etc/bs.sh
    check "[$SH] ... hook_remove: back byte for byte" "$BS" "$(md5sum < "$B")"
    L hook_add /system/etc/bs.sh end
    check "[$SH] ... at the end too" "$BS" "$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    L hook_remove /system/etc/bs.sh
    check "[$SH] ... and back" "$BS" "$(md5sum < "$B")"
    printf 'A="\\\\"\nB="\\c"' > "$B"   # no newline at the end: the block goes after one
    L hook_add /system/etc/bs.sh end
    check "[$SH] no last newline: one added, nothing else changed" "$(printf 'A="\\\\"\nB="\\c"\n' | md5sum)" "$(grep -v HMGAPI_HOOK "$B" | grep -v 'hmgapid boot' | md5sum)"
    rm -f "$B"
    # nothing to write lines with that keeps them as they are: the file is left as it is
    printf 'echo qb stock\n' > "$B"; BS=$(md5sum < "$B")
    env PATH="$T/bin:$PATH" ROOT="$T" $SH -c ". $PWD/lib.sh; hook_line() { return 1; }; hook_add /system/etc/bs.sh end" && r=0 || r=$?
    check "[$SH] no faithful copy: hook_add fails, file untouched, no work files" "1|$BS|bs.sh" "$r|$(md5sum < "$B")|$(ls "$T/system/etc" | grep bs)"
    # a copy that changes a line (a shell's echo): caught before the file is replaced
    env PATH="$T/bin:$PATH" ROOT="$T" $SH -c ". $PWD/lib.sh; hook_line() { echo \"\$1x\"; }; hook_add /system/etc/bs.sh end" && r=0 || r=$?
    check "[$SH] a copy that changes lines: hook_add fails, file untouched" "1|$BS|bs.sh" "$r|$(md5sum < "$B")|$(ls "$T/system/etc" | grep bs)"
    rm -f "$B"
}
bs_checks
if [ "${SH##*/}" != mksh ] && command -v mksh >/dev/null 2>&1; then
    SH0=$SH; SH=mksh; bs_checks; SH=$SH0
else
    echo "skip  backslashes in mksh (no mksh here)"
fi
# an update from 1.1.0 and older: hook_add wrote qb_runtime.sh's lines back with a plain echo, which
# expands backslashes in mksh (the unit) and dash (the EV6's "\x1b[1;31m" became an ESC byte), so the
# file without HMG-API's block is no stock version and no backup. Recognised as that rewrite of a
# stock copy (lib.sh, hook_echoed): no warning at the install, the stock bytes back at the uninstall
echoed_checks() {
    EE=$T/eo/system/etc; ES=$T/eo/data/hmgapi/stock/system/etc; rm -rf "$T/eo"; mkdir -p "$EE" "$ES"
    printf 'COLOR_RED="\\x1b[1;31m"\necho "a\\\\b"\nexit 0\n' > "$ES/qb_runtime.sh"; QBS=$(md5sum < "$ES/qb_runtime.sh" | cut -c1-32)
    # 1.1.0's hook_add ... end: each line through echo (this shell's, as 1.1.0's ran in the unit's), then its block
    old110() { { $SH -c 'while IFS= read -r l || [ -n "$l" ]; do echo "$l"; done' < "$1"; L hook_block; } > "$2"; }
    old110 "$ES/qb_runtime.sh" "$EE/qb_runtime.sh"
    if [ "$(grep -v HMGAPI_HOOK "$EE/qb_runtime.sh" | grep -v 'hmgapid boot' | md5sum | cut -c1-32)" = "$QBS" ]; then
        echo "skip  [$SH] 1.1.0's rewrite: this shell's echo keeps backslashes, so it changed nothing"; return 0
    fi
    EO() { env PATH="$T/bin:$PATH" ROOT="$T/eo" $SH -c ". $PWD/lib.sh; QB_STOCK=\"$QBS\"; $*"; }
    check "[$SH] 1.1.0's rewrite of a stock qb_runtime.sh: not called another tool's" "none" "$(EO 'boot_script_foreign /system/etc/qb_runtime.sh || echo none')"
    EO "hook_restore /system/etc/qb_runtime.sh $ES/qb_runtime.sh" && r=0 || r=$?
    check "[$SH] ... the uninstall puts the stock copy back byte for byte" "0|$QBS" "$r|$(md5sum < "$EE/qb_runtime.sh" | cut -c1-32)"
    check "[$SH] ... no work files left" "qb_runtime.sh|" "$(ls -A "$ES" | xargs)|$(ls -A "$T/eo/data/hmgapi" | grep -v '^stock$' | xargs)"
    # rewritten twice (two 1.x installs, each one more round): still that
    old110 "$ES/qb_runtime.sh" "$T/eo/once"; grep -v HMGAPI_HOOK "$T/eo/once" | grep -v 'hmgapid boot' > "$T/eo/once.body"
    old110 "$T/eo/once.body" "$EE/qb_runtime.sh"; rm -f "$T/eo/once" "$T/eo/once.body"
    EO "hook_restore /system/etc/qb_runtime.sh $ES/qb_runtime.sh" && r=0 || r=$?
    check "[$SH] ... rewritten by two installs: back byte for byte too" "0|$QBS" "$r|$(md5sum < "$EE/qb_runtime.sh" | cut -c1-32)"
    # rewritten, and another tool's line since: said, and left to hook_remove (only HMG-API's block out)
    old110 "$ES/qb_runtime.sh" "$EE/qb_runtime.sh"; echo "something else's line" >> "$EE/qb_runtime.sh"; QC=$(md5sum < "$EE/qb_runtime.sh" | cut -c1-32)
    check "[$SH] ... with another tool's line too: said" "yes" "$(EO 'boot_script_foreign /system/etc/qb_runtime.sh' | grep -q "isn't a stock version" && echo yes)"
    EO "hook_restore /system/etc/qb_runtime.sh $ES/qb_runtime.sh" && r=0 || r=$?
    check "[$SH] ... and not put back over it" "1|$QC" "$r|$(md5sum < "$EE/qb_runtime.sh" | cut -c1-32)"
    # the copy isn't a stock version: never taken for that rewrite
    old110 "$ES/qb_runtime.sh" "$EE/qb_runtime.sh"
    QBS=00000000000000000000000000000000
    check "[$SH] ... a copy that isn't a stock version: said" "yes" "$(EO 'boot_script_foreign /system/etc/qb_runtime.sh' | grep -q "isn't a stock version" && echo yes)"
    EO "hook_restore /system/etc/qb_runtime.sh $ES/qb_runtime.sh" && r=0 || r=$?
    check "[$SH] ... and not put back" "1" "$r"
    rm -rf "$T/eo"
}
echoed_checks
if [ "${SH##*/}" != mksh ] && command -v mksh >/dev/null 2>&1; then
    SH0=$SH; SH=mksh; echoed_checks; SH=$SH0
else
    echo "skip  1.1.0's rewrite in mksh (no mksh here)"
fi
# bash as sh (Fedora and others): its echo leaves backslashes as they are, so hook_line
# needs its third way there
if [ "${SH##*/}" != bash ] && command -v bash >/dev/null 2>&1; then
    SH0=$SH; SH=bash; bs_checks; SH=$SH0
else
    echo "skip  backslashes in bash (no bash here, or it already ran as sh)"
fi

# hook_restore (the uninstall): the install's backup byte for byte, for a stock file the
# shell can't write back exactly (backslashes, as the EV6's qb_runtime.sh has; no newline
# at the end), as long as nothing else changed the file since
Q=$T/system/etc/qb_runtime.sh
printf 'RED="\\x1b[1;31m"\necho "a\\nb\\\\c"\nnemesis watchdog' > "$Q"
cp "$Q" "$T/bak/qb"; QS=$(md5sum < "$Q")
L hook_add /system/etc/qb_runtime.sh end
check "hook_restore: the block is in" "1" "$(grep -c 'HMGAPI_HOOK begin' "$Q")"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/qb" && r=0 || r=$?
check "hook_restore: backslashes and no last newline: the backup's bytes back" "0|$QS" "$r|$(md5sum < "$Q")"
check "... no work files left" "qb" "$(ls "$T/bak" | tr '\n' ' ' | sed 's/ $//')"
check "... mode kept (not executable)" "no" "$([ -x "$Q" ] && echo yes || echo no)"
L hook_add /system/etc/qb_runtime.sh end
echo "something else's line" >> "$Q"; QC=$(md5sum < "$Q")
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/qb" && r=0 || r=$?
check "hook_restore: changed by something else since: left alone (hook_remove's)" "1|$QC" "$r|$(md5sum < "$Q")"
L hook_remove /system/etc/qb_runtime.sh
check "... hook_remove takes the block out, the other line kept" "0|1" "$(grep -c HMGAPI_HOOK "$Q" || true)|$(grep -c "something else's line" "$Q")"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/qb" && r=0 || r=$?
check "hook_restore: no block in the file: nothing to do" "1" "$r"
cp "$T/bak/qb" "$Q"; L hook_add /system/etc/qb_runtime.sh end
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/none" && r=0 || r=$?
check "hook_restore: no backup: not restored" "1" "$r"
cp "$Q" "$T/bak/hooked"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/hooked" && r=0 || r=$?
check "hook_restore: a backup that has the block itself is never put back" "1" "$r"
: > "$T/bak/absent"; : > "$T/bak/absent.absent"
LM hook_restore /system/etc/qb_runtime.sh "$T/bak/absent" && r=0 || r=$?
check "hook_restore: the file wasn't there at install: not restored (hook_remove deletes it)" "1" "$r"
# boot_backup_stale (the install, #511): is the kept backup of a boot script still this file's?
SQ=$T/data/hmgapi/stock/system/etc/qb_runtime.sh; mkdir -p "${SQ%/*}"
stale() { LM "$1 boot_backup_stale /system/etc/qb_runtime.sh" && echo stale || echo keep; }
rm -f "$SQ"*; printf 'echo new\nexit 0' > "$Q"
check "boot_backup_stale: no backup yet: nothing to replace" keep "$(stale)"
cp "$Q" "$SQ"; check "... the file's own bytes: kept" keep "$(stale)"
printf 'echo old\nexit 0' > "$SQ"; check "... another version: stale" stale "$(stale)"
L hook_add /system/etc/qb_runtime.sh end
check "... another version, HMG-API's block in the file: kept (maybe the only stock copy)" keep "$(stale)"
cp "$Q" "$SQ"; printf 'echo new\nexit 0' > "$Q"
check "... a backup with the block in it, the file without: stale" stale "$(stale)"
printf 'echo new\nexit 0' > "$SQ"; printf 'echo new\nexit 0\n' > "$Q"
check "... only a last newline more in the file: kept" keep "$(stale)"
check "... unless the file is a stock version: stale" stale "$(stale "QB_STOCK=$(md5sum < "$Q" | cut -c1-32);")"
printf 'echo new\nexit 0\n' > "$SQ"; printf 'echo new\nexit 0' > "$Q"
check "... a last newline less in the file: no uninstall does that, so another version: stale" stale "$(stale)"
check "... can't be compared (nothing writes lines exactly, or no room): kept, never set aside on a guess" keep "$(stale 'hook_line() { return 1; };')"
check "... no work files left" "qb_runtime.sh" "$(ls "${SQ%/*}" | grep qb | xargs)"
: > "$SQ"; : > "$SQ.absent"; check "... marked as not there, and it is there: stale" stale "$(stale)"
rm -f "$Q"; check "... marked as not there, and it isn't: kept" keep "$(stale)"
rm -f "$SQ.absent"; echo old > "$SQ"; check "... a backup, and the file is gone: stale" stale "$(stale)"
rm -rf "$T/data/hmgapi/stock"
printf 'echo qb stock\n# NEMESIS_QB_HOOK\nnemesis watchdog\n' > "$Q"

# hook-check.sh at boot: a NEMESIS install or update rewrites install-recovery.sh as a whole
D=$T/data/hmgapi
mkdir -p "$D"; cp lib.sh "$D/"; echo "version 1.0.0" > "$D/installed.txt"
HC() { env PATH="$T/bin:$PATH" ROOT="$T" $SH "$PWD/hook-check.sh" 2>&1; }
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"; chmod 755 "$T/system/etc/install-recovery.sh"
L hook_add /system/etc/install-recovery.sh top
L hook_add /system/etc/qb_runtime.sh end
IRH=$(md5sum < "$T/system/etc/install-recovery.sh"); QBH=$(md5sum < "$T/system/etc/qb_runtime.sh")
o=$(HC)
check "hook-check: both hooks there: nothing changed, nothing said" "|$IRH|$QBH" "$o|$(md5sum < "$T/system/etc/install-recovery.sh")|$(md5sum < "$T/system/etc/qb_runtime.sh")"
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"   # what a NEMESIS update writes
o=$(HC)
check "hook-check: install-recovery.sh rewritten: the block put back after the first line" "# HMGAPI_HOOK begin (HMG-API: starts hmgapid. HMG-API's uninstall removes this block.)" "$(sed -n 2p "$T/system/etc/install-recovery.sh")"
check "... as HMG-API's install puts it (same bytes)" "$IRH" "$(md5sum < "$T/system/etc/install-recovery.sh")"
check "... qb_runtime.sh left alone" "$QBH" "$(md5sum < "$T/system/etc/qb_runtime.sh")"
check "... said in install.log" "1" "$(grep -c 'boot hook put back in /system/etc/install-recovery.sh' "$D/install.log")"
check "... no lock left" "no" "$([ -e "$D/state/hook-check.pid" ] && echo yes || echo no)"
L hook_remove /system/etc/qb_runtime.sh
HC > /dev/null
check "hook-check: qb_runtime.sh lost it: put back at the end" "$QBH" "$(md5sum < "$T/system/etc/qb_runtime.sh")"
printf '#!/system/bin/sh\n# NEMESIS\nnemesis watchdog\nexit 0\n' > "$T/system/etc/install-recovery.sh"
rm "$D/installed.txt"
HC > /dev/null
check "hook-check: HMG-API not installed: nothing put back" "0" "$(grep -c HMGAPI_HOOK "$T/system/etc/install-recovery.sh")"
echo "version 1.0.0" > "$D/installed.txt"
if [ -f /proc/self/cmdline ]; then   # hook-check tells one is running from /proc/<pid>/cmdline, as on the unit
    cp "$(command -v sleep)" "$T/hook-check"; "$T/hook-check" 30 & sp=$!   # stands in for one already running
    echo $sp > "$D/state/hook-check.pid"
    HC > /dev/null
    check "hook-check: another one running: this one does nothing" "0" "$(grep -c HMGAPI_HOOK "$T/system/etc/install-recovery.sh")"
    kill $sp 2>/dev/null; wait $sp 2>/dev/null || true
else
    echo "skip  hook-check: another one running (no /proc here)"
fi
echo 999999 > "$D/state/hook-check.pid"
HC > /dev/null
check "hook-check: a stale lock (after a restart) doesn't stop it" "1" "$(grep -c 'HMGAPI_HOOK begin' "$T/system/etc/install-recovery.sh")"

# install_lock (lib.sh): one install or uninstall at a time
L="$T/dev/.hmgapi-install"
IL() { env ROOT="$T" LOG="$T/lock.log" $SH -c ". $PWD/lib.sh; install_lock; $1"; }
rm -rf "$L"
IL "echo held \$(cat $L/pid)" > "$T/lock.out" && r=0 || r=$?
check "install_lock: free: taken" "0 yes" "$r $(grep -q '^held [0-9]' "$T/lock.out" && echo yes)"
check "... and given back when the script exits" "no" "$([ -d "$L" ] && echo yes || echo no)"
printf 'sleep 5\n' > "$T/install.sh"
$SH "$T/install.sh" & hp=$!
sleep 0.3
if grep -q install.sh /proc/$hp/cmdline 2>/dev/null; then
    mkdir -p "$L"; echo $hp > "$L/pid"
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "install_lock: another install running: refused" "77" "$r"
    check "... saying so, and nothing ran" "yes no" "$(grep -q 'another HMG-API install or uninstall is running' "$T/lock.out" && echo yes) $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    check "... its lock left alone" "$hp" "$(cat "$L/pid")"
else
    echo "skip  install_lock: another install running (no /proc here)"
fi
kill $hp 2>/dev/null || true; wait $hp 2>/dev/null || true
mkdir -p "$L"; echo 999999 > "$L/pid"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: a holder that's gone (a run cut off): taken over" "0 yes" "$r $(grep -q 'got in' "$T/lock.out" && echo yes)"
if [ -d /proc/self ]; then
    # just taken by another run that hasn't written its pid yet: read again, then refused
    printf 'sleep 5\n' > "$T/install.sh"; $SH "$T/install.sh" & hp=$!
    rm -rf "$L"; mkdir -p "$L"; (sleep 0.3; echo $hp > "$L/pid") &
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "install_lock: taken a moment ago, no pid yet: read again, refused" "77 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    kill $hp 2>/dev/null || true; wait 2>/dev/null || true
else
    echo "skip  install_lock: taken a moment ago (no /proc here)"
fi
# taking a stale lock over (#478, isaacwisdom): run A finds it stale; before A's takeover,
# run B (alive) has taken it over. A must stop, B keeps it, and the lock is never gone in
# between, so a third run C can't get in either. A mkdir that hands the lock to B first.
if [ -d /proc/self ]; then
    printf 'sleep 5\n' > "$T/install.sh"; $SH "$T/install.sh" & hp=$!
    mkdir -p "$T/mkbin"; printf '#!/bin/sh\ncase "$1" in */take) [ -e "%s/mk.done" ] || { echo %s > "%s/pid"; : > "%s/mk.done"; } ;; esac\nexec %s "$@"\n' \
        "$T" "$hp" "$L" "$T" "$(command -v mkdir)" > "$T/mkbin/mkdir"; chmod 755 "$T/mkbin/mkdir"
    rm -rf "$L" "$T/mk.done"; mkdir -p "$L"; echo 999999 > "$L/pid"
    env PATH="$T/mkbin:$PATH" ROOT="$T" LOG="$T/lock.log" $SH -c ". $PWD/lib.sh; install_lock; echo got in" > "$T/lock.out" 2>&1 && r=0 || r=$?
    check "install_lock: a stale lock another run took over meanwhile: refused" "77 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    check "... the other run keeps it, never moved or removed" "$hp yes" "$(cat "$L/pid" 2>/dev/null) $([ -d "$L" ] && echo yes)"
    check "... no take/ left behind" "no" "$([ -d "$L/take" ] && echo yes || echo no)"
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "... and a third run is refused too" "77 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    kill $hp 2>/dev/null || true; wait $hp 2>/dev/null || true
    rm -rf "$L" "$T/mk.done" "$T/mkbin"
else
    echo "skip  install_lock: a stale lock taken over meanwhile (no /proc here)"
fi
# another run is taking a stale lock over right now (its take/ is there, its marker its pid): refused, left alone
if [ -d /proc/self ]; then
    printf 'sleep 5\n' > "$T/install.sh"; $SH "$T/install.sh" & hp=$!
    rm -rf "$L"; mkdir -p "$L/take/$hp"; echo 999999 > "$L/pid"
    IL "echo got in" > "$T/lock.out" && r=0 || r=$?
    check "install_lock: a takeover in progress: refused" "77 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
    check "... told to wait" "yes" "$(grep -q 'just started' "$T/lock.out" && echo yes)"
    check "... the lock and its take/ left alone" "999999 yes" "$(cat "$L/pid") $([ -d "$L/take/$hp" ] && echo yes)"
    kill $hp 2>/dev/null || true; wait $hp 2>/dev/null || true
else
    echo "skip  install_lock: a takeover in progress (no /proc here)"
fi
# a take/ left by a run cut off midway (its marker's pid gone): waiting won't help, a restart does
rm -rf "$L"; mkdir -p "$L/take/999998"; echo 999999 > "$L/pid"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: a take/ left by a run that was cut off: refused" "77 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
check "... saying a restart clears it" "yes" "$(grep -q 'restart the head unit' "$T/lock.out" && echo yes)"
check "... left as it is" "999999 yes" "$(cat "$L/pid") $([ -d "$L/take/999998" ] && echo yes)"
# a run that stops removes only its own take/: another run's marker in it keeps it there
rm -rf "$L"; mkdir -p "$L/take/999998"
env ROOT="$T" $SH -c ". $PWD/lib.sh; lock_untake" && r=0 || r=$?
check "lock_untake: another run's take/ (its marker) stays" "1 yes" "$r $([ -d "$L/take/999998" ] && echo yes)"
mkdir "$L/take/self"; env ROOT="$T" $SH -c ". $PWD/lib.sh; mv \"\$INSTALL_LOCK/take/self\" \"\$INSTALL_LOCK/take/\$\$\"; rmdir \"\$INSTALL_LOCK/take/999998\"; lock_untake" && r=0 || r=$?
check "lock_untake: its own (only its marker in it): removed" "0 no" "$r $([ -d "$L/take" ] && echo yes || echo no)"
# the lock given back while this run reads it (no pid, then no folder): one more try gets it
rm -rf "$L"; mkdir -p "$L"; (sleep 0.3; rm -rf "$L") &
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
wait 2>/dev/null || true
check "install_lock: a lock given back while read: taken on the next try" "0 yes" "$r $(grep -q 'got in' "$T/lock.out" && echo yes)"
# a lock with no pid even after reading again: never taken over (a restart clears /dev)
rm -rf "$L"; mkdir -p "$L"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: a lock with no pid: refused" "77 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
check "... saying a restart clears it" "yes" "$(grep -q 'restart the head unit' "$T/lock.out" && echo yes)"
check "... left as it is" "yes no" "$([ -d "$L" ] && echo yes) $([ -e "$L/pid" ] && echo yes || echo no)"
rm -rf "$L"
# /dev can't be written: says the lock couldn't be taken (not "another install")
mkdir -p "$T/ro"; : > "$T/ro/dev"
env ROOT="$T/ro" LOG="$T/lock.log" $SH -c ". $PWD/lib.sh; install_lock; echo got in" > "$T/lock.out" 2>&1 && r=0 || r=$?
check "install_lock: no lock folder possible: refused" "1 no" "$r $(grep -q 'got in' "$T/lock.out" && echo yes || echo no)"
check "... saying the lock couldn't be taken" "yes" "$(grep -q "couldn't take the install lock" "$T/lock.out" && echo yes)"
rm -rf "$T/ro"
mkdir -p "$L"; echo $$ > "$L/pid"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: its pid now another process (not an installer): taken over" "0" "$r"
rm -rf "$L"
# boot.sh's undo at work: it ends with /system read-only, so an install or uninstall waits for it
mkdir -p "$T/dev/.hmgapi-undo" "$T/proc/4321"; echo 4321 > "$T/dev/.hmgapi-undo/pid"; echo "sh /data/hmgapi/boot.sh undo guard" > "$T/proc/4321/cmdline"
(sleep 2; rm -rf "$T/dev/.hmgapi-undo") & s=$(date +%s)
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "install_lock: files being put back (boot.sh undo): waits, then goes on" "0 yes yes yes" "$r $(grep -q 'waiting: HMG-API is putting back files' "$T/lock.out" && echo yes) $(grep -q 'got in' "$T/lock.out" && echo yes) $([ $(($(date +%s) - s)) -ge 1 ] && echo yes)"
mkdir -p "$T/dev/.hmgapi-undo"; echo 4321 > "$T/dev/.hmgapi-undo/pid"
HMGAPI_UNDO_WAIT=1 IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "... not for ever: refused, the lock given back" "77 yes no no" "$r $(grep -q 'FAIL: HMG-API is still putting back files' "$T/lock.out" && echo yes) $(grep -q 'got in' "$T/lock.out" && echo yes || echo no) $([ -d "$L" ] && echo yes || echo no)"
rm "$T/proc/4321/cmdline"
IL "echo got in" > "$T/lock.out" && r=0 || r=$?
check "... an undo that was killed holds nothing up" "0 1" "$r $(grep -c . "$T/lock.out")"
rm -rf "$T/dev/.hmgapi-undo" "$T/proc/4321"
# wifi_keepers, wifi_keeper_end (lib.sh): the uninstall waits for home Wi-Fi's keeper to give the radio back, and only for it
WR=$T/wk; mkdir -p "$WR/data/hmgapi/state" "$WR/system/bin" "$WR/proc/self"
WK() { env ROOT="$WR" LOG="$T/wk.log" $SH -c ". $PWD/lib.sh; $1"; }
nul='\0'; printf 'a\0b\0' > "$T/nul"   # as the unit's /proc has it. Its mksh reads over a NUL, as dash does; macOS's sh stops at one
[ "$($SH -c 'read -r l < "$1"; echo "$l"' x "$T/nul")" = ab ] || nul=
cmd() { mkdir -p "$WR/proc/$1"; p=$1; shift; printf "%s$nul" "$@" > "$WR/proc/$p/cmdline"; echo "${1##*/}" > "$WR/proc/$p/comm"; }
secs() { s=$(date +%s); r=0; "$@" || r=$?; s=$(($(date +%s) - s)); }
cmd 11 /system/bin/sh /data/hmgapi/state/wifi.sh down; cmd 12 /system/bin/sh /data/hmgapi/state/wifi.sh back
cmd 13 /system/bin/sh /data/hmgapi/state/net.sh 1a2b; cmd 14 com.android.phone; cmd 15 /system/bin/sh /data/hmgapi/state/wifi.sh; mkdir "$WR/proc/16"
mkdir "$WR/proc/17"; echo ndroid.launcher > "$WR/proc/17/comm"; mkfifo "$WR/proc/17/cmdline"   # a stuck app: reading this never ends
check "wifi_keepers: no other call of its script, nothing else" "" "$(WK wifi_keepers 2>&1)"
secs WK 'wifi_keeper_end 5'; check "wifi_keeper_end: none running: goes on at once" "0 yes" "$r $([ $s -le 2 ] && echo yes)"
printf '#!/bin/sh\n[ "$1" = ping ]\n' > "$WR/system/bin/hmgapid"; chmod +x "$WR/system/bin/hmgapid"   # hmgapid running: it ends the keeper
SL=$WR/data/hmgapi/state/services.txt; : > "$SL"
sleep 60 & kp=$!; cmd $kp /system/bin/sh /data/hmgapi/state/wifi.sh 1a2b
check "wifi_keepers: the keeper, with no services.status to say so" $kp "$(WK wifi_keepers)"
(sleep 1; echo "hmgapi wifi root" > "$SL"; sleep 2; rm "$WR/proc/$kp/cmdline") & : > "$T/wk.log"; secs WK 'wifi_keeper_end 20'
check "... still giving the radio back: waited for, not told again" "0 yes yes" "$r $([ $s -ge 2 ] && echo yes) $(kill -0 $kp 2>/dev/null && echo yes || echo no)"
check "... said while it waits" 1 "$(grep -c 'waiting: home Wi-Fi is ending' "$T/wk.log")"
check "... a list of services written meanwhile: empty again, so no new keeper starts" no "$([ -s "$SL" ] && echo yes || echo no)"
cmd $kp /system/bin/sh /data/hmgapi/state/wifi.sh 1a2b; secs WK 'wifi_keeper_end 1'; wait $kp 2>/dev/null || :
check "... not for ever: killed, and 1" "1 no" "$r $(kill -0 $kp 2>/dev/null && echo yes || echo no)"
rm -r "$WR/proc/$kp" "$WR/system/bin/hmgapid"
$SH -c "trap 'echo ended > $T/wk.ended; rm $WR/proc/\$\$/cmdline; exit 0' TERM; echo \$\$ > $T/wk.pid; while :; do sleep 1; done" & kp=$!
while [ ! -s "$T/wk.pid" ]; do sleep 0.1; done; cmd $kp /system/bin/sh /data/hmgapi/state/wifi.sh 1a2b; secs WK 'wifi_keeper_end 20'
check "... no hmgapid to end it: told from here, and gives the radio back" "0 ended" "$r $(cat "$T/wk.ended" 2>/dev/null)"
wait $kp 2>/dev/null || :; rm -rf "$WR"
# in the uninstall: ended after the list of services is emptied, before its own "down" and before /system is written
check "uninstall.sh: the keeper ended before its own down and /system" ": >|wifi_keeper_end|wifi.sh|remount rw|" \
    "$(sed -n 's/^ *\(: >\) "$D\/state\/services.txt"$/\1/p; s/^\(wifi_keeper_end\) .*/\1/p; s/^ *sh "$D\/state\/\(wifi.sh\)" down.*/\1/p; s/^\(remount rw\) .*/\1/p' uninstall.sh | tr '\n' '|')"
# stock_gear_park (lib.sh): the gear from the car's system service, no map needed, only on a
# build whose automotive.odex is on GEAR_BUILDS (transaction 36 checked from its stock files)
mkdir -p "$T/gb" "$T/system/framework"
echo "a checked build's framework" > "$T/system/framework/automotive.odex"
GOOD=$(md5sum < "$T/system/framework/automotive.odex" | cut -c1-32)
GP() { rm -f "$T/gb/args"; printf '#!/bin/sh\necho "$*" > %s/gb/args\n%s\n' "$T" "$1" > "$T/gb/service"; chmod +x "$T/gb/service"
    env ROOT="$T" GEAR_BUILDS="${2-x $GOOD y}" PATH="$T/gb:$T/bin:$PATH" $SH -c ". $PWD/lib.sh; stock_gear_park"; }
check "stock_gear_park: in P" "1" "$(GP "echo \"Result: Parcel(00000000 00000001   '........')\"")"
check "... asks com.hkmc.micom.system for transaction 36" "call com.hkmc.micom.system 36" "$(cat "$T/gb/args")"
check "stock_gear_park: not in P" "0" "$(GP "echo \"Result: Parcel(00000000 00000000   '........')\"")"
check "stock_gear_park: the service not there: no reading" "" "$(GP "echo \"Result: Parcel(fffffffe ffffffb6 '........')\"")"
check "stock_gear_park: service fails: no reading" "" "$(GP "exit 1")"
check "stock_gear_park: a build not checked: no reading" "" "$(GP "echo \"Result: Parcel(00000000 00000001   '........')\"" "0123456789abcdef0123456789abcdef")"
check "... and the service isn't called at all (36 could be another method there)" "no" "$([ -f "$T/gb/args" ] && echo yes || echo no)"
rm "$T/system/framework/automotive.odex"
check "stock_gear_park: no framework file: no reading, no call" "|no" "$(GP "echo \"Result: Parcel(00000000 00000001   '........')\"")|$([ -f "$T/gb/args" ] && echo yes || echo no)"
check "the shipped list holds the US EV6 260903 build (from its map)" "1" "$(. ./lib.sh; echo "$GEAR_BUILDS" | grep -c fd4b72063da9bbd799b4cbe14319468b)"
rm -rf "$T/gb"
# gear_gate: an install or uninstall only starts in P (a running hmgapid's reading); with no
# reading, a warning and on
printf '#!/bin/sh\n[ "$*" = "vehicle gear.park" ] || exit 2\ncat "%s/gear.out" 2>/dev/null || { echo "the vehicle service isn'"'"'t running (yet)"; exit 69; }\n' "$T" > "$T/gear-hmgapid"
chmod +x "$T/gear-hmgapid"
G() { set +e; out=$(env ROOT="$T" LOG="$T/gear.log" HMGAPI_HMGAPID="$T/gear-hmgapid" $SH -c ". $PWD/lib.sh; gear_gate 'the install'; echo went on" 2>&1); rc=$?; set -e; }
echo "gear.park 1" > "$T/gear.out"; G
check "gear_gate: in P: on, the owner told to stay in P" "0|in P: keep the car in P until the install is done
went on" "$rc|$out"
echo "gear.park 0" > "$T/gear.out"; G
check "gear_gate: not in P: stops with 75, before anything" "75|0" "$rc|$(echo "$out" | grep -c 'went on')"
check "... says why" "1" "$(echo "$out" | grep -c "FAIL: the car isn't in P, and the install only starts in P")"
set +e; out=$(env ROOT="$T" LOG="$T/gear.log" HMGAPI_HMGAPID="$T/gear-hmgapid" $SH -c ". $PWD/lib.sh; gear_gate 'the uninstall' warn; echo went on" 2>&1); rc=$?; set -e
check "gear_gate warn (the uninstall, back to stock): not in P: a warning, and on" "0|1|1" "$rc|$(echo "$out" | grep -c "^warning: the car doesn't read as in P; going on, since the uninstall goes back to stock")|$(echo "$out" | grep -c 'went on')"
echo "gear.park -" > "$T/gear.out"; G
check "gear_gate: the car didn't answer: a warning, and on" "0|1|1" "$rc|$(echo "$out" | grep -c '^warning: the gear can')|$(echo "$out" | grep -c 'went on')"
rm -f "$T/gear.out"; G
check "gear_gate: no vehicle service: a warning, and on" "0|1" "$rc|$(echo "$out" | grep -c 'went on')"
set +e; out=$(env ROOT="$T" LOG="$T/gear.log" HMGAPI_HMGAPID="$T/missing" $SH -c ". $PWD/lib.sh; gear_gate 'the install'; echo went on" 2>&1); rc=$?; set -e
check "gear_gate: no hmgapid (a first install): a warning, and on" "0|1" "$rc|$(echo "$out" | grep -c 'went on')"
check "... in install.log too" "yes" "$(grep -q 'keep it in P until the install is done' "$T/gear.log" && echo yes || echo no)"
# no answer from hmgapid: the car's own system service, read straight (stock_gear_park, #489;
# a stand-in here: it prints 1, 0, or nothing)
S() { set +e; out=$(env ROOT="$T" LOG="$T/gear.log" HMGAPI_HMGAPID="$1" $SH -c ". $PWD/lib.sh; stock_gear_park() { printf '%s' '$2'; }; gear_gate 'the install'; echo went on" 2>&1); rc=$?; set -e; }
S "$T/missing" 0
check "gear_gate: no hmgapid, the car's service says not in P: stops with 75" "75|0" "$rc|$(echo "$out" | grep -c 'went on')"
S "$T/missing" 1
check "gear_gate: no hmgapid, the car's service says P: on" "0|1|1" "$rc|$(echo "$out" | grep -c '^in P: keep the car in P')|$(echo "$out" | grep -c 'went on')"
S "$T/missing" ""
check "gear_gate: neither answers: a warning, and on" "0|1|1" "$rc|$(echo "$out" | grep -c '^warning: the gear can')|$(echo "$out" | grep -c 'went on')"
echo "gear.park 1" > "$T/gear.out"; S "$T/gear-hmgapid" 0
check "gear_gate: hmgapid's reading first (the car's service not asked)" "0|1" "$rc|$(echo "$out" | grep -c 'went on')"
set +e; out=$(env ROOT="$T" LOG="$T/gear.log" $SH -c ". $PWD/lib.sh; gear_gate 'the install'; echo went on" 2>&1); rc=$?; set -e
check "gear_gate: off-car with no stand-in: no check" "0|went on" "$rc|$out"

# nemesis_installed / hmgapi_on_unit (lib.sh): the 2.0 install gate's two questions
NI() { env ROOT="$T/ni" $SH -c ". $PWD/lib.sh; $1 && echo yes || echo no"; }
rm -rf "$T/ni"; mkdir -p "$T/ni/system/bin" "$T/ni/system/xbin" "$T/ni/system/app" "$T/ni/data/hmgapi"
printf "$EH"'stock' > "$T/ni/system/bin/app_process"
check "gate: a stock unit: no NEMESIS, no HMG-API" "no no" "$(NI nemesis_installed) $(NI hmgapi_on_unit)"
: > "$T/ni/system/xbin/nemesis"
check "gate: NEMESIS's binary: installed" "yes" "$(NI nemesis_installed)"
check "... the stop says to uninstall NEMESIS with its Manager first" "yes" "$(NI nemesis_stop | grep -q 'uninstall NEMESIS first with NEMESIS Manager (Wipe NEMESIS)' && echo yes)"
rm "$T/ni/system/xbin/nemesis"; : > "$T/ni/system/app/NEMESIS.apk"
check "gate: NEMESIS's app: installed" "yes" "$(NI nemesis_installed)"
rm "$T/ni/system/app/NEMESIS.apk"
mv "$T/ni/system/bin/app_process" "$T/ni/system/bin/app_process.real"
printf '#!/system/bin/sh\n# NEMESIS LivePatch\nexec /system/bin/app_process.real "$@"\n' > "$T/ni/system/bin/app_process"
check "gate: NEMESIS's LivePatch script at app_process: installed" "yes" "$(NI nemesis_installed)"
check "... the stop names the leftover script, not NEMESIS" "yes no" "$(NI nemesis_stop | grep -q 'LivePatch script is still at /system/bin/app_process' && echo yes) $(NI nemesis_stop | grep -q 'NEMESIS is installed' && echo yes || echo no)"
check "... HMG-API not on it (stock .real)" "no" "$(NI hmgapi_on_unit)"
printf "$EH"'wrapper app_process.hmgapi-stock' > "$T/ni/system/bin/app_process.real"
check "gate: HMG-API's wrapper in .real, its stock copy gone (#397, before the restart): HMG-API on the unit" "yes" "$(NI hmgapi_on_unit)"
printf "$EH"'stock' > "$T/ni/system/bin/app_process.real"; : > "$T/ni/data/hmgapi/installed.txt"
check "gate: HMG-API's install record: on the unit" "yes" "$(NI hmgapi_on_unit)"
mkdir -p "$T/ni/data/local/tmp/nemesis"; : > "$T/ni/data/local/tmp/nemesis/nemesis"
rm -f "$T/ni/system/bin/app_process" "$T/ni/data/hmgapi/installed.txt"; mv "$T/ni/system/bin/app_process.real" "$T/ni/system/bin/app_process"
check "gate: only the factory slot's file (/data/local/tmp/nemesis): not NEMESIS" "no" "$(NI nemesis_installed)"
check "... nor a leftover" "no" "$(NI nemesis_leftover)"
# the stop for NEMESIS with HMG-API 1.x on the unit: the wipe uninstalls it, and before 1.1.0 that
# uninstall could leave a unit that doesn't start (#397)
: > "$T/ni/system/xbin/nemesis"
check "... NEMESIS with no HMG-API: no word of 1.1.0" "no" "$(NI nemesis_stop | grep -q 'update it to 1.1.0 first' && echo yes || echo no)"
: > "$T/ni/data/hmgapi/installed.txt"
check "... NEMESIS with HMG-API on the unit, its release unknown: update to 1.1.0 if older, before the wipe" "yes" "$(NI nemesis_stop | grep -q 'the wipe uninstalls it: if it.s older than 1.1.0, update it to 1.1.0 first' && echo yes)"
# the release on the unit, from its install record (every release writes "version <v>")
printf 'version 1.0.2\nfile 0123 /system/bin/hmgapid\n' > "$T/ni/data/hmgapi/installed.txt"
check "... HMG-API 1.0.2 on it: the stop leads with updating to 1.1.0 before the wipe, keeping the toast's words" "yes yes" "$(NI 'nemesis_stop | grep -q "^Update HMG-API to 1.1.0 before you wipe NEMESIS: HMG-API 1.0.2 is on this unit"') $(NI 'nemesis_stop | grep -q "HMG-API isn.t installed alongside NEMESIS"')"
printf 'version 1.1.0-rc.10\n' > "$T/ni/data/hmgapi/installed.txt"
check "... 1.1.0-rc.10: still to 1.1.0 first" "yes" "$(NI 'nemesis_stop | grep -q "^Update HMG-API to 1.1.0 before you wipe NEMESIS: HMG-API 1.1.0-rc.10"')"
printf 'version 1.1.0\n' > "$T/ni/data/hmgapi/installed.txt"
check "... 1.1.0: no update first, the wipe and Get mods afterwards" "no yes" "$(NI 'nemesis_stop | grep -q "1.1.0 first\|before you wipe"') $(NI 'nemesis_stop | grep -q "HMG-API 1.1.0 is on this unit too, and the wipe uninstalls it: afterwards, get any mod"')"
# #397's window: an uninstall before 1.1.0 ran under NEMESIS 1.17's script, the wrapper in .real
# with no stock copy: a restart loses the unit, so the stop leads with not restarting
printf 'version 1.0.2\n' > "$T/ni/data/hmgapi/installed.txt"
printf "$EH"'wrapper app_process.hmgapi-stock' > "$T/ni/system/bin/app_process.real"
check "... the wrapper with its stock copy gone (#397's window): don't restart, 1.1.0 now" "yes yes yes" "$(NI 'nemesis_stop | grep -q "^Don.t restart the head unit: HMG-API from an earlier release"') $(NI 'nemesis_stop | grep -q "Install HMG-API 1.1.0 now, before any restart"') $(NI 'nemesis_stop | grep -q "HMG-API isn.t installed alongside NEMESIS"')"
printf "$EH"'stock' > "$T/ni/system/bin/app_process.hmgapi-stock"
check "... the same with the stock copy there: not the #397 window" "no" "$(NI hmgapi_stock_lost)"
rm "$T/ni/system/xbin/nemesis" "$T/ni/data/hmgapi/installed.txt" "$T/ni/system/bin/app_process.real" "$T/ni/system/bin/app_process.hmgapi-stock"
# version_cmp: the engine's order (Version.java), checked against it on 729 pairs when written
vc() { $SH -c ". $PWD/lib.sh; for p in $*; do a=\${p%%,*}; b=\${p#*,}; printf '%s' \"\$(version_cmp \"\$a\" \"\$b\" || echo x)\"; done"; }
check "version_cmp: numbers, pre-releases, build suffixes, words, unreadable" "<<>=<<<<<>=<<>xx" "$(vc 1.0.2,1.1.0 1.1.0-rc.9,1.1.0-rc.10 1.1.0,1.1.0-rc.10 v1.1,1.1.0 2.0.0-alpha.2,2.0.0-alpha.10 2.0.0-alpha,2.0.0-alpha.1 2.0.0-alpha.1,2.0.0-alpha.a 2.0.0-alpha.1,2.0.0-beta.1 2.9.0,2.10.0 10.0.0,9.9.9 2.0.0-rc.1+test.5,2.0.0-rc.1 2.0.0-Alpha.1,2.0.0-alpha.1 1.1.0-test,1.1.0 1.1.0-test.2,1.1.0-test x.y.z,1.0.0 1.0.0,)"
# before_110: which releases update to 1.1.0 before a wipe
check "before_110: older, 1.1.0's pre-releases: 0; 1.1.0 and newer: 1; unreadable: 2" "0 0 0 1 1 1 1 2 2 2 2" "$(env ROOT="$T/ni" $SH -c ". $PWD/lib.sh; for v in 1.0.2 0.9.9 1.1.0-rc.10 1.1.0 1.1.1 1.2.0 2.0.0-alpha.1 '' 1.1 x.y.z 1.1.0.1; do before_110 \"\$v\"; printf '%s ' \$?; done" | sed 's/ $//')"
# nemesis_leftover: what a finished Wipe NEMESIS doesn't leave
check "leftover: a stock unit: none" "no" "$(NI nemesis_leftover)"
# app_process.real with NEMESIS gone: a wipe leaves it when LivePatch's script wasn't at
# app_process, and nothing runs it, so only a warning (as after-nemesis.sh notes it)
cp "$T/ni/system/bin/app_process" "$T/ni/system/bin/app_process.real"
check "app_process.real, NEMESIS gone: not a leftover that stops" "no" "$(NI nemesis_leftover)"
check "... but named (a warning)" "yes" "$(NI 'nemesis_real_left | grep -q "/system/bin/app_process.real is still there (NEMESIS LivePatch.s; a Wipe NEMESIS leaves it"')"
: > "$T/ni/system/xbin/nemesis"
check "... with NEMESIS still installed: not this warning (NEMESIS's stop comes first)" "no" "$(NI nemesis_real_left)"
rm "$T/ni/system/xbin/nemesis" "$T/ni/system/bin/app_process.real"
check "folder: a stock unit: none" "no" "$(NI nemesis_folder_left)"
mkdir -p "$T/ni/data/nemesis/backup"
check "folder: /data/nemesis, with files in it: not a leftover that stops" "no" "$(NI nemesis_leftover)"
check "... but named (a warning)" "yes" "$(NI 'nemesis_folder_left | grep -q "/data/nemesis, NEMESIS.s own folder, is still there"')"
rm -r "$T/ni/data/nemesis"
mkdir -p "$T/ni/system/lib/hw" "$T/ni/system/etc/permissions"
ln -s toolbox "$T/ni/system/bin/cat"; ln -s ../libGLESv2.so "$T/ni/system/lib/hw/gl.so"
check "leftover: stock-style links (relative): none" "no" "$(NI nemesis_leftover)"
ln -s /data/nemesis/livepatch/stock/system/etc/permissions/a.xml "$T/ni/system/etc/permissions/a.xml"
ln -s /data/nemesis/livepatch/out/system/lib/hw/b.so "$T/ni/system/lib/hw/b.so"
check "leftover: links into /data: counted, the first named with its folder" "2 files in /system are links into /data, as NEMESIS LivePatch makes them (the first: /system/etc/permissions/a.xml)" "$(env ROOT="$T/ni" $SH -c ". $PWD/lib.sh; nemesis_leftover")"
check "... the stop: NEMESIS's removal, not NEMESIS, with the toast's words" "yes no" "$(NI 'nemesis_stop | grep -q "HMG-API isn.t installed alongside NEMESIS or what its removal leaves"') $(NI 'nemesis_stop | grep -q "NEMESIS is installed"')"
check "... given the leftover line, the stop says it without reading /system again" "yes" "$(NI 'nemesis_stop "3 files in /system are links into /data, as given" | grep -q "^3 files in /system are links into /data, as given, and HMG-API"')"
rm -rf "$T/ni/system/etc/permissions" "$T/ni/system/lib/hw" "$T/ni/system/bin/cat"
# hmgapi_half_install: HMG-API's files with no install record (a warning)
check "half install: a stock unit: no" "no" "$(NI hmgapi_half_install)"
: > "$T/ni/system/bin/hmgapid"
check "half install: hmgapid, no record: named" "/system/bin/hmgapid" "$(env ROOT="$T/ni" $SH -c ". $PWD/lib.sh; hmgapi_half_install")"
: > "$T/ni/data/hmgapi/installed.txt"
check "... with the record: no" "no" "$(NI hmgapi_half_install)"
rm "$T/ni/system/bin/hmgapid" "$T/ni/data/hmgapi/installed.txt"
# hmgapi_record_lost: /data wiped while HMG-API is on /system (#625)
check "record lost: a stock unit: no" "no" "$(NI hmgapi_record_lost)"
: > "$T/ni/system/bin/app_process.hmgapi-stock"
check "record lost: the stock copy, nothing in /data: yes" "yes" "$(NI hmgapi_record_lost)"
for f in installed.txt state/files.json stock/system/bin/app_process; do   # the last: an install that stopped part-way
    case "$f" in */*) mkdir -p "$T/ni/data/hmgapi/${f%/*}" ;; esac
    : > "$T/ni/data/hmgapi/$f"
    check "... with $f: no" "no" "$(NI hmgapi_record_lost)"
    rm "$T/ni/data/hmgapi/$f"
done
mkdir -p "$T/ni/data/hmgapi/state"; : > "$T/ni/data/hmgapi/state/record-lost"; : > "$T/ni/data/hmgapi/installed.txt"
check "... found before, installed again since: yes" "yes" "$(NI hmgapi_record_lost)"
rm -r "$T/ni/system/bin/app_process.hmgapi-stock" "$T/ni/data/hmgapi/installed.txt" "$T/ni/data/hmgapi/state" "$T/ni/data/hmgapi/stock"
# hmgapi_own_features: the base state's two Wi-Fi files, and only with the exact bytes the engine writes
PM=$T/ni/system/etc/permissions; mkdir -p "$PM"
fx() { printf '<permissions>\n    <feature name="%s" />\n</permissions>\n' "$1"; }
OF() { env ROOT="$T/ni" $SH -c ". $PWD/lib.sh; hmgapi_own_features" | tr '\n' ' '; }
HSN=com.hkmc.software.wifihotspot; HSF=/system/etc/permissions/$HSN.xml; WF=/system/etc/permissions/android.hardware.wifi.xml
fx $HSN > "$T/ni$HSF"; fx android.hardware.wifi > "$T/ni$WF"
fx com.hkmc.hardware.ev > "$PM/com.hkmc.hardware.ev.xml"   # stock builds ship this one with the very same bytes
check "own features: the two Wi-Fi files, never a stock file with the same form" "$HSF $WF " "$(OF)"
fx com.hkmc.x > "$T/ni$HSF"; check "... another name inside: no" "$WF " "$(OF)"
{ echo '<?xml version="1.0"?>'; fx $HSN; } > "$T/ni$HSF"; check "... a header: no" "$WF " "$(OF)"
{ fx $HSN; echo; } > "$T/ni$HSF"; check "... one more newline: no" "$WF " "$(OF)"
printf '<permissions>\n    <feature name="%s" />\n</permissions>' $HSN > "$T/ni$HSF"; check "... one less: no" "$WF " "$(OF)"
rm -r "$PM"
check "own features: no permissions folder: none" "" "$(OF)"
# boot_script_foreign: lines in the boot scripts that are neither stock nor HMG-API's (a warning)
BF() { env PATH="$T/bin:$PATH" ROOT="$T/ni" $SH -c ". $PWD/lib.sh; QB_STOCK=\"$QBS\"; boot_script_foreign $1 && echo || echo none"; }
E=$T/ni/system/etc; mkdir -p "$E"
check "boot scripts: no install-recovery.sh (stock): none" "none" "$(BF /system/etc/install-recovery.sh)"
{ echo '#!/system/bin/sh'; echo '# HMGAPI_CREATED'; L hook_block; echo 'exit 0'; } > "$E/install-recovery.sh"
check "... HMG-API's own file: none" "none" "$(BF /system/etc/install-recovery.sh)"
{ echo '#!/system/bin/sh'; L hook_block; echo 'if [ -x /system/xbin/nemesis ]; then'; echo '    /system/xbin/nemesis watchdog'; echo 'fi'; echo 'exit 0'; } > "$E/install-recovery.sh"
check "... NEMESIS's file with HMG-API's block: its 3 lines, NEMESIS named" "/system/etc/install-recovery.sh has 3 lines that aren't HMG-API's, and stock firmware has no such file: another tool's boot steps (NEMESIS's start, which does nothing without it)" "$(BF /system/etc/install-recovery.sh)"
printf 'RED="\\x1b[1;31m"\necho qb stock\n' > "$E/qb_runtime.sh"; QBS=$(md5sum < "$E/qb_runtime.sh" | cut -c1-32)
check "... qb_runtime.sh as stock: none" "none" "$(BF /system/etc/qb_runtime.sh)"
{ cat "$E/qb_runtime.sh"; L hook_block; } > "$E/qb.new" && mv "$E/qb.new" "$E/qb_runtime.sh"
check "... stock with HMG-API's block: none" "none" "$(BF /system/etc/qb_runtime.sh)"
printf '# NEMESIS_QB_HOOK\nnemesis watchdog\n' >> "$E/qb_runtime.sh"
check "... with NEMESIS's boot hook too: said, NEMESIS named" "/system/etc/qb_runtime.sh isn't a stock version HMG-API knows with HMG-API's block taken out: other lines in it run at every start (NEMESIS's boot hook is in it, which does nothing without NEMESIS)" "$(BF /system/etc/qb_runtime.sh)"
# an update from a release that wrote the lines back with echo: the bytes differ from stock (here
# a last line with no newline, which a rewrite ends with one), the same as HMG-API's first copy
printf 'echo qb stock\necho no newline' > "$T/qb.stock"; QBS=$(md5sum < "$T/qb.stock" | cut -c1-32)
mkdir -p "$T/ni/data/hmgapi/stock/system/etc"; cp "$T/qb.stock" "$T/ni/data/hmgapi/stock/system/etc/qb_runtime.sh"
{ cat "$T/qb.stock"; echo; L hook_block; } > "$E/qb_runtime.sh"
check "... rewritten by an older release, the same as HMG-API's stock copy: none" "none" "$(BF /system/etc/qb_runtime.sh)"
QBS=00000000000000000000000000000000
check "... the same, but the copy isn't a stock version either: said" "yes" "$(BF /system/etc/qb_runtime.sh | grep -q "isn't a stock version" && echo yes)"
check "... and the check leaves no file behind" "" "$(ls -A "$T/ni/data/hmgapi" | grep qb-check || true)"
rm -rf "$E" "$T/ni/data/hmgapi/stock"

# after-nemesis.sh: HMG-API's own state, checked once after NEMESIS was removed
AN=$T/an; AD=$AN/data/hmgapi
an_setup() {
    rm -rf "$AN"; mkdir -p "$AN/system/bin" "$AN/system/xbin" "$AN/system/app" "$AN/system/lib" "$AN/system/framework" "$AN/system/etc" "$AD/state" "$AD/hook" "$AN/bin"
    cp lib.sh after-nemesis.sh "$AD/"
    printf "$EH"'stock' > "$AN/system/bin/app_process.hmgapi-stock"
    echo "$(md5sum < "$AN/system/bin/app_process.hmgapi-stock" | cut -c1-32) test stock build" > "$AD/stock.txt"
    printf "$EH"'wrapper app_process.hmgapi-stock' > "$AN/system/bin/app_process"
    for f in bin/hmgapid bin/lpatch lib/libhmgapi_hook.so framework/hmgapi-hook.jar; do echo "$f" > "$AN/system/$f"; done
    { echo "version 2.0.0"; for f in /system/bin/hmgapid /system/bin/lpatch /system/lib/libhmgapi_hook.so /system/framework/hmgapi-hook.jar; do echo "file $(md5sum < "$AN$f" | cut -c1-32) $f"; done
      echo "file $(md5sum < "$AN/system/bin/app_process" | cut -c1-32) /system/bin/app_process"; } > "$AD/installed.txt"
    for f in install-recovery.sh qb_runtime.sh; do printf '#!/system/bin/sh\n# HMGAPI_HOOK begin\n# HMGAPI_HOOK end\n' > "$AN/system/etc/$f"; done
    : > "$AD/hook/enable"
    printf '#!/bin/sh\necho Permissive\n' > "$AN/bin/getenforce"; chmod +x "$AN/bin/getenforce"
    cp "$T/bin/md5" "$AN/bin/md5"   # the unit's md5
}
AR() { env ROOT="$AN" PATH="$AN/bin:$PATH" $SH "$AD/after-nemesis.sh" > /dev/null 2>&1; }
ao() { cat "$AD/public/after-nemesis" 2>/dev/null; }
an_setup; : > "$AN/system/xbin/nemesis"
AR
check "after-nemesis: NEMESIS still there: remembered, and the app is told" "yes|result present" "$([ -f "$AD/state/nemesis.seen" ] && echo yes)|$(ao | grep '^result')"
check "... with the two ways out, nothing checked" "1 1 1 0" "$(ao | grep -c '^problem NEMESIS is on this head unit too') $(ao | grep -c 'Wipe NEMESIS') $(ao | grep -c 'HMG-API > Settings > Uninstall') $(ao | grep -c '^ok ')"
check "... the app can read it" "-rw-r--r--" "$(ls -l "$AD/public/after-nemesis" | cut -c1-10)"
check "... NEMESIS itself not touched" yes "$([ -f "$AN/system/xbin/nemesis" ] && echo yes)"
w1=$(ao | grep '^when'); sleep 1; AR
check "... still there at the next start: the file as it was, one line in install.log" "$w1|1" "$(ao | grep '^when')|$(grep -c 'NEMESIS is on the unit too' "$AD/install.log")"
rm "$AN/system/xbin/nemesis"; AR
check "... NEMESIS gone: everything checks out" "result ok" "$(ao | grep '^result')"
check "... each check listed (wrapper, stock copy, 2 boot lines, files, hooks)" "6" "$(ao | grep -c '^ok ')"
check "... the app can read it" "-rw-r--r--" "$(ls -l "$AD/public/after-nemesis" | cut -c1-10)"
check "... nothing left of the notice that NEMESIS is there" 0 "$(ao | grep -c 'on this head unit too' || true)"
check "... and it runs no more (the mark gone)" "no" "$([ -f "$AD/state/nemesis.seen" ] && echo yes || echo no)"
check "... the result in install.log" "yes" "$(grep -q 'after NEMESIS: ok' "$AD/install.log" && echo yes)"
: > "$AN/system/app/NEMESIS.apk"; AR
check "... NEMESIS installed again later (its app alone): said again, checked again once it's gone" "result present|yes" "$(ao | grep '^result')|$([ -f "$AD/state/nemesis.seen" ] && echo yes)"
an_setup; AR
check "after-nemesis: never had NEMESIS: nothing" "no" "$([ -f "$AD/public/after-nemesis" ] && echo yes || echo no)"
# NEMESIS's LivePatch script left at app_process, HMG-API's wrapper in .real
an_setup; : > "$AD/state/nemesis.seen"
mv "$AN/system/bin/app_process" "$AN/system/bin/app_process.real"
printf '#!/system/bin/sh\n# NEMESIS LivePatch\nexec /system/bin/app_process.real "$@"\n' > "$AN/system/bin/app_process"
AR
check "after-nemesis: a LivePatch script left: a leftover, named, not touched" "result leftovers|yes|yes" "$(ao | grep '^result')|$(ao | grep -q "^leftover NEMESIS's LivePatch script is still at /system/bin/app_process" && echo yes)|$(grep -q 'NEMESIS LivePatch' "$AN/system/bin/app_process" && echo yes)"
check "... the wrapper found in .real" "yes" "$(ao | grep -q '^ok app_process: HMG-API.s wrapper (/system/bin/app_process.real)' && echo yes)"
check "... checked again at the next start, so removing it clears the notice" "yes yes" "$([ -f "$AD/state/nemesis.seen" ] && echo yes || echo no) $([ -f "$AD/public/after-nemesis" ] && echo yes || echo no)"
w1=$(ao | grep '^when'); sleep 1; AR
check "... the same findings at the next start: the file as it was (a hidden notice stays hidden)" "$w1" "$(ao | grep '^when')"
mv "$AN/system/bin/app_process.real" "$AN/system/bin/app_process"; AR
check "... the script removed: ok now, a new notice, and it runs no more" "result ok|yes|no" "$(ao | grep '^result')|$([ "$(ao | grep '^when')" != "$w1" ] && echo yes)|$([ -f "$AD/state/nemesis.seen" ] && echo yes || echo no)"
# HMG-API's own state not right: each named
an_setup; : > "$AD/state/nemesis.seen"
printf '#!/system/bin/sh\nnemesis watchdog\n' > "$AN/system/etc/install-recovery.sh"
echo changed > "$AN/system/bin/hmgapid"; rm -f "$AD/hook/enable"
printf "$EH"'other' > "$AN/system/bin/app_process.hmgapi-stock"
AR
check "after-nemesis: boot line gone, a file changed, hooks off, stock copy unknown: 4 problems" "4" "$(ao | grep -c '^problem ')"
check "... the boot script named" "yes" "$(ao | grep -q "^problem HMG-API's boot line is missing from /system/etc/install-recovery.sh" && echo yes)"
check "... the changed file named" "yes" "$(ao | grep -q '^problem changed or missing since HMG-API installed them: /system/bin/hmgapid\.' && echo yes)"
check "... NEMESIS's own lines: a note (they do nothing now)" "yes" "$(ao | grep -q "^note NEMESIS's lines are still in /system/etc/install-recovery.sh" && echo yes)"
check "... HMG-API's own state not right: checked again at the next start" "yes" "$([ -f "$AD/state/nemesis.seen" ] && echo yes)"
# hook/disable (an uninstall that didn't finish leaves it): a problem, named as what it is
an_setup; : > "$AD/state/nemesis.seen"; : > "$AD/hook/disable"
AR
check "after-nemesis: hook/disable there: a problem, result problems" "result problems|yes|1" "$(ao | grep '^result')|$(ao | grep -q "^problem hooks are off: /data/hmgapi/hook/disable is there (an uninstall that didn't finish" && echo yes)|$(ao | grep -c '^problem ')"
check "... checked again" "yes" "$([ -f "$AD/state/nemesis.seen" ] && echo yes || echo no)"
rm -f "$AD/hook/disable"
# the boot guard tripped (#429: hook/tripped, hook/enable kept): never "hooks on"
an_setup; : > "$AD/state/nemesis.seen"; echo "row 6 2" > "$AD/hook/tripped"
AR
check "after-nemesis: a tripped boot guard: a problem, not hooks on" "result problems|yes|no" "$(ao | grep '^result')|$(ao | grep -q '^problem hooks are off: the boot guard turned them off' && echo yes)|$(ao | grep -q '^ok hooks on' && echo yes || echo no)"
check "... checked again, so the reset clears it" "yes" "$([ -f "$AD/state/nemesis.seen" ] && echo yes || echo no)"
rm -f "$AD/hook/tripped"; AR
check "... reset: hooks on, result ok" "result ok|yes" "$(ao | grep '^result')|$(ao | grep -q '^ok hooks on' && echo yes)"
# harmless leftovers and SELinux: notes, still ok
an_setup; : > "$AD/state/nemesis.seen"; mkdir -p "$AN/data/nemesis"; echo '# NEMESIS_QB_HOOK' >> "$AN/system/etc/qb_runtime.sh"
printf '#!/bin/sh\necho Enforcing\n' > "$AN/bin/getenforce"
AR
check "after-nemesis: /data/nemesis, NEMESIS's qb hook, Enforcing: notes, result ok" "result ok 3" "$(ao | grep '^result') $(ao | grep -c '^note ')"

# progress (lib.sh): the file the HMG-API app's progress screen reads, and when the screen is started
PR=$T/pr; rm -rf "$PR"; mkdir -p "$PR/bin" "$PR/root/data/hmgapi"
PF=$PR/root/data/hmgapi/public/progress
# stand-ins: getprop (Android up?), service (the stock gear reading), am (calls logged), hmgapid (its gear reading)
mkstub() { printf '#!/bin/sh\n%s\n' "$2" > "$PR/bin/$1"; chmod +x "$PR/bin/$1"; }
mkstub getprop 'cat '"$PR"'/boot 2>/dev/null'
mkstub service 'cat '"$PR"'/gear 2>/dev/null'
mkstub am 'echo "am $*" >> '"$PR"'/am.log'
mkstub md5 '[ -f "$1" ] || exit 1; set -- $(md5sum "$1"); echo "$1 $2"'
# a framework whose gear transaction is checked (lib.sh GEAR_BUILDS): the stock reading is asked
mkdir -p "$PR/root/system/framework"; echo "a checked build's framework" > "$PR/root/system/framework/automotive.odex"
PRGEAR=$(md5sum < "$PR/root/system/framework/automotive.odex" | cut -c1-32)
# a stock app_process: the next start runs a zygote (progress_end offers the restart)
mkdir -p "$PR/root/system/bin"; printf "$EH"'stock' > "$PR/root/system/bin/app_process"
PG() { env ROOT="$PR/root" LOG="$PR/log" HMGAPI_TEST_SHOW=1 HMGAPI_SOURCE=usb VERSION=2.0.0 GEAR_BUILDS="$PRGEAR" PATH="$PR/bin:$PATH" D="$PR/root/data/hmgapi" \
       $SH -c ". $PWD/lib.sh; D=$PR/root/data/hmgapi; $*" > /dev/null 2>&1; }
val() { while IFS='=' read -r k v; do [ "$k" = "$1" ] && { echo "$v"; return; }; done < "$PF"; }
echo 1 > "$PR/boot"; echo "Result: Parcel(00000000 00000001   '........')" > "$PR/gear"; mkdir -p "$PR/root/data/data/hmgapi.app"
PG 'progress_begin install 6; progress 2 "Saving stock copies"'
check "progress: begun, at step 2 of 6" "install 2 6 running Saving stock copies usb 2.0.0" "$(val op) $(val step) $(val steps) $(val state) $(val text) $(val source) $(val version)"
mode() { set -- $(ls -ld "$1"); echo "${1%[.+@]}"; }   # not stat -c: macOS
check "... the app can read it (public 755, the file 644, /data/hmgapi 711)" "drwxr-xr-x -rw-r--r-- drwx--x--x" "$(mode "${PF%/*}") $(mode "$PF") $(mode "$PR/root/data/hmgapi")"
check "... Android up, the app there, in P: the screen started" "am start -n hmgapi.app/.ProgressActivity|1" "$(cat "$PR/am.log" | tr '\n' '|')$(val shown)"
check "... each step logged" "[2/6] Saving stock copies" "$(grep '^\[' "$PR/log")"
PG 'progress_begin install 6; progress 6 "Installing the app"; progress_end done "HMG-API 2.0.0 installed." auto'
check "progress_end done: the last step, the result and who restarts" "6 done HMG-API 2.0.0 installed. auto" "$(val step) $(val state) $(val result) $(val restart)"
check "... no recovery line unless the USB-entry agent asks" "" "$(val recovery)"
check "... and no lost line with a zygote to start" "" "$(val lost)"
# the next start would run no zygote (#397's window): progress_end offers no restart, says why
mv "$PR/root/system/bin/app_process" "$PR/stock-app_process"
printf "$EH"'wrapper app_process.hmgapi-stock' > "$PR/root/system/bin/app_process"
PG 'progress_begin uninstall 6; progress_end done "HMG-API uninstalled." owner'
check "progress_end, HMG-API's wrapper with no stock copy: no restart, lost says why" "done no /system/bin/app_process is HMG-API's wrapper with no stock app_process it can run (https://github.com/Open-HMG/HMG-API/issues/397)" "$(val state) $(val restart) $(val lost)"
check "... and the log says don't restart" yes "$(grep -q "don't restart the head unit: /system/bin/app_process is HMG-API's wrapper" "$PR/log" && echo yes)"
PG 'progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." auto'
check "... the DSP stick's auto restart too" "no" "$(val restart)"
rm "$PR/root/system/bin/app_process"
PG 'progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." owner'
check "... no app_process at all: no restart" "no yes" "$(val restart) $([ -n "$(val lost)" ] && echo yes)"
PG 'progress_begin install 6; progress 3 "Putting files"; progress_end failed "stopped" no'
check "... a failed end (no restart asked) isn't checked" "" "$(val lost)"
mv "$PR/stock-app_process" "$PR/root/system/bin/app_process"
PG 'progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." owner'
check "... the stock one back: the restart is offered again, no lost line" "owner|" "$(val restart)|$(val lost)"
# boot.sh's don't-restart notice from before a repair: gone once the next start runs a zygote
RL=$PR/root/data/hmgapi/public/restart-lost RN=$PR/root/data/hmgapi/public/restart-needed
mv "$PR/root/system/bin/app_process" "$PR/stock-app_process"
printf "$EH"'wrapper app_process.hmgapi-stock' > "$PR/root/system/bin/app_process"
echo "not restarting: Android may not start again" > "$RL"
PG 'progress_begin install 6; progress 3 "Putting files"; progress_end failed "stopped" no'
check "the don't-restart notice: kept while the next start would still run no zygote" yes "$([ -f "$RL" ] && echo yes)"
check "... and no Restart needed" no "$([ -f "$RN" ] && echo yes || echo no)"
mv "$PR/stock-app_process" "$PR/root/system/bin/app_process"
PG 'progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." owner'
check "... gone after a repair, the restart offered" "no owner" "$([ -f "$RL" ] && echo yes || echo no) $(val restart)"
check "... and Restart needed back, for the app to read (644), should the owner pick Later" "yes -rw-r--r--" "$([ -f "$RN" ] && echo yes || echo no) $(mode "$RN")"
rm -f "$RN"
echo "not restarting: Android may not start again" > "$RL"
PG 'progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." no'
check "... gone with a zygote to start even when no restart is asked" no "$([ -f "$RL" ] && echo yes || echo no)"
check "... Restart needed back then too (boot.sh's restart is still owed)" yes "$([ -f "$RN" ] && echo yes || echo no)"
PG 'progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." owner'
check "... and no notice to clear: Restart needed left as it was" yes "$([ -f "$RN" ] && echo yes || echo no)"
rm -f "$RN"
PG 'progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." owner'
check "... nor written when there was no don't-restart notice" no "$([ -f "$RN" ] && echo yes || echo no)"
PG 'HMGAPI_RECOVERY_ARMED=1; progress_begin install 6; progress_end done "HMG-API 2.0.0 installed." owner'
check "HMGAPI_RECOVERY_ARMED=1 (the USB-entry agent found a recovery boot): recovery=armed, done" "armed done" "$(val recovery) $(val state)"
PG 'progress_begin update 6; progress 3 "Putting files"; fail "can'"'"'t remount /system rw"' || true
check "fail(): the screen says failed, with the reason, at the step it was" "update failed can't remount /system rw 3" "$(val op) $(val state) $(val result) $(val step)"
: > "$PR/am.log"; echo "Result: Parcel(00000000 00000000   '........')" > "$PR/gear"
PG 'progress_begin install 6'
check "not in P (the stock reading): the screen isn't started" "|" "$(cat "$PR/am.log")|$(val shown)"
check "... and the log says why" "yes" "$(grep -q "not shown (the car isn't in P" "$PR/log" && echo yes)"
: > "$PR/gear"; mkdir -p "$PR/root/system/bin"
printf '#!/bin/sh\necho "gear.park 1"\n' > "$PR/root/system/bin/hmgapid"; chmod +x "$PR/root/system/bin/hmgapid"
PG 'progress_begin install 6'
check "no stock reading, HMG-API's says P: started" "yes" "$(grep -q ProgressActivity "$PR/am.log" && echo yes)"
: > "$PR/am.log"; printf '#!/bin/sh\necho "gear.park 0"\n' > "$PR/root/system/bin/hmgapid"
PG 'progress_begin install 6'
check "no stock reading, HMG-API's says not P: not started" "" "$(cat "$PR/am.log")"
rm "$PR/root/system/bin/hmgapid"
PG 'progress_begin install 6'
check "no reading at all: never taken for P, not started" "" "$(cat "$PR/am.log")"
echo "Result: Parcel(00000000 00000001   '........')" > "$PR/gear"; echo 0 > "$PR/boot"
PG 'progress_begin install 6'
check "Android not up: not started" "" "$(cat "$PR/am.log")"
echo 1 > "$PR/boot"; rmdir "$PR/root/data/data/hmgapi.app"
PG 'progress_begin install 6'
check "the app not installed yet (a first install): not started" "" "$(cat "$PR/am.log")"
mkdir -p "$PR/root/data/data/hmgapi.app"
PG 'progress_begin install 6; progress_show'
check "... progress_show once it is (after the app install): started" "yes" "$(grep -q ProgressActivity "$PR/am.log" && echo yes)"

# boot.sh: an apply that was cut off (or a trial) is rolled back, then one restart, in the
# background once the car is parked (never holding the boot). A recover that fails part-way
# keeps its journal, so restarting on it would loop.
mkdir -p "$T/system/bin" "$D/public"
cat > "$T/system/bin/hmgapid" <<EOF
#!/bin/sh
echo "\$*" >> "$T/hmgapid.calls"
case "\$1" in
    vehicle) cat "$T/vehicle.out" 2>/dev/null || echo "the vehicle service isn't running (yet)"; exit 0 ;;
    reboot) r=\$(cat "$T/reboot.rc" 2>/dev/null || echo 0)
            [ "\$r" = 78 ] && echo "not restarting: Android may not start again as the head unit is now (test)"
            [ "\$r" = 77 ] && echo "not restarting: an HMG-API install or uninstall is running (test)"
            exit \$r ;;
    binds) exit \$(cat "$T/binds.rc" 2>/dev/null || echo 0) ;;
esac
# release-held: held.rc's code, then held.rc.next's from the next call on
if [ "\$1 \$2" = "engine release-held" ]; then
    r=\$(cat "$T/held.rc" 2>/dev/null || echo 0); [ -f "$T/held.rc.next" ] && mv "$T/held.rc.next" "$T/held.rc"
    exit \$r
fi
[ "\$1 \$2" = "engine recover" ] || exit 0
cat "$T/recover.out"
exit \$(cat "$T/recover.rc")
EOF
chmod +x "$T/system/bin/hmgapid"
# toolbox's log (none off the car), as a stand-in: what HMG-API's log would get goes to log.calls
mkdir -p "$T/logbin"; printf '#!/bin/sh\necho "$*" >> "%s/log.calls"\n' "$T" > "$T/logbin/log"; chmod +x "$T/logbin/log"
# the car: gear.park, power, parked (what hmgapid's vehicle reading answers)
car() { printf 'gear.park %s\npower %s\nparked %s\n' "$1" "$2" "$3" > "$T/vehicle.out"; }
BOOT() { rm -f "$T/hmgapid.calls"; : > "$D/state/journal.json"; printf '%s\n' "$1" > "$T/recover.out"; echo "$2" > "$T/recover.rc"
         env PATH="$T/logbin:$PATH" ROOT="$T" HMGAPI_PARK_POLL=1 HMGAPI_PARK_TRIES=${TRIES:-60} HMGAPI_PARK_HOLD=${HOLD:-120} $SH "$PWD/boot.sh" > "$T/boot.out" 2>&1
         unset TRIES HOLD; }   # macOS's sh (bash 3.2) keeps X=1 of "X=1 BOOT" set after the function: not for the next case
calls() { [ ! -f "$T/hmgapid.calls" ] || tr '\n' '|' < "$T/hmgapid.calls"; }
# the calls but the readings
once() { [ ! -f "$T/hmgapid.calls" ] || grep -v '^vehicle' "$T/hmgapid.calls" | tr '\n' '|'; }
# until the background wait has restarted or given up (15 s at most)
settled() {
    i=0
    while [ $i -lt 30 ]; do
        grep -q 'restarting$' "$T/boot.out" 2>/dev/null && grep -q '^reboot' "$T/hmgapid.calls" 2>/dev/null && return
        grep -q 'not restarting' "$T/boot.out" 2>/dev/null && return
        sleep 0.5; i=$((i + 1))
    done
}

car 1 logic_on 0
BOOT "rolled back /system/app/A.apk
unfinished apply rolled back" 0
settled
check "boot: an unfinished apply rolled back: one restart, with the car off in P" "engine recover|reboot|" "$(once)"
check "... after reading the car" "vehicle gear.park power parked" "$(grep -m1 '^vehicle' "$T/hmgapid.calls")"
check "... the app told a restart is coming" "yes" "$([ -f "$D/public/restart-needed" ] && echo yes || echo no)"
BOOT "trial undone" 0
settled
check "boot: a waiting trial undone: one restart" "engine recover|reboot|" "$(once)"

# driving (not in P): boot.sh ends at once, and the restart waits
car 0 on 0
t0=$(date +%s)
BOOT "unfinished apply rolled back" 0
check "boot: driving: boot.sh doesn't wait for the car" "yes" "$([ $(( $(date +%s) - t0 )) -lt 3 ] && echo yes || echo no)"
sleep 2
check "... no restart while not in P" "engine recover|" "$(once)"
# just switched on, in P: the driver may reverse next, so still no restart
car 1 on 0
sleep 2
check "... none in P with the car on either" "engine recover|" "$(once)"
car 1 on 1
settled
check "... the restart once HMG-API's parked state is on" "engine recover|reboot|" "$(once)"

# hmgapid refuses (shifted out of P in between): waits again, then restarts
car 1 logic_on 0
echo 75 > "$T/reboot.rc"
BOOT "unfinished apply rolled back" 0
i=0; while [ $i -lt 20 ] && ! grep -q "didn't restart" "$T/boot.out"; do sleep 0.5; i=$((i + 1)); done
echo 0 > "$T/reboot.rc"
i=0; while [ $i -lt 20 ] && [ "$(grep -c '^reboot' "$T/hmgapid.calls")" -lt 2 ]; do sleep 0.5; i=$((i + 1)); done
check "boot: hmgapid's reboot refused: tried again" "2" "$(grep -c '^reboot' "$T/hmgapid.calls")"
sleep 1

# hmgapid refuses because an install or uninstall is running (77): waits for it, then restarts
echo 77 > "$T/reboot.rc"
BOOT "unfinished apply rolled back" 0
i=0; while [ $i -lt 20 ] && [ "$(grep -c '^reboot' "$T/hmgapid.calls")" -lt 2 ]; do sleep 0.5; i=$((i + 1)); done
check "boot: an install or uninstall running (77): keeps waiting" "yes|yes no" "$([ "$(grep -c '^reboot' "$T/hmgapid.calls")" -ge 2 ] && echo yes)|$([ -f "$D/public/restart-needed" ] && echo yes) $([ -f "$D/public/restart-lost" ] && echo yes || echo no)"
check "... boot.log says why" yes "$(grep -q 'not restarting: an HMG-API install or uninstall is running (test) (exit 77): waiting again' "$T/boot.out" && echo yes)"
n=$(grep -c '^reboot' "$T/hmgapid.calls"); echo 0 > "$T/reboot.rc"
i=0; while [ $i -lt 20 ] && [ "$(grep -c '^reboot' "$T/hmgapid.calls")" -le "$n" ]; do sleep 0.5; i=$((i + 1)); done
sleep 2; n2=$(grep -c '^reboot' "$T/hmgapid.calls"); sleep 2
check "... and restarts once it has finished, once" "yes $n2" "$([ "$n2" -gt "$n" ] && echo yes) $(grep -c '^reboot' "$T/hmgapid.calls")"

# hmgapid refuses because the next start would run no zygote (78, #397's window): no retry, and
# the app's notice says not to restart instead of "Restart needed"
car 1 logic_on 1
echo 78 > "$T/reboot.rc"
BOOT "unfinished apply rolled back" 0
settled; sleep 3
echo 0 > "$T/reboot.rc"
check "boot: hmgapid refuses with 78: one try, no retry" "1" "$(grep -c '^reboot' "$T/hmgapid.calls")"
check "... the Restart needed notice gone" "no" "$([ -f "$D/public/restart-needed" ] && echo yes || echo no)"
check "... the don't-restart notice, with hmgapid's reason" yes "$(grep -q 'Android may not start again as the head unit is now' "$D/public/restart-lost" 2>/dev/null && echo yes || echo no)"
check "... and boot.log says it" yes "$(grep -q 'not restarting: Android may not start again' "$T/boot.out" && echo yes || echo no)"
rm -f "$D/state/journal.json"
env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
check "... gone at the next start" "no" "$([ -f "$D/public/restart-lost" ] && echo yes || echo no)"

# no power status: in P for HMGAPI_PARK_HOLD seconds in a row
car 1 - 0
HOLD=2 BOOT "unfinished apply rolled back" 0
settled
check "boot: no power status: a restart once in P for a while" "engine recover|reboot|" "$(once)"

# no gear reading at all: no restart, and the app asks the owner
rm -f "$T/vehicle.out"
TRIES=2 BOOT "unfinished apply rolled back" 0
settled
check "boot: no gear reading: no restart" "engine recover|" "$(once)"
check "... the notice left for the app" "1" "$(grep -c 'left to the owner' "$D/public/restart-needed" 2>/dev/null)"
rm -f "$D/state/journal.json"
env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
check "... gone at the next start" "no" "$([ -f "$D/public/restart-needed" ] && echo yes || echo no)"

BOOT "nothing to recover" 0
check "boot: nothing rolled back: no restart" "engine recover|" "$(once)"
rm -f "$T/log.calls"
BOOT "rolled back /system/app/A.apk
engine error: java.io.IOException: No space left on device" 1
check "boot: recover failed part-way (journal kept): no restart, or it would restart at every start" "engine recover|" "$(once)"
check "... and boot.log says so" "1" "$(grep -c "recover didn't finish" "$T/boot.out")"
check "... and HMG-API's log, as a warning" "-p w -t HMG-API boot: recover didn't finish (exit 1, see $D/recover.log): not restarting, tried again at the next start" "$(cat "$T/log.calls" 2>/dev/null)"
rm -f "$T/log.calls"
rm -f "$D/state/journal.json"; rm -f "$T/hmgapid.calls"
env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1; wait
check "boot: no journal: recover isn't run" "" "$(calls)"
# apps an apply stopped and never started again (a power cut mid-apply): once Android is up, release-held
mkdir -p "$T/fakebin"; printf '#!/bin/sh\necho 1\n' > "$T/fakebin/getprop"; chmod +x "$T/fakebin/getprop"
echo com.example.gpm > "$D/state/held.txt"; rm -f "$T/hmgapid.calls"
env ROOT="$T" PATH="$T/fakebin:$PATH" $SH "$PWD/boot.sh" > /dev/null 2>&1
n=0; until grep -q release-held "$T/hmgapid.calls" 2>/dev/null || [ $n -ge 50 ]; do sleep 0.1; n=$((n + 1)); done
check "boot: apps left held: engine release-held once Android is up (no recover without a journal)" "engine release-held|" "$(calls)"
# ... failing (those apps stay off: GPM, DiPO, iAP2, navigation): once more a minute on
# (HMGAPI_HELD_RETRY), then HMG-API's log, as an error, and public/held-failed for the app
BH() { rm -f "$T/hmgapid.calls" "$T/log.calls"; env ROOT="$T" PATH="$T/logbin:$T/fakebin:$PATH" HMGAPI_HELD_RETRY=0 $SH "$PWD/boot.sh" > /dev/null 2>&1; }
until_() { n=0; until eval "$1" || [ $n -ge 100 ]; do sleep 0.1; n=$((n + 1)); done; }
echo 1 > "$T/held.rc"; rm -f "$D/public/held-failed"
BH; until_ '[ -s "$T/log.calls" ]'
check "boot: release-held fails: tried twice" "engine release-held|engine release-held|" "$(calls)"
check "... HMG-API's log says which apps stay off, as an error" "-p e -t HMG-API boot: apps HMG-API stopped while their files changed are still off: com.example.gpm. Starting them again failed twice (exit 1; $D/held.log says why); the next start tries again" "$(cat "$T/log.calls")"
check "... public/held-failed for the app, readable, the same words" "-rw-r--r-- yes" "$(ls -l "$D/public/held-failed" | cut -c1-10) $(grep -q '^apps HMG-API stopped while their files changed are still off: com.example.gpm\.' "$D/public/held-failed" && echo yes)"
check "... and held.log has the first failure" yes "$(grep -q "release-held didn't finish (exit 1): once more in a minute" "$D/held.log" && echo yes)"
# failing once, then started: no notice, and an old one goes
echo 1 > "$T/held.rc"; echo 0 > "$T/held.rc.next"
BH; until_ '[ ! -f "$D/public/held-failed" ]'
check "boot: release-held fails once, then starts them: tried twice" "engine release-held|engine release-held|" "$(calls)"
check "... the notice gone" no "$([ -f "$D/public/held-failed" ] && echo yes || echo no)"
check "... nothing in HMG-API's log" "" "$(cat "$T/log.calls" 2>/dev/null)"
rm -f "$T/held.rc" "$D/state/held.txt"
# Android settings recover couldn't put back (Android not up yet): the same step, once it is
echo '{"global/x": {"value": "1"}}' > "$D/state/settings-pending.json"
BH; until_ 'grep -q release-held "$T/hmgapid.calls" 2>/dev/null'
check "boot: settings waiting for Android: engine release-held once it's up" "engine release-held|" "$(calls)"
echo 4 > "$T/held.rc"; BH; until_ '[ -s "$T/log.calls" ]'
check "... failing: tried twice, a warning, no notice of apps that are off" "engine release-held|engine release-held||no" "$(calls)|$([ -f "$D/public/held-failed" ] && echo yes || echo no)"
check "... saying what waits" "-p w -t HMG-API boot: a mod's Android settings aren't back yet (exit 4, see $D/held.log): tried again at the next start" "$(cat "$T/log.calls" 2>/dev/null)"
rm -f "$D/state/settings-pending.json" "$T/held.rc"
# nothing held at the next start: an old notice goes
echo old > "$D/public/held-failed"
env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
check "boot: nothing held: an old held-failed notice gone" no "$([ -f "$D/public/held-failed" ] && echo yes || echo no)"
# mods' binds that didn't all go in: HMG-API's log, as a warning (hmgapid binds exits 1)
echo "x /system/a /data/b" > "$D/state/binds.txt"; echo 1 > "$T/binds.rc"; rm -f "$T/log.calls"
env ROOT="$T" PATH="$T/logbin:$PATH" $SH "$PWD/boot.sh" > /dev/null 2>&1; until_ '[ -s "$T/log.calls" ]'
check "boot: binds failed: HMG-API's log says so" "-p w -t HMG-API boot: mods' binds didn't all go in (exit 1): see $D/binds.log" "$(cat "$T/log.calls" 2>/dev/null)"
echo 0 > "$T/binds.rc"; rm -f "$T/log.calls" "$T/hmgapid.calls"
env ROOT="$T" PATH="$T/logbin:$PATH" $SH "$PWD/boot.sh" > /dev/null 2>&1; until_ 'grep -q "^binds" "$T/hmgapid.calls" 2>/dev/null'; sleep 0.3
check "... binds that went in: nothing there" "" "$(cat "$T/log.calls" 2>/dev/null)"
rm -f "$D/state/binds.txt" "$T/binds.rc"
# an install cut off (a power cut): its progress file still says running
mkdir -p "$D/public"
pg() { printf 'op=install\nversion=2.0.0\nstep=3\nsteps=6\ntext=Putting files on /system\nstate=%s\nresult=\nrestart=no\nsource=usb\npid=4242\nshown=1\n' "$1" > "$D/public/progress"; }
pgb() { printf 'op=install\nstep=3\ntext=Put \\back a\\c b=c\nstate=running\nresult=\nrestart=owner\n' > "$D/public/progress"; }
pgv() { while IFS='=' read -r k v; do [ "$k" = "$1" ] && echo "$v"; done < "$D/public/progress"; }
pg running; env ROOT="$T" $SH "$PWD/boot.sh" > "$T/boot.out" 2>&1
check "boot: a progress file left running by a cut-off install: marked failed" "failed no" "$(pgv state) $(pgv restart)"
check "... saying it was cut off, run it again" "yes" "$(pgv result | grep -q 'cut off before it finished' && echo yes)"
check "... the step it stopped at kept for the screen" "3 Putting files on /system" "$(pgv step) $(pgv text)"
check "... readable by the app" "-rw-r--r--" "$(ls -l "$D/public/progress" | cut -c1-10)"
pg done; env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
check "boot: a finished one is left alone" "done" "$(pgv state)"
pgb; env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
# grep -F -x reads the file itself: echo (pgv, check's own output) would expand the backslashes in dash
check "boot: the lines it doesn't change come through byte for byte (backslashes, a second =)" "1 failed no" \
    "$(grep -c -F -x 'text=Put \back a\c b=c' "$D/public/progress") $(pgv state) $(pgv restart)"
check "... one line per key, nothing left beside it" "1 1 1 no" "$(grep -c '^state=' "$D/public/progress") $(grep -c '^result=' "$D/public/progress") $(grep -c '^restart=' "$D/public/progress") $([ -e "$D/public/progress.new" ] && echo yes || echo no)"
# the install lock, without /proc: a lock being taken (no pid yet) is left alone; one whose
# holder is gone (no such pid) doesn't keep a stale file running
mkdir -p "$T/dev/.hmgapi-install"
pg running; env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
check "boot: the install lock being taken (no pid yet): left running" "running" "$(pgv state)"
echo 999999999 > "$T/dev/.hmgapi-install/pid"
env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
check "boot: a lock whose holder is gone: marked failed" "failed" "$(pgv state)"
rm -rf "$T/dev/.hmgapi-install"
if [ -d /proc/$$ ]; then
    sh -c 'sleep 30; :' x-install.sh & HOLDER=$!
    mkdir -p "$T/dev/.hmgapi-install"; echo $HOLDER > "$T/dev/.hmgapi-install/pid"
    pg running; env ROOT="$T" $SH "$PWD/boot.sh" > /dev/null 2>&1
    check "boot: one that holds the install lock right now: left running" "running" "$(pgv state)"
    kill $HOLDER; wait $HOLDER 2>/dev/null || :; rm -rf "$T/dev/.hmgapi-install"
else
    echo "skip  boot: a progress file whose install is running (no /proc here)"
fi
rm -f "$D/public/progress"


# boot.sh, once after an install: opens the app (open.sh) when Android is up, the app is
# installed and, with a gear reading, the car is in P. Then never again.
mkdir -p "$T/bin"
cat > "$T/bin/getprop" <<EOF
#!/bin/sh
cat "$T/boot_completed" 2>/dev/null
EOF
chmod +x "$T/bin/getprop"
cat > "$T/system/bin/hmgapid" <<EOF
#!/bin/sh
echo "\$*" >> "$T/hmgapid.calls"
[ "\$1 \$2 \$3" = "vehicle gear.park power" ] && { cat "$T/vehicle.out" 2>/dev/null; exit 0; }   # restart_when_parked's
[ "\$1 \$2" = "engine recover" ] && cat "$T/recover.out" 2>/dev/null
[ "\$1 \$2" = "vehicle gear.park" ] && cat "$T/gear" 2>/dev/null
exit 0
EOF
echo 'echo opened >> "$ROOT/opened"' > "$D/open.sh"
# boot.sh leaves the job running: wait for its last line (opened, or given up), or 30 s with no flag
OB() {
    rm -f "$T/opened" "$D/open-once.log"
    env PATH="$T/bin:$PATH" ROOT="$T" HMGAPI_TEST_STEP=0.1 HMGAPI_TEST_TRIES=${1:-20} HMGAPI_TEST_SETTLE=${SETTLE:-0} $SH "$PWD/boot.sh" > /dev/null 2>&1; wait
    unset SETTLE   # as in BOOT
    [ -f "$D/state/open-once" ] || return 0
    i=0; while [ $i -lt 300 ] && ! grep -q -e "open-once: opened" -e "next start" "$D/open-once.log" 2>/dev/null; do sleep 0.1; i=$((i + 1)); done
    sleep 0.3
}
opened() { [ -f "$T/opened" ] && wc -l < "$T/opened" | tr -d ' ' || echo 0; }
echo 1 > "$T/boot_completed"; rm -f "$T/gear"
: > "$D/state/open-once"; OB 10
check "open-once: Android up, no gear reading at all: not opened (never taken for P)" "0 yes" "$(opened) $([ -f "$D/state/open-once" ] && echo yes || echo no)"
# the car's own system service (lib.sh stock_gear_park, #489) when the vehicle service gives nothing
cp "$D/lib.sh" "$T/lib.keep" 2>/dev/null || true
printf 'stock_gear_park() { cat %s/stockgear 2>/dev/null; }\n' "$T" > "$D/lib.sh"
echo 0 > "$T/stockgear"; OB 10
check "open-once: no vehicle reading, the car's service says not in P: not opened" "0" "$(opened)"
echo 1 > "$T/stockgear"; OB
check "open-once: no vehicle reading, the car's service says P: opened" "1" "$(opened)"
check "... once: the flag is gone" "no" "$([ -f "$D/state/open-once" ] && echo yes || echo no)"
OB
check "... and not at the next start" "0" "$(opened)"
: > "$D/state/open-once"; echo "gear.park 0" > "$T/gear"; echo 1 > "$T/stockgear"; OB 10
check "open-once: the vehicle service says not in P: not opened, whatever the other says" "0" "$(opened)"
rm -f "$T/stockgear" "$D/lib.sh" "$D/state/open-once"; [ -f "$T/lib.keep" ] && mv "$T/lib.keep" "$D/lib.sh"; rm -f "$T/gear"
: > "$D/state/open-once"; echo "gear.park 0" > "$T/gear"; OB 10
check "open-once: not in P: not opened" "0" "$(opened)"
check "... the flag kept for the next start" "yes" "$([ -f "$D/state/open-once" ] && echo yes || echo no)"
echo "gear.park 1" > "$T/gear"; OB
check "open-once: in P: opened" "1" "$(opened)"
: > "$D/state/open-once"; rm -f "$T/gear"; echo 0 > "$T/boot_completed"; OB 10
check "open-once: Android not up: not opened, kept" "0 yes" "$(opened) $([ -f "$D/state/open-once" ] && echo yes || echo no)"
echo 1 > "$T/boot_completed"; mkdir -p "$D/public"; : > "$D/public/HmgApi.apk"; OB 10
check "open-once: the app's own install still waiting: not opened" "0" "$(opened)"
rm -f "$D/public/HmgApi.apk" "$D/state/open-once"
# P when Android and the app are ready, out of P before the 20 s are up: P is checked after
# the wait, right before opening, so the app doesn't open over a moving car
: > "$D/state/open-once"; echo "gear.park 1" > "$T/gear"
( sleep 0.5; echo "gear.park 0" > "$T/gear" ) & SETTLE=2 OB 10; wait
check "open-once: in P at first, out of P during the 20 s wait: not opened" "0" "$(opened)"
check "... the flag kept" "yes" "$([ -f "$D/state/open-once" ] && echo yes || echo no)"
# open.sh fails (am start refused, the app not installable): the flag stays for the next start
echo "gear.park 1" > "$T/gear"; mv "$D/open.sh" "$T/open.keep"; echo 'echo tried >> "$ROOT/tried"; exit 1' > "$D/open.sh"
rm -f "$T/tried"; OB 10
check "open-once: open.sh fails: the flag kept for the next start" "1 yes" "$(cat "$T/tried" 2>/dev/null | wc -l | tr -d ' ') $([ -f "$D/state/open-once" ] && echo yes || echo no)"
check "... and the log says so" "1" "$(grep -c 'open.sh failed' "$D/open-once.log")"
mv "$T/open.keep" "$D/open.sh"; rm -f "$D/state/open-once" "$T/gear" "$T/tried"

# boot.sh, the boot guard turned the hooks off (no tile, no star key choice): the app opened once
# per trip through the same path, or the car's toast when it can't be. The job stays while the
# hooks are on (hook/enable), so each case ends with GEND.
mkdir -p "$D/hook"
printf '#!/bin/sh\necho "$*" >> "%s/am.calls"\n' "$T" > "$T/bin/am"
printf '#!/bin/sh\n[ ! -f "%s/pm_up" ] || echo "package:/system/framework/framework-res.apk"\n' "$T" > "$T/bin/pm"
chmod +x "$T/bin/am" "$T/bin/pm"; : > "$T/pm_up"
GB() {   # one start; waits for the log line $1 (15 s), or, with none, 1.5 s
    rm -f "$T/opened" "$T/am.calls" "$D/open-once.log"
    env PATH="$T/bin:$PATH" ROOT="$T" HMGAPI_TEST_STEP=0.1 HMGAPI_TEST_TRIES=${TRIES:-20} HMGAPI_TEST_SETTLE=0 HMGAPI_TEST_WATCH=0.1 HMGAPI_TEST_UNREAD=${UNREAD:-60} $SH "$PWD/boot.sh" > /dev/null 2>&1
    unset TRIES UNREAD   # as in BOOT
    glog "$1"
}
glog() { i=0; if [ -z "$1" ]; then sleep 1.5; else while [ $i -lt 150 ] && ! grep -q -e "$1" "$D/open-once.log" 2>/dev/null; do sleep 0.1; i=$((i + 1)); done; sleep 0.5; fi; }
GEND() { rm -f "$D/hook/enable"; sleep ${1:-0.6}; : > "$D/hook/enable"; }   # the job ends, as after an uninstall
toasts() { cat "$T/am.calls" 2>/dev/null | grep -c TOAST; }
toasted() { grep -q -F "$1" "$T/am.calls" 2>/dev/null && echo yes || echo no; }
told() { [ -f "$D/state/guard-told" ] && echo yes || echo no; }
rm -f "$D/state/open-once" "$D/state/guard-told"; : > "$D/hook/enable"; echo 0 > "$D/hook/starts"; echo "gear.park 1" > "$T/gear"
GB; check "guard: hooks on: nothing opened, no toast" "0 0" "$(opened) $(toasts)"; GEND
echo "row 6 0" > "$D/hook/tripped"
GB "open-once: opened"; check "guard: tripped before this start, in P: the app opened, once" "1 0 yes" "$(opened) $(toasts) $(told)"; GEND
GB; check "... not again at the next start" "0 0" "$(opened) $(toasts)"; GEND
rm -f "$D/hook/tripped"
GB; check "... reset: the next trip is a new one" "0 no" "$(opened) $(told)"
echo "boot 3 3" > "$D/hook/tripped"
glog "open-once: opened"; check "guard: tripped in the middle of this boot (a crash loop): the app opened, once" "1 yes" "$(opened) $(told)"; GEND
rm -f "$D/state/guard-told" "$D/hook/tripped" "$T/pm_up"
GB; echo "boot 3 3" > "$D/hook/tripped"; sleep 1
check "guard: tripped in this boot, Android not back up yet (boot_completed still 1): waits" "0 no" "$(opened) $(told)"
: > "$T/pm_up"; glog "open-once: opened"; check "... then opened" "1" "$(opened)"; GEND
# not in P: never opened, never a toast over a moving car, and not counted as told
rm -f "$D/state/guard-told"; echo "gear.park 0" > "$T/gear"
UNREAD=3 GB "within the hour"; check "guard: not in P: not opened, no toast, tried again" "0 0 no" "$(opened) $(toasts) $(told)"
echo "gear.park 1" > "$T/gear"; glog "open-once: opened"; check "... and opened once in P, in the same boot" "1" "$(opened)"; GEND
# no gear reading at all: never taken for P; the toast says it, once
rm -f "$D/state/guard-told" "$T/gear"
UNREAD=3 GB "couldn't be opened"; sleep 2; check "guard: no gear reading: not opened, one toast" "0 1 yes" "$(opened) $(toasts) $(told)"
check "... what happened" yes "$(toasted "HMG-API turned its hooks off because Android kept failing to start with them")"
check "... and what to do" yes "$(toasted "install the same HMG-API release again with the USB stick")"; GEND 3
UNREAD=3 GB; check "... not again at the next start" "0 0" "$(opened) $(toasts)"; GEND
# open.sh fails: the toast
rm -f "$D/state/guard-told"; echo "gear.park 1" > "$T/gear"; mv "$D/open.sh" "$T/open.keep"; echo 'exit 1' > "$D/open.sh"
GB "couldn't be opened"; check "guard: open.sh fails: one toast" "1 yes" "$(toasts) $(told)"; GEND
mv "$T/open.keep" "$D/open.sh"
# Android down again when open.sh fails (a crash loop): no one would see the toast, so not counted as told
rm -f "$D/state/guard-told" "$T/pm_up"; mv "$D/open.sh" "$T/open.keep"; echo 'exit 1' > "$D/open.sh"
GB "open.sh failed"; check "guard: open.sh fails with Android on its way back up: no toast yet" "0 no" "$(toasts) $(told)"
mv "$T/open.keep" "$D/open.sh"; : > "$T/pm_up"; glog "open-once: opened"; check "... opened once it's back" "1 yes" "$(opened) $(told)"; GEND
# "told" can't be written (/data full or read-only; a folder in its place here): still once a boot
rm -f "$D/state/guard-told"; mkdir "$D/state/guard-told"
GB "open-once: opened"; sleep 1; check "guard: told can't be written: opened once in this boot, not every minute" "1" "$(opened)"; GEND
rm -f "$T/gear"; UNREAD=3 GB "couldn't be opened"; sleep 1; check "... and the toast still shows, once" "1" "$(toasts)"; GEND 3
rmdir "$D/state/guard-told"
# reset by an install while it waits for P: that install's own open is for after the restart
echo "gear.park 0" > "$T/gear"; TRIES=60 GB; rm -f "$D/hook/tripped"; : > "$D/state/open-once"; sleep 0.5; echo "gear.park 1" > "$T/gear"; sleep 1
check "guard: reset by an install while waiting for P: not opened, the install's open kept" "0 yes" "$(opened) $([ -f "$D/state/open-once" ] && echo yes || echo no)"; GEND
# told of an earlier trip, reset, and restarted before the job looked: the next one is new, even in the
# boot whose first job is the open after an install
rm -f "$T/gear"; : > "$D/state/open-once"; : > "$D/state/guard-told"; TRIES=60 UNREAD=3 GB; echo "boot 3 3" > "$D/hook/tripped"
glog "couldn't be opened"; check "guard: told of an earlier trip, reset, tripped again in this start: one toast" "1" "$(toasts)"
echo "gear.park 1" > "$T/gear"; glog "open-once: opened"; GEND; rm -f "$D/state/open-once"
# a count of starts the wrapper can't read keeps the hooks off the same way, with nothing tripped
rm -f "$D/state/guard-told" "$D/hook/tripped"; : > "$D/hook/starts"
GB "open-once: opened"; check "guard: an empty hook/starts: opened, once" "1 yes" "$(opened) $(told)"; GEND
echo 0 > "$D/hook/starts"; rm -f "$D/state/guard-told"
# off by hand is the owner's choice: nothing to say
echo "row 6 0" > "$D/hook/tripped"; : > "$D/hook/disable"
GB; check "guard: hooks switched off by hand (hook/disable): nothing opened, no toast" "0 0" "$(opened) $(toasts)"; GEND
rm -f "$D/hook/disable"
# with the open after an install waiting too: one open does for both
: > "$D/state/open-once"
GB "open-once: opened"; sleep 1; check "guard: tripped, and the open after an install waiting: opened once" "1 yes no" "$(opened) $(told) $([ -f "$D/state/open-once" ] && echo yes || echo no)"
# a rolled-back apply's restart still to come when the guard trips: it closes the app that was opened
# to say so, so the app opens once more after it
GEND
rm -f "$D/state/guard-told" "$D/hook/tripped" "$T/hmgapid.calls"; : > "$D/state/journal.json"
echo "unfinished apply rolled back" > "$T/recover.out"; car 1 on 0; export HMGAPI_PARK_POLL=1
GB; echo "boot 3 3" > "$D/hook/tripped"; glog "open-once: opened"
check "guard: tripped with a restart waiting: the app opened, no restart yet" "1 yes 0" "$(opened) $(told) $(grep -c '^reboot' "$T/hmgapid.calls")"
car 1 logic_on 0; until_ 'grep -q "^reboot" "$T/hmgapid.calls"'
GEND; rm -f "$D/state/journal.json" "$T/recover.out" "$T/vehicle.out"; unset HMGAPI_PARK_POLL
check "... the car off: one restart" "1" "$(grep -c '^reboot' "$T/hmgapid.calls")"
GB "open-once: opened"; check "... the app opened again at that start" "1 yes" "$(opened) $(told)"; GEND
GB; check "... and not at the one after" "0" "$(opened)"; GEND
rm -f "$D/hook/enable"; sleep 0.6; rm -rf "$D/hook" "$D/state/guard-told" "$T/bin/am" "$T/bin/pm" "$T/gear" "$T/pm_up"

# Recovery media may replace the on-unit uninstaller only at equal/newer
# precedence. An unknown recorded or payload version keeps the on-unit script.
mkdir -p "$T/payload"
: > "$T/on-unit-uninstall.sh"
while read pv iv expected; do
    echo "$pv" > "$T/payload/VERSION"
    echo "version $iv" > "$T/installed.txt"
    got=no
    if L payload_uninstaller_ok "$T/payload" "$T/installed.txt" "$T/on-unit-uninstall.sh"; then got=yes; fi
    check "payload $pv vs installed $iv: use payload" "$expected" "$got"
done <<'VERSIONS'
1.1.0 1.1.0 yes
1.1.0 1.1.1 no
1.1.1 1.1.0 yes
1.1.0 2.0.0 no
2.0.0 1.9.9 yes
1.10.0 1.9.0 yes
1.1.10 1.1.9 yes
1.1.0 1.1.0-rc.10 yes
1.1.0-rc.10 1.1.0 no
1.1.0-rc.9 1.1.0-rc.10 no
1.1.0-rc.10 1.1.0-rc.9 yes
1.1.0-beta.2 1.1.0-alpha.99 yes
1.1.0-beta.2 1.1.0-rc.1 no
1.1.0+build.1 1.1.0+build.2 yes
1.1.0-test.1 1.1.0 no
1.1.0 1.1.0-test.1 no
1.1.0-rc.01 1.1.0-rc.1 no
9999999999.0.0 1.1.0 no
1.1 1.1.0 no
VERSIONS
rm "$T/payload/VERSION"
got=no
if L payload_uninstaller_ok "$T/payload" "$T/installed.txt" "$T/on-unit-uninstall.sh"; then got=yes; fi
check "missing payload version: keep on-unit uninstaller" no "$got"
rm "$T/on-unit-uninstall.sh"
got=no
if L payload_uninstaller_ok "$T/payload" "$T/installed.txt" "$T/on-unit-uninstall.sh"; then got=yes; fi
check "missing on-unit uninstaller: allow recovery without version comparison" yes "$got"

# ---- md5_check: a list (MANIFEST, MAPS.md5) checked 64 files per md5 call, the first bad one named
K=$T/md5c; mkdir -p "$K/maps/a" "$K/maps/b c"
i=0; while [ $i -lt 150 ]; do echo "file $i" > "$K/maps/a/f$i.json"; i=$((i + 1)); done
echo spaced > "$K/maps/b c/x y.json"
(cd "$K" && find maps -type f -print0 | LC_ALL=C sort -z | xargs -0 md5sum > list)   # -0: macOS's xargs has no -d
check "md5_check: 151 files, all good" "|0" "$(L "md5_check '$K' '$K/list'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
calls() { grep -c . "$T/md5calls" 2>/dev/null || echo 0; }
mv "$T/bin/md5" "$T/bin/md5.real"; printf '#!/bin/sh\necho x >> "%s/md5calls"\nexec "%s/bin/md5.real" "$@"\n' "$T" "$T" > "$T/bin/md5"; chmod +x "$T/bin/md5"
rm -f "$T/md5calls" "$T/md5.log"; L "LOG='$T/md5.log'; md5_check '$K' '$K/list'" > /dev/null
check "... in 3 md5 calls, not 151 (the unit's md5: \"<md5>  <path>\", two spaces)" 3 "$(calls)"
check "... and nothing in the install log" "" "$(cat "$T/md5.log" 2>/dev/null)"
cp -r "$K/maps" "$K/copy"
check "... a copy, the list's maps/ taken off its names" "|0" "$(L "md5_check '$K/copy' '$K/list' maps/; echo \"|\$?\"" 2>&1 | tr -d '\n')"
echo damaged > "$K/maps/a/f77.json"
check "... a damaged file in the second batch: named, 1" "maps/a/f77.json|1" "$(L "md5_check '$K' '$K/list'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
rm "$K/maps/a/f140.json"; echo "file 77" > "$K/maps/a/f77.json"
check "... a missing one in the last batch: named, 1" "maps/a/f140.json|1" "$(L "md5_check '$K' '$K/list'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
echo "file 140" > "$K/maps/a/f140.json"; echo other > "$K/maps/b c/x y.json"
check "... a name with spaces: named" "maps/b c/x y.json|1" "$(L "md5_check '$K' '$K/list'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
echo spaced > "$K/maps/b c/x y.json"
# an md5 that writes one space: not toolbox's lines, so a file at a time; passes, and the install
# log says so once (the old speed, worth knowing on a unit)
printf '#!/bin/sh\necho x >> "%s/md5calls"\nfor f; do [ -f "$f" ] && h=$(md5sum < "$f") && echo "${h%%%% *} $f"; done\n' "$T" > "$T/bin/md5"
rm -f "$T/md5calls" "$T/md5.log"
check "... an md5 with one space: passes" "|0" "$(L "LOG='$T/md5.log'; md5_check '$K' '$K/list'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
check "... (a file at a time: 3 + 151 calls)" 154 "$(calls)"
check "... and the install log says so, once" "1 list" "$(grep -c 'checked a file at a time' "$T/md5.log") $(grep -o 'list checked' "$T/md5.log" | cut -d' ' -f1)"
# an md5 that takes one file: every batch is checked again a file at a time, and passes
printf '#!/bin/sh\necho x >> "%s/md5calls"\n[ -f "$1" ] || exit 1\nh=$(md5sum < "$1"); echo "${h%%%% *} $1"\n' "$T" > "$T/bin/md5"
rm -f "$T/md5calls"
check "... an md5 that takes one file: still passes" "|0" "$(L "md5_check '$K' '$K/list'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
check "... (a file at a time then: 3 + 151 calls)" 154 "$(calls)"
echo damaged > "$K/maps/a/f77.json"
check "... and still names a damaged one" "maps/a/f77.json|1" "$(L "md5_check '$K' '$K/list'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
echo "file 77" > "$K/maps/a/f77.json"
mv "$T/bin/md5.real" "$T/bin/md5"
# a list that's empty, missing or cut off says nothing about the files: named itself, 1 (#624)
check "... an empty list: the list named, 1" "empty|1" "$(: > "$K/empty"; L "md5_check '$K' '$K/empty'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
check "... one of blank lines: the same" "blank|1" "$(printf '\n\n' > "$K/blank"; L "md5_check '$K' '$K/blank'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
check "... a missing list: the same" "none|1" "$(L "md5_check '$K' '$K/none' 2>/dev/null; echo \"|\$?\"" | tr -d '\n')"
check "... cut off inside an md5: the same" "cut|1" "$({ sed -n 1,3p "$K/list"; printf 0123abcd; } > "$K/cut"; L "md5_check '$K' '$K/cut'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
check "... a last line with no newline is still checked" "maps/a/none|1" "$({ sed -n 1,3p "$K/list"; printf '%s  maps/a/none' 0123abcd; } > "$K/cut"; L "md5_check '$K' '$K/cut'; echo \"|\$?\"" 2>&1 | tr -d '\n')"
check "... exactly 64 files: all good, 0" "|0" "$(sed -n 1,64p "$K/list" > "$K/l64"; L "md5_check '$K' '$K/l64'; echo \"|\$?\"" 2>&1 | tr -d '\n')"

# uninstall.sh's remount on a unit: the unit's hmgapid, or (a firmware update took it) the one
# beside the script, as the USB-entry uninstall stick runs the payload's; toolbox's remount is
# refused there even as root. Run on its own (the off-car runs skip it: ROOT is set).
RM=$T/remount; mkdir -p "$RM/h" "$RM/bin" "$RM/stick" "$RM/data"
for b in "$RM/h/hmgapid" "$RM/sys-hmgapid" "$RM/stick/hmgapid"; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n[ "$1" = ping ] && exit 1\nexit 0\n' "${b##*/}@${b%/*}" "$RM" > "$b"; chmod +x "$b"
done
printf '#!/bin/sh\necho "mount $*" >> "%s/calls"\nexit 1\n' "$RM" > "$RM/bin/mount"; chmod +x "$RM/bin/mount"
remount_of() {   # remount_of <unit hmgapid or ""> [stick's hmgapid] [script's dir]: the calls remount rw makes
    rm -f "$RM/calls"
    (
        sed -n '/^remount() {/,/^}/p' uninstall.sh | sed "s#\$ROOT/system/bin/hmgapid#${1:-$RM/no-such-hmgapid}#; s#\$ROOT/system/xbin/nemesis#$RM/no-nemesis#"
        echo 'log() { :; }; ROOT=; H=$1; DAEMON_TRIED=; remount rw'
    ) > "$RM/run.sh"
    PATH="$RM/bin:$PATH" HMGAPI_STICK_HMGAPID="${2:-}" sh "$RM/run.sh" "${3:-$RM/h}"
    cat "$RM/calls" 2>/dev/null | tr '\n' '|'
}
check "uninstall.sh remount: the unit's hmgapid when it's there" "sys-hmgapid@$RM ping|sys-hmgapid@$RM daemon|sys-hmgapid@$RM remount rw|" "$(remount_of "$RM/sys-hmgapid")"
check "... else the one beside the script (a payload's)" "hmgapid@$RM/h ping|hmgapid@$RM/h daemon|hmgapid@$RM/h remount rw|" "$(remount_of "")"
check "... the stick's when the unit's own uninstall.sh runs from /data (none beside it; AwsomeFox on #593)" "hmgapid@$RM/stick ping|hmgapid@$RM/stick daemon|hmgapid@$RM/stick remount rw|" "$(remount_of "" "$RM/stick/hmgapid" "$RM/data")"
check "... the unit's still first when it's there" "sys-hmgapid@$RM ping|sys-hmgapid@$RM daemon|sys-hmgapid@$RM remount rw|" "$(remount_of "$RM/sys-hmgapid" "$RM/stick/hmgapid" "$RM/data")"
exit $fail
