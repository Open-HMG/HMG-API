#!/bin/sh
# Every order of events on a made-up head unit (tools/zygote-orders.py): this tree's install.sh
# and uninstall.sh, with older releases' from their git tags, NEMESIS 1.17 installed and
# uninstalled, restarts, firmware installs and factory resets, and installs with a copy cut off.
# None may end with a zygote that can't start because of what this tree's scripts did (#397).
# By default 3 events deep (where #397's K5 is) and the cut-off pass from four starting points with
# the installer killed at the copy: a minute or two. ORDERS_FULL=1, before a release: 7 deep, every
# starting point, the copy failing as well as the installer killed (half an hour on 8 CPUs).
# ORDERS_DEPTH sets the depth by itself.
# Needs the release tags (git fetch --tags): skips without them. No build.
cd "$(dirname "$0")/../.."
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
Z="python3 tools/zygote-orders.py"
D=${ORDERS_DEPTH:-${ORDERS_FULL:+7}}; D=${D:-3}

out=$($Z --stock known --order restart 2>&1); rc=$?
if [ $rc = 3 ]; then echo "skip  $out"; exit 0; fi
has "a unit as shipped starts" "starts  a build stock.txt knows: restart" "$out"

# the checker sees what it is for: #397's K5 with rc.9's own scripts, and the first #397 (an older
# uninstall under NEMESIS's script)
out=$($Z --stock known --order "nemesis force-install@v1.0.2 restart install@v1.1.0-rc.9" 2>&1)
has "NEMESIS, a forced 1.0.2, rc.9's update: dead (wrapper and script run each other)" "app_process.hmgapi-stock (nemesis-script) -> app_process.real (wrapper): a loop" "$out"
out=$($Z --stock known --order "install@v1.0.2 nemesis uninstall" 2>&1)
has "1.0.2, NEMESIS, 1.0.2's uninstall: dead (the wrapper's stock copy is gone)" "app_process.hmgapi-stock (none): can't run" "$out"
# ... and this tree's scripts on the same units
# (2.0: this tree's install refuses any unit with NEMESIS on it, an update of an older HMG-API too)
out=$($Z --stock known --order "nemesis force-install@v1.0.2 restart install restart uninstall restart" 2>&1)
has "NEMESIS, a forced 1.0.2, this install (refused: NEMESIS, 1.1.0 before the wipe), 1.0.2's uninstall (refused): starts" "starts  a build stock.txt knows: nemesis > force-install@v1.0.2 > restart > install [refused: FAIL: Update HMG-API to 1.1.0 before you wipe NEMESIS" "$out"
out=$(HMGAPI_WITH_NEMESIS=1 $Z --stock known --order "nemesis force-install@v1.0.2 restart install restart uninstall restart" 2>&1)
has "... the same with the maintainers' way past the gate: this install and uninstall, starts" "starts  a build stock.txt knows: nemesis > force-install@v1.0.2 > restart > install > restart > uninstall > restart" "$out"
out=$($Z --stock known --order "nemesis force-install@v1.0.2 restart nemesis-uninstall install uninstall" 2>&1)
has "... with NEMESIS uninstalled in between: starts, nothing refused" "starts  a build stock.txt knows: nemesis > force-install@v1.0.2 > restart > nemesis-uninstall > install > uninstall" "$out"
# 1.0.2's uninstall under NEMESIS leaves a unit that won't start (above): this install refuses it
# (NEMESIS is on it) and changes nothing; 1.1.0's install, which the refusal points to, repairs it
out=$($Z --stock known --releases v1.0.2,v1.1.0 --order "install@v1.0.2 nemesis uninstall install install@v1.1.0 restart" 2>&1)
has "1.0.2's uninstall under NEMESIS, this install refused (don't restart: 1.1.0 now), then 1.1.0's before the restart: starts" "starts  a build stock.txt knows: install@v1.0.2 > nemesis > uninstall > install [refused: FAIL: Don't restart the head unit" "$out"
# ... and the rest of what that refusal says: 1.1.0's install, Wipe NEMESIS (1.1.0's uninstall, then
# NEMESIS's), a restart, this install: starts, with HMG-API on it
out=$($Z --stock known --releases v1.0.2,v1.1.0 --order "install@v1.0.2 nemesis uninstall install install@v1.1.0 uninstall nemesis-uninstall restart install restart" 2>&1)
has "... then Wipe NEMESIS, a restart and this install, as it says: starts, installed" "starts  a build stock.txt knows: install@v1.0.2 > nemesis > uninstall > install [refused: FAIL: Don't restart the head unit: HMG-API from an earlier re] > install@v1.1.0 > uninstall > nemesis-uninstall > restart > install > restart
        app_process wrapper," "$out"
# 1.0.2 with NEMESIS: this install refuses, saying to update to 1.1.0 before the wipe; doing that,
# then the wipe, a restart and this install: starts, installed
out=$($Z --stock known --releases v1.0.2,v1.1.0 --order "install@v1.0.2 nemesis install install@v1.1.0 uninstall nemesis-uninstall restart install restart" 2>&1)
has "1.0.2 and NEMESIS: refused, 1.1.0 before the wipe" "starts  a build stock.txt knows: install@v1.0.2 > nemesis > install [refused: FAIL: Update HMG-API to 1.1.0 before you wipe NEMESIS" "$out"
has "... then 1.1.0, the wipe, a restart, this install: starts, installed" "] > install@v1.1.0 > uninstall > nemesis-uninstall > restart > install > restart
        app_process wrapper," "$out"
# the wipe straight after 1.0.2 (the step that message puts first) leaves 1.0.2's wrapper in
# app_process.real: only a warning now (nothing runs it), and this install and uninstall both
# take it in hand: starts with HMG-API, then stock in both
out=$($Z --stock known --releases v1.0.2,v1.1.0 --order "install@v1.0.2 nemesis uninstall nemesis-uninstall restart install restart uninstall restart" 2>&1)
has "1.0.2 wiped with NEMESIS, .real left with its wrapper: this install, this uninstall: starts, stock in both" "starts  a build stock.txt knows: install@v1.0.2 > nemesis > uninstall > nemesis-uninstall > restart > install > restart > uninstall > restart
        app_process stock, .real stock," "$out"
out=$(HMGAPI_WITH_NEMESIS=1 $Z --stock known --order "install@v1.0.2 nemesis uninstall install restart" 2>&1)
has "... with the maintainers' way past the gate, this install repairs it as before: starts" "starts  a build stock.txt knows: install@v1.0.2 > nemesis > uninstall > install > restart" "$out"

out=$($Z --pass orders --depth "$D" 2>&1); rc=$?
check "no order of $D events ends dead by this tree's install or uninstall" 0 $rc
[ $rc = 0 ] || echo "$out"
# ... nor with the maintainers' way past the NEMESIS gate, where this tree's install runs under NEMESIS
out=$(HMGAPI_WITH_NEMESIS=1 $Z --pass orders --depth "$D" 2>&1); rc=$?
check "... the same with HMGAPI_WITH_NEMESIS=1 (installs under NEMESIS)" 0 $rc
[ $rc = 0 ] || echo "$out"
if [ -n "$ORDERS_FULL" ]; then out=$($Z --pass cut-off 2>&1); rc=$?; else out=$($Z --pass cut-off --cut kill --quick 2>&1); rc=$?; fi
check "an install with a copy cut off, the install again, each uninstall: none ends dead" 0 $rc
[ $rc = 0 ] || echo "$out"
exit $fail
