#!/bin/sh
# Off-car test of what the Wi-Fi page says and offers for home Wi-Fi's states (core/app/java/hmgapi/app/WifiNow.java):
# next to the second hotspot there's always a way back.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" core/app/java/hmgapi/app/WifiNow.java core/app/java/hmgapi/app/WifiSteps.java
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
check "an older keeper (no \"on\"): Back while it searches too" "back|back|connect " "$(w buttons searching -)|$(w buttons up -)|$(w buttons waiting -)"
check "joined, no address yet: Back only" back "$(w buttons nolease bo)"
check "connected: to what, and how" "connected to Willows, 5 GHz, -61 dBm|connected, 5 GHz, -61 dBm" "$(w words up bo Willows)|$(w words up bo)"
check "for a connection's progress: the hotspot's addresses aren't its channel" "same paused" "$(w step paused bco) $(w step paused bo)"
has "off for the hotspot's addresses: said, and what to do" "uses the same addresses as the CarPlay and Android Auto hotspot. Restart the head unit" "$(w words paused bco)"
hasnt "... not the channel" channel "$(w words paused bco)"
has "paused for projection: the channel" "channel can't be shared" "$(w words paused bo)"
hasnt "searching with the car on: not said to be off" "car is off" "$(w words searching bo)"
has "connecting here, beside the second hotspot: stays on while driving" "stays on while you drive" "$(w lasts waiting b)"
hasnt "... without it: not" "while you drive" "$(w lasts waiting -)"
hasnt "... nor for how long with a phone on that hotspot" "5 minutes" "$(w lasts waiting -)"
has "... beside it: how long it looks, as the connect does (WifiSteps.LIMIT)" "looks for your network for up to $(sed -n 's/.*int LIMIT = \([0-9]*\),.*/\1/p' core/app/java/hmgapi/app/WifiSteps.java) seconds" "$(w lasts waiting b)"
hasnt "... not until it's out of P" "until you shift out of P" "$(w lasts waiting b)"

[ $fail = 0 ] && echo "all home Wi-Fi state checks passed"
exit $fail
