#!/bin/sh
# Off-car test of the app's Wi-Fi page and connect flow, their plain Java parts: the one list of networks
# from hmgapid's scan, saved and current answers (core/app/java/hmgapi/app/WifiNets.java), and what a
# connection's progress says and when it gives up (WifiSteps.java), a whole try against a made-up hmgapid
# (WifiTry.java), what the second hotspot waits for (Ap2Wait.java), and when the change check has to run
# again (PlanTurn.java). Then what the source has to
# keep: no scan that drops a phone without the owner's tap, no password in a log.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
A=core/app/java/hmgapi/app
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" $A/WifiNets.java $A/WifiSteps.java $A/WifiTry.java $A/PlanTurn.java $A/Ap2Wait.java
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
nets() { java -cp "$CP" hmgapi.app.WifiNets "$@"; }
st() { java -cp "$CP" hmgapi.app.WifiSteps "$@"; }
try() { java -cp "$CP" hmgapi.app.WifiTry "$@"; }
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
kept="saved: The password is saved, but not tried yet: the car didn't connect again. It uses it the next time it connects. To try it now, tap Back to the car's Wi-Fi, then connect again."
check "a changed password: still being connected with the old one never counts, however long" \
    "Password saved. Waiting for the car to connect with it…|$kept|$kept" \
    "$(st connect Willows true 0:up:Willows 11:up:Willows)|$(st connect Willows true 0:up:Willows 12:up:Willows)|$(st connect Willows true 0:up 60:up)"
check "... it left and is back: that's with the new one (seen by the name, or by the state)" "done|done" \
    "$(st connect Willows true 0:up:Willows 2:up: 4:up:Willows)|$(st connect Willows true 0:up:Willows 3:searching 9:up:Willows)"
check "... it left and isn't back: the new one may be wrong" \
    "failed (password): Willows didn't let the car in within 90 seconds. The password may be wrong, or the network too far away." \
    "$(st connect Willows true 0:up:Willows 3:searching 90:searching)"
check "... hmgapid not answering once isn't leaving" "Password saved. Waiting for the car to connect with it…" \
    "$(st connect Willows true 0:up:Willows "2:up:
" 4:up:Willows)"
check "gives up after 90 s, with a new password as a way on" \
    "failed (password): Willows didn't let the car in within 90 seconds. The password may be wrong, or the network too far away." \
    "$(st connect Willows false 8:searching 89:searching 90:searching)"
check "... any saved network" "failed: No saved network answered within 90 seconds. Is the car near one of them, and is its password still right?" \
    "$(st connect - false 8:searching 90:searching)"
check "joined for 30 s with no internet" \
    "failed: The car joined Willows, but got no address or no internet through it. Restarting the router often helps." \
    "$(st connect Willows false 8:searching 20:failed:Willows 50:failed:Willows)"
check "joined late, and no internet by the 90 s: the password was right" \
    "failed: The car joined Willows, but got no address or no internet through it. Restarting the router often helps." \
    "$(st connect Willows false 8:searching 75:failed:Willows 90:failed:Willows)"
# the keeper says "searching" until the router has given an address; hmgapid wifi current names the network by then
noaddr="failed: The car joined Willows, but got no address or no internet through it. Restarting the router often helps."
check "joined, the router gives no address (still \"searching\"): said, never the password" "$noaddr|$noaddr" \
    "$(st connect Willows false 8:searching: 20:searching:Willows 50:searching:Willows)|$(st connect Willows false 8:searching: 75:searching:Willows 90:searching:Willows)"
check "... the step meanwhile; hmgapid not answering once changes nothing" "Joined. Getting an address and internet…|$noaddr" \
    "$(st connect Willows false 8:searching: 20:searching:Willows)|$(st connect Willows false 8:searching: 20:searching:Willows "35:searching:
" 50:searching:Willows)"
check "... any saved network" "failed: The car joined your network, but got no address or no internet through it. Restarting the router often helps." \
    "$(st connect - false 8:searching: 20:searching:Barn 50:searching:Barn)"
check "... still on another one isn't joined; lost again: the 30 s start over" "Looking for Willows and joining it…|Joined. Getting an address and internet…" \
    "$(st connect Willows false 8:searching:Barn 50:searching:Barn)|$(st connect Willows false 8:searching:Willows 30:searching: 45:searching:Willows 60:searching:Willows)"
check "it was at it and stopped (out of P): said, not waited out" "failed: The car stopped connecting. Keep it in P, then try again." \
    "$(st connect Willows false 8:searching 20:waiting 30:waiting)"
check "it never started" "failed: Home Wi-Fi didn't start. Try again. If that doesn't help, turn Home Wi-Fi off and on again." \
    "$(st connect Willows false 0:off 30:off)"
said() { case $(st connect Willows false "$@") in "failed: "*) echo yes ;; *) echo no ;; esac; }
for s in stock nonetworks apply clash paused same; do
    check "a state that won't pass by itself is said after 10 s, or 25 s when it's from before the request: $s" "no yes no yes" \
        "$(said 0:off 5:$s 14:$s) $(said 0:off 5:$s 15:$s) $(said 0:$s 24:$s) $(said 0:$s 25:$s)"
done
check "... left over, and gone at the keeper's next look: it goes on" "done" "$(st connect Willows false 0:stock 13:searching 20:up:Willows)"
check "paused for the hotspot's own addresses isn't paused for its channel" "same paused up" \
    "$(st state paused true) $(st state paused false) $(st state up true)"
check "... and says what helps" "failed: Your network uses the same addresses as the car's hotspot. Restart the head unit, then both work, or tap Move the hotspot in Settings > Wi-Fi." \
    "$(st connect Willows false 8:searching 20:same 30:same)"
# whatever the state, it ends
for s in up failed nolease searching stock nonetworks apply clash paused same waiting off projection other ""; do
    case $(st connect Willows false "0:$s:Barn" "90:$s:Barn") in failed*) r=yes ;; *) r=no ;; esac
    check "over by 90 s in state [$s]" yes $r
done
check "Back shows while it searches, is paused or has no internet, not only when joined" "true true true true true false false" \
    "$(echo $(for s in up failed searching paused same waiting off; do st active $s; done))"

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
check "how long it stays: no limit in ap2 mode lasts while driving too" \
"It stays connected, also while you drive, until you tap Back to the car's Wi-Fi.
It stays connected until you shift out of P or tap Back to the car's Wi-Fi.
It stays connected for up to 15 minutes. If you shift out of P before that, it stays on while you drive.
It stays connected for up to 15 minutes." "$(st stays 0 true; st stays 0 false; st stays 15 true; st stays 15 false)"

# hmgapid's notes under "saved" and "forgotten"
late="after-restart: the car's Wi-Fi client didn't take it while running: it can join after a restart"
check "saved, but only a restart gets it used: told by its line's first word" \
    "The car's Wi-Fi client didn't take it while running: it can join after a restart.|null|null" \
    "$(st later "saved: Willows
$late")|$(st later "saved: after-restart: x")|$(st later "saved: Willows
a word about a restart")"
check "forgotten, and what's left of it" "Willows is forgotten.|Willows is forgotten. The car's Wi-Fi client still has it while it runs: gone after a restart." \
    "$(st forgotten Willows "forgotten: Willows")|$(st forgotten Willows "forgotten: Willows
after-restart: the car's Wi-Fi client still has it while it runs: gone after a restart")"
check "the hotspot's name is never wlan1 here" 0 "$(cat $A/Wifi*.java $A/HomeWifiPage.java $A/Ap2Wait.java | grep -c wlan1 || true)"

# the second hotspot, not on yet
w2() { java -cp "$CP" hmgapi.app.Ap2Wait "$@"; }
check "the second hotspot waits for home Wi-Fi (the owner's option): said, with the car's own hotspot meanwhile" \
    "after-wifi|Waiting for home Wi-Fi: once it has connected, the second hotspot starts with the next restart. Until then the car's own hotspot is used.|" \
    "$(w2 0 "after-wifi
")"
check "... for a restart only: said, also when connected" \
    "after-restart|The second hotspot starts when the head unit restarts. Until then the car's own hotspot is used. Switching the car off and on may not restart it.|The second hotspot, which keeps wireless CarPlay and Android Auto on next to home Wi-Fi, starts when the head unit restarts." \
    "$(w2 0 after-restart)"
check "... nothing to wait for, another word, or an older hmgapid: nothing said" "no|null| no|null| no|null|" \
    "$(echo $(w2 0 no; w2 0 later; w2 2 "usage: hmgapid ap2"))"
check "its option changed: hmgapid's words as a sentence, and Restart now only where a restart is what it takes" \
"true|From the next restart, the second hotspot waits until home Wi-Fi has connected once.
true|The second hotspot starts with the next restart.
false|The second hotspot waits until home Wi-Fi has connected once, then starts with the restart after that.
false|Nothing to wait for: the second hotspot or home Wi-Fi has already been in use on this head unit, so the second hotspot starts right away.
false|The second hotspot starts right away.
false|" "$(w2 option "on
from the next restart, the second hotspot waits until home Wi-Fi has connected once"; w2 option "off
the second hotspot starts with the next restart"; w2 option "on
the second hotspot waits until home Wi-Fi has connected once, then starts with the restart after that"; w2 option "on
nothing to wait for: the second hotspot or home Wi-Fi has already been in use on this head unit, so the second hotspot starts right away"; w2 option "off
the second hotspot starts right away"; w2 option off)"
check "... with the second hotspot off: no restart offered, nothing would start" "false|Saved: it counts once the second hotspot is on." "$(w2 option "on
saved: it counts once the second hotspot is on")"

# what a scan's exit code leads to
check "a scan that could drop a phone: asked first, and with nobody's tap only said" "ask hint" "$(st scanned 3 true) $(st scanned 3 false)"
check "... what it costs the phone: with the second hotspot its sound, for seconds; without, the connection" \
"The hotspot stays on, but the car's radio leaves its channel for a few seconds. Sound from wireless CarPlay or Android Auto can break up meanwhile, and the phone may drop for a moment.
The car's Wi-Fi goes off for the scan, for about half a minute. Wireless CarPlay or Android Auto disconnects, and can connect again afterwards." \
    "$(st scanask true; st scanask false)"
check "... opening the page never costs it: what's said instead, with the second hotspot, and where the car's own would go off" \
"hint tap ask
Not scanned yet: a phone may be using the car's Wi-Fi, and its sound can break up for a few seconds during a scan. Tap Scan to look anyway.
Tap Scan to look for networks. The car's Wi-Fi goes off for about half a minute meanwhile, and a phone on it disconnects." \
    "$(echo $(st scanned 3 false) $(st scanned 4 false) $(st scanned 3 true); st scanhint false; st scanhint true)"
check "... its other answers" "list list old say say" \
    "$(st scanned 0 false) $(st scanned 0 true) $(st scanned 2 true) $(st scanned 1 true) $(st scanned -1 false)"
check "joined or left while it scanned: the list is asked for again once it's over, once" "false false true false" \
    "$(echo $(st reload true:true false:true over false:false))"
check "... nothing moved: not again; no scan: at once" "false true" "$(echo $(st reload false:true over | { read -r a; read -r b; echo $b; }) $(st reload true:false))"

# a whole try: what hmgapid is asked for, in order, and the end
check "a new network: saved, asked for with the limit, this one chosen" "[join Willows (key), now 30, use Willows] connected" \
    "$(try Willows made-up-key false 30 -1 0:off 3:searching:  8:up:Willows)"
check "a saved one: the limit is always asked for, or a running request would keep its own" "[now 30, use Willows] connected|[now 0, use Willows] connected" \
    "$(try Willows - false 30 -1 0:up:Barn 5:up:Willows)|$(try Willows - false 0 -1 0:up:Willows)"
check "any saved one; an open one" "[now 15] connected|[join Cafe, now 30, use Cafe] connected" \
    "$(try - - false 15 -1 5:up)|$(try Cafe "" false 30 -1 5:up:Cafe)"
check "an older hmgapid without use" "[now 30, use Willows] connected" "$(try Willows - false 30 -1 "use=2:usage: hmgapid wifi" 5:up)"
check "saved, but the client needs a restart: said at once, nothing asked for" \
    "[join Willows (key)] saved (restart): The car's Wi-Fi client didn't take it while running: it can join after a restart." \
    "$(try Willows made-up-key true 30 -1 "join=0:saved: Willows
$late" 0:up:Willows)"
check "a changed password it hasn't tried: not called connected, and the connection is left alone" \
    "[join Willows (key), now 30, use Willows] $kept" "$(try Willows made-up-key true 30 -1 0:up:Willows)"
again="saved: Willows
reconnecting: the car's Wi-Fi client tries it now, with this password only"
check "a changed password for the network it's on: it left, so connected again is with the new one" \
    "[join Willows (key), now 30, use Willows] connected" "$(try Willows made-up-key true 30 -1 "join=0:$again" 0:up: 2:searching: 6:up:Willows)"
check "... quicker than anybody could see it leave" "[join Willows (key), now 30, use Willows] connected" \
    "$(try Willows made-up-key true 30 -1 "join=0:$again" 0:up:Willows)"
check "... a wrong one: said, never taken for connected" \
    "[join Willows (key), now 30, use Willows, back] failed (password): Willows didn't let the car in within 90 seconds. The password may be wrong, or the network too far away." \
    "$(try Willows made-up-key true 30 -1 "join=0:$again" 0:up: 4:searching:)"
check "saved, but the client hasn't read it: a restart, the request taken back" \
    "[now 30, use Willows, back] saved (restart): Willows is saved, but the car's Wi-Fi client hasn't read it yet: restart the head unit, then try again." \
    "$(try Willows - false 30 -1 "use=1:after-restart: Willows is saved, but the car's Wi-Fi client hasn't read it yet: restart the head unit, then try again")"
check "a whole try with no address from the router: said, taken back, no word about the password" \
    "[join Willows (key), now 30, use Willows, back] $noaddr|[now 15, back] failed: The car joined your network, but got no address or no internet through it. Restarting the router often helps." \
    "$(try Willows made-up-key false 30 -1 0:off: 3:searching: 9:searching:Willows)|$(try - - false 15 -1 0:off: 3:searching: 9:searching:Barn)"
check "refused by join: why, nothing asked for" "[join Willows (key)] failed (password): Shift to P first." \
    "$(try Willows made-up-key false 30 -1 "join=1:shift to P first")"
check "refused by use: the request is taken back, but not one that was running before" \
    "[now 30, use Willows, back] failed: Try later.|[now 30, use Willows] failed: Try later." \
    "$(try Willows - false 30 -1 "use=1:try later")|$(try Willows - false 30 -1 "use=1:try later" 0:up:Barn)"
check "Stop: ends at once, and takes the request back" "[now 30, use Willows, back] stopped" "$(try Willows - false 30 4 0:searching)"
check "... before anything was asked for: nothing to take back" "[] stopped" "$(try Willows - false 30 0 0:searching)"
check "given up: taken back too" \
    "[now 30, use Willows, back] failed (password): Willows didn't let the car in within 90 seconds. The password may be wrong, or the network too far away." \
    "$(try Willows - false 30 -1 0:searching)"
check "... and said when that didn't work" "[now 30, use Willows, back] failed: It couldn't be stopped: Busy." \
    "$(try Willows - false 30 4 0:searching "back=1:busy")"
check "hmgapid not saying which network isn't being connected" "[now 30, use Willows, back] stopped" "$(try Willows - false 30 60 "0:up:?")"
check "another network picked while one is being tried: the first is taken back before the second is asked for" \
    "[now 30, use Willows, back, now 30, use Barn] first stopped, second connected" "$(try two)"
check "... four more, tapped one after the other: only the last goes on, the ones between ask for nothing" \
    "[now 30, use Willows, back, now 30, use Net3] stopped stopped stopped stopped connected" "$(try many)"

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
has "scan on opening: not as a tap" 'scan(false, false)' HomeWifiPage.java
has "... and quiet: never the car's own hotspot off" ': asked ? new String.. { "wifi", "scan" } : new String.. { "wifi", "scan", "quiet" }' HomeWifiPage.java
n=$(grep -c 'scan([a-z]*, true)' $A/HomeWifiPage.java || true)
check "scan anyway only after the owner's yes (one place, asked)" "1 1" "$n $(grep -c 'scan(true, true)' $A/HomeWifiPage.java)"
has "Back goes by home Wi-Fi being on, joined or not" 'if (back) {' HomeWifiPage.java
# a tap on the page asks before it restarts; the only restart without is a dialog's own button (the option's answer)
check "Restart now on the page: asked first" "1 1" "$(grep -c 'a\.restart();' $A/HomeWifiPage.java) $(sed -n '/private void chosen(/,/^    }/p' $A/HomeWifiPage.java | grep -c 'a\.restart();')"
has "the second hotspot's option is on this page, with what hmgapid says it does here" '"ap2_after_wifi", false, new Ui.Saved()' HomeWifiPage.java
has "connected: Restart now for the second hotspot, asked first" 'Park.confirmRestart(a);' WifiConnect.java
has "the switch works by itself: checked without a question over the page" 'a.planQuietly(' HomeWifiPage.java
# from the answer on: what plan() shows comes after the quiet one has left
check "... and its answer opens no dialog either" "if (planQuiet) {" \
    "$(sed -n '/boolean old = planTurn.answer/,/^        }.start(this);/p' $A/MainActivity.java | grep -o -m1 'if (planQuiet) {\|message(.*\|new Ui.Ask.*\|commandsOnly(.*')"
check "... unless the owner tapped the pill" 1 "$(grep -c 'planHidden = planQuiet = false;' $A/MainActivity.java)"
check "Connect to Wi-Fi and the password box: more taps while the first is being answered do nothing" "1 1" \
    "$(grep -c 'if (a.askingWifi) return;' $A/WifiConnect.java) $(grep -c 'if (!on() || toType) return;' $A/HomeWifiPage.java)"
has "typing only through the P check" 'Park.toType(a,' HomeWifiPage.java
check "... from one place" 2 "$(grep -c 'typeBox(' $A/HomeWifiPage.java)"
if grep -n 'Log\.' $A/HomeWifiPage.java $A/WifiConnect.java $A/WifiNets.java $A/WifiSteps.java $A/WifiTry.java; then
    echo "FAIL  the Wi-Fi pages log nothing (names, passwords)"; fail=1
else echo "ok    the Wi-Fi pages log nothing (names, passwords)"; fi
has "every hmgapid call that changes something is counted" 'if (!PlanTurn.changes(args)) return ask(' Hmgapid.java
has "an install from USB waits as long as the check before it may take" 'Hmgapid.call(PlanTurn.ENGINE_MS, c' UpdatesActivity.java

[ $fail = 0 ] && echo "all Wi-Fi page checks passed"
exit $fail
