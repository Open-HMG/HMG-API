#!/bin/sh
# Off-car test of the app's Wi-Fi page and connect flow, their plain Java parts: the one list of networks
# from hmgapid's scan, saved and current answers (core/app/java/hmgapi/app/WifiNets.java), and what a
# connection's progress says and when it gives up (WifiSteps.java), and when the change
# check has to run again (PlanTurn.java). Then what the source has to keep: no scan that drops a phone
# without the owner's tap, no password in a log, every wait with a way out.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
A=core/app/java/hmgapi/app
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" $A/WifiNets.java $A/WifiSteps.java $A/PlanTurn.java
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
nets() { java -cp "$CP" hmgapi.app.WifiNets "$@"; }
st() { java -cp "$CP" hmgapi.app.WifiSteps "$@"; }
turn() { echo $(java -cp "$CP" hmgapi.app.PlanTurn "$@"); }
T=$(printf '\t')

seen="2437$T-48$T[WPA2-PSK-CCMP][ESS]${T}Neighbour
5180$T-70$T[WPA2-PSK-CCMP][ESS]${T}Willows
2437$T-58$T[WPA2-PSK-CCMP][ESS]${T}Willows
2412$T-80$T[ESS]${T}Cafe Guest
2462$T-52$T[WPA2-EAP-CCMP][ESS]${T}Office
2462$T-66$T[WPA-PSK-TKIP][WPA2-PSK-CCMP][ESS]${T}Barn
not a line
x$T-1$T[ESS]${T}Broken
2412$T-30$T[ESS]$T"
saved="Old Router
Barn
Willows"
check "the connected network first, saved ones in range, others strongest first, saved out of range last; one row a name, its strongest" \
"3 Willows: Connected
2 Barn: Saved
4 Neighbour: Password
4 Office: Can't be used: company sign-in
1 Cafe Guest: No password
0 Old Router: Saved, not in range" "$(nets list "$seen" "$saved" Willows)"
check "not connected: the saved ones by strength" "Willows Barn Neighbour" \
    "$(nets list "$seen" "$saved" "" | { r=; n=0; while read -r b w x; do n=$((n + 1)); [ $n -le 3 ] && r="$r ${w%:}"; done; echo "${r# }"; })"
check "nothing scanned yet: saved ones aren't called out of range" "0 Willows: Saved" "$(nets list "" "Willows" "")"
check "connected with no list at all" "0 Willows: Connected" "$(nets list "" "" "Willows")"
check "nothing at all: no rows" "" "$(nets list "" "" "")"
check "an accent the car's client escapes is one row with the saved name" "4 Café: Saved" \
    "$(echo "Café" | nets list "2437$T-40$T[WPA2-PSK-CCMP][ESS]${T}Caf\\xc3\\xa9" - "")"
check "a name with spaces at its ends keeps them" "4  Two : Password" "$(nets list "2437$T-40$T[WPA2-PSK-CCMP][ESS]$T Two " "" "")"
check "WPA3 only, WEP, and a name the keeper refuses can't be used; WPA2/WPA3 can" \
"4 A: Can't be used: WPA3 only
3 B: Can't be used: WEP security
3 C\"D: Can't be used: characters in its name
2 E: Password" "$(nets list "5180$T-40$T[WPA2-SAE-CCMP][ESS]${T}A
2437$T-60$T[WEP][ESS]${T}B
2437$T-61$T[WPA2-PSK-CCMP][ESS]${T}C\"D
2437$T-70$T[WPA2-PSK+SAE-CCMP][ESS]${T}E" "" "")"
check "a saved network that went WPA3 only: still listed as saved, with why" "4 A: Saved. Can't be used: WPA3 only" \
    "$(nets list "5180$T-40$T[WPA2-SAE-CCMP][ESS]${T}A" "A" "")"
check "why, and what helps" "This network only allows WPA3, which HMG-API can't use. Set the router to WPA2, or WPA2/WPA3." "$(nets why "[WPA2-SAE-CCMP]" A)"

check "progress: nothing yet" "Starting the car's Wi-Fi…" "$(st connect Willows false 0:off 5:waiting)"
check "... searching" "Looking for Willows and joining it…" "$(st connect Willows false 0:waiting 8:searching 40:searching)"
check "... joined, no address yet" "Joined. Getting an address and internet…" "$(st connect Willows false 8:searching 20:failed:Willows 40:failed:Willows)"
check "... done" "done" "$(st connect Willows false 8:searching 20:failed:Willows 30:up:Willows)"
check "up on another network isn't done" "Switching to Willows…" "$(st connect Willows false 0:up:Barn 5:up:Barn)"
check "... until it's this one" "done" "$(st connect Willows false 0:up:Barn 12:searching 20:up:Willows)"
check "any saved network: up is done" "done" "$(st connect - false 5:searching 9:up)"
check "an older hmgapid that can't name the network: up is done" "done" "$(st connect Willows false 9:up)"
check "up with no name for a moment isn't, for long is" "Switching to Willows…|done" \
    "$(st connect Willows false 5:searching 9:up:)|$(st connect Willows false 5:searching 9:up: 19:up:)"
check "a changed password: the old connection doesn't count" "Switching to Willows…|done" \
    "$(st connect Willows true 0:up:Willows 11:up:Willows)|$(st connect Willows true 0:up:Willows 12:up:Willows)"
check "gives up after 90 s, with a new password as a way on" \
    "failed (password): Willows didn't let the car in within 90 seconds. The password may be wrong, or the network too far away." \
    "$(st connect Willows false 8:searching 89:searching 90:searching)"
check "... any saved network" "failed: No saved network answered within 90 seconds. Is the car near one of them, and is its password still right?" \
    "$(st connect - false 8:searching 90:searching)"
check "joined for 30 s with no internet" \
    "failed: The car joined Willows, but got no address or no internet through it. Restarting the router often helps." \
    "$(st connect Willows false 8:searching 20:failed:Willows 50:failed:Willows)"
check "it was at it and stopped (out of P): said, not waited out" "failed: The car stopped connecting. Keep it in P, then try again." \
    "$(st connect Willows false 8:searching 20:waiting 30:waiting)"
check "it never started" "failed: Home Wi-Fi didn't start. Try again. If that doesn't help, turn Home Wi-Fi off and on again." \
    "$(st connect Willows false 0:off 30:off)"
for s in stock nonetworks apply clash paused; do
    case $(st connect Willows false 0:$s 10:$s) in "failed: "*) r=yes ;; *) r=no ;; esac
    check "a state that won't pass by itself is said after 10 s: $s" yes $r
done
# whatever the state, it ends
for s in up failed nolease searching stock nonetworks apply clash paused waiting off projection other ""; do
    case $(st connect Willows false "0:$s:Barn" "90:$s:Barn") in failed*) r=yes ;; *) r=no ;; esac
    check "over by 90 s in state [$s]" yes $r
done
check "Back shows while it searches, is paused or has no internet, not only when joined" "true true true true false false" \
    "$(echo $(for s in up failed searching paused waiting off; do st active $s; done))"

check "elapsed time" "0 s 59 s 1:00 1:05 10:00" "$(echo $(for s in 0 59 60 65 600; do st clock $s; done))"
check "a short password" "Wi-Fi passwords have at least 8 characters. This one has 7." "$(st check 1234567)"
check "... 8 is fine, none is asked for, and may be left out for a typed name" "null|Type the network's password.|null" \
    "$(st check 12345678)|$(st check "")|$(st check "" optional)"
check "hmgapid's words as a sentence" "Shift to P first.|Is it on?|HMG-API gave no reason." \
    "$(st sentence "shift to P first
")|$(st sentence "is it on?")|$(st sentence "")"
check "ap2 mode: projection keeps working, and may drop for a moment" \
    "Wireless CarPlay and Android Auto keep working on the second hotspot. They can drop for a moment while home Wi-Fi connects." "$(st phone true true)"
check "... without it they're off" "Wireless CarPlay and Android Auto are off until this ends." "$(st phone false true)"

# the change check ("Apply these changes?")
check "nothing changed while it checked: shown" "show" "$(turn begin end check answer)"
check "an install started meanwhile: waited for, then checked again, then shown" "wait again show" \
    "$(turn check begin answer end answer check answer)"
check "one over before the check was, or started before it: checked again too" "again again" "$(turn check begin end answer) $(turn begin check end answer)"
for c in "engine install x.zip" "engine catalog-install x" "engine update x" "engine remove x" "engine safe on" "enable x" "disable x" "setting-set x {}" "allow home_wifi on"; do
    check "changes what a check finds: $c" true "$(turn changes $c)"
done
for c in "engine plan" "engine catalog --refresh" "engine usb-scan" "allow home_wifi" "setting-get x" "wifi scan" "vehicle gear.park"; do
    check "doesn't: $c" false "$(turn changes $c)"
done

# the source: what no plain Java part covers
has() { if grep -q -- "$2" "$A/$3"; then echo "ok    $1"; else echo "FAIL  $1: $3 has no [$2]"; fail=1; fi; }
has "scan on opening: without anyway" 'scan(false, false)' HomeWifiPage.java
n=$(grep -c 'scan([a-z]*, true)' $A/HomeWifiPage.java || true)
check "scan anyway only after the owner's yes (one place, asked)" "1 1" "$n $(grep -c 'scan(true, true)' $A/HomeWifiPage.java)"
has "typing only through the P check" 'Park.toType(a,' HomeWifiPage.java
check "... from one place" 2 "$(grep -c 'typeBox(' $A/HomeWifiPage.java)"
if grep -n 'Log\.' $A/HomeWifiPage.java $A/WifiConnect.java $A/WifiNets.java $A/WifiSteps.java; then
    echo "FAIL  the Wi-Fi pages log nothing (names, passwords)"; fail=1
else echo "ok    the Wi-Fi pages log nothing (names, passwords)"; fi
has "a stopped or given-up connection is taken back" 'Hmgapid.call("wifi", "back");   // stopped, or given up' WifiConnect.java
has "every hmgapid call that changes something is counted" 'if (!PlanTurn.changes(args)) return ask(' Hmgapid.java
has "an install from USB waits as long as the check before it may take" 'Hmgapid.call(PlanTurn.ENGINE_MS, c' UpdatesActivity.java

[ $fail = 0 ] && echo "all Wi-Fi page checks passed"
exit $fail
