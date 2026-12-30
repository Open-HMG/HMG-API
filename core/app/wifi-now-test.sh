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
has "... the hotspot moves by itself in P: that, no restart" "off for now: your network uses the same addresses as the CarPlay and Android Auto hotspot. In P the hotspot moves to others by itself, then both work" "$(w words paused bcmo)"
has "... home Wi-Fi not on: that too" "by itself once home Wi-Fi is on, then both work" "$(w words paused bcm)"
has "... a restart does it too (a car whose gear can't be read)" "A restart of the head unit does that too" "$(w words paused bcmo)"
check "... Connect now isn't refused then" "connect back" "$(w buttons paused bcmo)"
has "Move the hotspot: what it costs" "Android Auto may not connect again until the head unit restarts" "$(w moving paused bco)"
has "... where Android Auto looks the address up again" "Phones on it drop for a moment. In P, with home Wi-Fi on, this happens by itself." "$(w moving paused bcmo)"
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

[ $fail = 0 ] && echo "all Wi-Fi page checks passed"
exit $fail
