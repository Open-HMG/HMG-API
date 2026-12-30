#!/bin/sh
# Off-car test of what the Wi-Fi page says and offers for home Wi-Fi's states (core/app/java/hmgapi/app/WifiNow.java):
# next to the second hotspot there's always a way back, and nothing says CarPlay and Android Auto are off.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" core/app/java/hmgapi/app/WifiNow.java
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
w() { java -cp "$CP" hmgapi.app.WifiNow "$@"; }

check "the car on, nothing asked for: Connect now" "connect " "$(w buttons waiting b)"
check "asked for, still searching: Back" back "$(w buttons searching bo)"
check "... joined: Back" back "$(w buttons up bo)"
check "... lost on the road: both" "connect back" "$(w buttons waiting bo)"
check "... paused for projection: both" "connect back" "$(w buttons paused bo)"
check "off for the hotspot's addresses: no Connect now (it's refused)" back "$(w buttons paused bco)"
check "an older keeper (no \"on\"): as before, joined only" "connect |back" "$(w buttons searching -)|$(w buttons up -)"
has "off for the hotspot's addresses: said, and what to do" "uses the same addresses as the CarPlay and Android Auto hotspot. Restart the head unit" "$(w words paused bco)"
hasnt "... not the channel" channel "$(w words paused bco)"
has "paused for projection: the channel" "channel can't be shared" "$(w words paused bo)"
hasnt "searching with the car on: not said to be off" "car is off" "$(w words searching bo)"
check "beside the second hotspot: CarPlay and Android Auto keep theirs" "Wireless CarPlay and Android Auto keep their own hotspot." "$(w phone up bo)"
check "... without it: off" "Wireless CarPlay and Android Auto are off until this ends." "$(w phone up o)"
has "Connect now beside it: stays on while driving" "stays on while you drive" "$(w lasts waiting b)"
hasnt "... without it: not" "while you drive" "$(w lasts waiting -)"
hasnt "... nor for how long with a phone on that hotspot" "5 minutes" "$(w lasts waiting -)"
has "... beside it: 5 minutes at most then" "with a phone on the CarPlay and Android Auto hotspot, for 5 minutes at most" "$(w lasts waiting b)"
check "a network saved while it searches" "Saved. The head unit is looking for it now." "$(w saved searching bo 'saved: Willows')"
check "... home Wi-Fi off" "Saved. The head unit joins it the next time the car is off in range, or with Connect now in P." "$(w saved waiting b 'saved: Willows')"
check "... not taken by the running client: that" "Saved. The car's Wi-Fi client didn't take it while running: it can join after a restart." \
    "$(w saved searching bo "saved: Willows
the car's Wi-Fi client didn't take it while running: it can join after a restart")"
check "a network forgotten: nothing more to say" "" "$(w note 'forgotten: Willows')"
check "... still in the running client: said" "The car's Wi-Fi client still has it while it runs: gone after a restart." "$(w note "forgotten: Willows
the car's Wi-Fi client still has it while it runs: gone after a restart")"

check "the second hotspot waits for nothing, or an older hmgapid: no line" "|" "$(w second no)|$(w second 'usage: ap2 up')"
has "... for home Wi-Fi: said, with the car's own hotspot meanwhile" "Waiting for home Wi-Fi: once it has connected, the second hotspot starts with the next restart. Until then the car's own" "$(w second after-wifi)"
has "... for a restart only" "Starts with the next restart of the head unit" "$(w second after-restart)"
check "the option's answers: Restart now only where a restart is what it takes" "true true false false" "$(w restarts "on
from the next restart, the second hotspot waits until home Wi-Fi has connected once") $(w restarts "off
the second hotspot starts with the next restart") $(w restarts "on
the second hotspot waits until home Wi-Fi has connected once, then starts with the restart after that") $(w restarts "on
nothing to wait for: the second hotspot or home Wi-Fi has already been in use on this head unit, so the second hotspot starts right away")"
check "... with the second hotspot off: none offered, nothing would start" "false Saved: it counts once the second hotspot is on." "$(w restarts "on
saved: it counts once the second hotspot is on") $(w note "on
saved: it counts once the second hotspot is on")"
check "... shown as a sentence" "The second hotspot starts right away." "$(w note "off
the second hotspot starts right away")"

# a tap on the page asks before it restarts; the only restart without is a dialog's own button (the option's answer)
check "Restart now on the page: asked first" "1 1" "$(grep -c 'a\.restart();' core/app/java/hmgapi/app/HomeWifiPage.java) $(sed -n '/private void chosen(/,/^    }/p' core/app/java/hmgapi/app/HomeWifiPage.java | grep -c 'a\.restart();')"

[ $fail = 0 ] && echo "all Wi-Fi page checks passed"
exit $fail
