#!/bin/sh
# Off-car test of mods' network asks (Network): what the engine makes of mod.json
# "network" (state/net.rules, the keeper's services.txt line, the plan's lines,
# warnings and overrides), then HMG-API's network keeper (state/net.sh) against a
# fake iptables/ip6tables/ip/getprop that keep their state in files: rules in, the
# stock firewall moving or flushing them, routes and sysctls, changes, down.
# UNIT_SH: the shell to run the keeper with (mksh, the unit's, when it's installed).
# It may carry arguments. A busybox one isn't used here: busybox's shell runs its own
# ip and iptables applets ahead of this test's stand-ins on PATH (the unit's keeper
# runs under mksh, with no busybox), so mksh or bash runs it instead.
set -e
cd "$(dirname "$0")/../.."
case "$UNIT_SH" in *busybox*) UNIT_SH= ;; esac
UNIT_SH=${UNIT_SH:-$(command -v mksh || command -v bash)}
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP"
T=$(mktemp -d)
trap 'rm -rf "$T" "$CP"' EXIT
R=$T/root
D=$R/data/hmgapi
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CEEV.USA.0000.V015 java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }

mkdir -p "$D/mods/cp" "$D/mods/vpn" "$D/mods/bad" "$D/mods/other" "$D/settings"
# the Ioniq 6's wired CarPlay ports, opened on the hotspot (hotspot only: nothing more to allow)
cat > "$D/mods/cp/mod.json" <<'J'
{"id": "cp", "version": "1.0.0",
 "network": {"rules": [
   {"chain": "input", "in": "hotspot", "proto": "tcp+udp", "ports": ["5000-5001", 5020, "6000-6003", 6011, 6020, 6030, 7000], "both_ways": true, "action": "accept"},
   {"chain": "input", "in": "hotspot", "proto": "icmpv6", "action": "accept"}]}}
J
cat > "$D/mods/vpn/mod.json" <<'J'
{"id": "vpn", "version": "1.0.0",
 "network": {"rules": [
   {"table": "nat", "chain": "postrouting", "out": "rmnet+", "from": "hotspot", "action": "masquerade"},
   {"chain": "forward", "in": "hotspot", "out": "rmnet+", "action": "accept", "when": "settings.share"}],
  "routes": [{"to": "10.8.0.0/24", "dev": "tun0", "table": 100}],
  "route_rules": [{"priority": 1000, "fwmark": 16, "table": 100}],
  "sysctl": {"net.ipv4.ip_forward": "1"}}}
J
echo '{"share": true}' > "$D/settings/vpn.json"
cat > "$D/mods/bad/mod.json" <<'J'
{"id": "bad", "version": "1.0.0",
 "network": {"rules": [
   {"chain": "input", "in": "hotspot", "proto": "tcp", "ports": [70000], "action": "accept"},
   {"chain": "sideways", "action": "accept"},
   {"table": "nat", "chain": "postrouting", "ip": 6, "action": "masquerade"},
   {"chain": "input", "in": "wlan0; reboot", "action": "accept"},
   {"chain": "input", "from": "1.2.3.400", "action": "drop"},
   {"chain": "input", "action": "masquerade"},
   {"chain": "input", "in": "hotspot", "proto": "tcp", "ports": [80], "action": "accept", "extra": "-j ACCEPT"}],
  "sysctl": {"kernel.panic": "1", "net.ipv4.ip_forward": "1; reboot"}}}
J
cat > "$D/mods/other/mod.json" <<'J'
{"id": "other", "version": "1.0.0",
 "network": {"rules": [{"chain": "input", "in": "hotspot", "proto": "tcp", "ports": [7000], "action": "drop"}]}}
J

eng publish-state
check "publish runs" 0 $rc
has "bad port refused" "bad: network rule 1: ports: 70000 isn't a port" "$out"
has "unknown chain refused" "bad: network rule 2: \"chain\" sideways isn't one of filter's" "$out"
has "IPv6 nat refused" "bad: network rule 3: nat is IPv4 only" "$out"
has "an interface with shell in it refused" "bad: network rule 4: interface wlan0; reboot" "$out"
has "bad address refused" "bad: network rule 5: address 1.2.3.400" "$out"
has "masquerade only on nat postrouting" "bad: network rule 6: masquerade is for nat postrouting" "$out"
has "no free-form iptables words" "bad: network rule 7: unknown \"extra\"" "$out"
has "only net.* sysctls" "bad: network sysctl kernel.panic: only net." "$out"
has "sysctl values are numbers" "bad: network sysctl net.ipv4.ip_forward: the value must be whole numbers" "$out"
has "risky asks left out with a warning" "WARNING: vpn: network firewall nat postrouting: masquerade out rmnet+ from hotspot (IPv4, 1 rule) left out: not only the hotspot" "$out"
has "... and how to allow them" "add \"vpn\" to overrides.allow_network" "$out"
has "routes need allowing" "WARNING: vpn: network route 10.8.0.0/24 dev tun0 (table 100) left out" "$out"
has "two mods matching the same traffic: whose comes first" "network: cp and other handle the same traffic differently; cp's rule comes first" "$out"
rules=$(cat "$D/state/net.rules")
# 7 port specs x tcp/udp x (dport + sport) = 28 a family (the Ioniq 6 run that worked: 28 IPv4,
# 29 IPv6 with neighbour discovery), plus other's drop
check "CarPlay rules: IPv4" 29 "$(grep -c '^ipt 4 filter HMGAPI_IN ' "$D/state/net.rules")"
check "... IPv6 (and neighbour discovery)" 30 "$(grep -c '^ipt 6 filter HMGAPI_IN ' "$D/state/net.rules")"
has "hotspot: its interface and addresses, which the keeper fills in" "ipt 4 filter HMGAPI_IN -i @HS@ -s @HS4@ -p tcp --dport 5000:5001 -j ACCEPT" "$rules"
has "... link-local over IPv6" "ipt 6 filter HMGAPI_IN -i @HS@ -s fe80::/10 -p udp --sport 7000 -j ACCEPT" "$rules"
has "chain counts first, for the keeper" "chain 4 filter HMGAPI_IN 29
chain 6 filter HMGAPI_IN 30" "$rules"
hasnt "nothing risky without allowing" "MASQUERADE" "$rules"
hasnt "nothing from the bad mod" "--dport 80 " "$rules"
svc=$(grep '^hmgapi net ' "$D/state/services.txt")
has "the keeper runs as HMG-API's own service" "hmgapi net root boot yes script /data/hmgapi/state/net.sh - " "$svc"
check "the keeper script written" yes "$([ -s "$D/state/net.sh" ] && echo yes)"
check "the keeper only uses the unit's commands" "ok    $D/state/net.sh" "$(java -cp "$CP" hmgapi.engine.ScriptCheck core/runtime/unit-commands.txt "$D/state/net.sh" 2>&1 || true)"

eng plan
has "plan: hotspot rule" "network  firewall filter input: accept tcp+udp port 5000-5001,5020,6000-6003,6011,6020,6030,7000 (either way) in hotspot (IPv4+6, 56 rules) [cp]" "$out"
has "plan: risky rule shown as left out" "network  sysctl net.ipv4.ip_forward = 1 (left out unless allowed: a network setting of the whole unit) [vpn]" "$out"

echo '{"overrides": {"allow_network": ["vpn"], "network_order": ["other"]}}' > "$D/settings/hmgapi.json"
eng publish-state
rules=$(cat "$D/state/net.rules")
has "allowed: nat" "ipt 4 nat HMGAPI_POST -o rmnet+ -s @HS4@ -j MASQUERADE" "$rules"
has "allowed: forward (its setting on)" "ipt 4 filter HMGAPI_FWD -i @HS@ -o rmnet+ -s @HS4@ -j ACCEPT" "$rules"
has "allowed: route" "route 4 100 10.8.0.0/24 dev tun0" "$rules"
has "allowed: routing rule" "rule 4 1000 fwmark 16 table 100" "$rules"
has "allowed: sysctl" "sysctl net/ipv4/ip_forward 1" "$rules"
check "network_order: other's rule first" "ipt 4 filter HMGAPI_IN -i @HS@ -s @HS4@ -p tcp --dport 7000 -j DROP" "$(grep -m1 '^ipt 4 filter HMGAPI_IN' "$D/state/net.rules")"
eng plan
has "plan: allowed and said so" "(allowed: a network setting of the whole unit) [vpn]" "$out"
echo '{"share": false}' > "$D/settings/vpn.json"
eng publish-state
hasnt "a rule's \"when\" follows the mod's settings" "HMGAPI_FWD" "$(cat "$D/state/net.rules")"
echo '{"share": true}' > "$D/settings/vpn.json"
: > "$D/mods/other/.disabled"
eng publish-state

# ---- the keeper, against fake tools
F=$T/fake
mkdir -p "$F/bin" "$F/fw" "$F/proc/net/ipv4"
echo 0 > "$F/proc/net/ipv4/ip_forward"
cat > "$F/bin/iptables" <<'S'
#!/bin/bash
# a fake iptables: one file per chain ($FW/<v>/<table>/<chain>), rules as given
v=4; [ "${0##*/}" = ip6tables ] && v=6
t=filter; a=()
while [ $# -gt 0 ]; do if [ "$1" = -t ]; then t=$2; shift 2; else a+=("$1"); shift; fi; done
set -- "${a[@]}"
[ $v = 6 ] && [ $t = nat ] && { echo "ip6tables: can't initialize table nat" >&2; exit 3; }
d=$FW/$v/$t; mkdir -p "$d"
stock() { case $1 in INPUT|OUTPUT|FORWARD|PREROUTING|POSTROUTING) return 0 ;; esac; return 1; }
op=$1 c=$2; shift 2
f=$d/$c
if ! stock "$c" && [ "$op" != -N ] && [ ! -f "$f" ]; then echo "iptables: No chain/target/match by that name." >&2; exit 1; fi
case $op in
    -S) if stock "$c"; then echo "-P $c DROP"; else echo "-N $c"; fi
        [ -f "$f" ] && while IFS= read -r l; do echo "-A $c $l"; done < "$f"; exit 0 ;;
    -N) [ -f "$f" ] && { echo "iptables: Chain already exists." >&2; exit 1; }; : > "$f" ;;
    -F) : > "$f" ;;
    -X) grep -qx -- "-j $c" "$d"/* 2>/dev/null && { echo "iptables: Too many links." >&2; exit 1; }; rm -f "$f" ;;
    -D) grep -qx -- "$*" "$f" 2>/dev/null || exit 1
        awk -v r="$*" '!done && $0 == r { done = 1; next } { print }' "$f" > "$f.new"; mv "$f.new" "$f" ;;
    -I) n=1; case $1 in [0-9]*) n=$1; shift ;; esac   # at position n (1: first)
        touch "$f"; awk -v n="$n" -v r="$*" 'NR == n { print r; done = 1 } { print } END { if (!done) print r }' "$f" > "$f.new"; mv "$f.new" "$f" ;;
    -A) echo "$*" >> "$f" ;;
esac
S
cp "$F/bin/iptables" "$F/bin/ip6tables"
cat > "$F/bin/ip" <<'S'
#!/bin/bash
# a fake ip: routes as "<to> <rest> table <t>" lines, routing rules as "<prio>:\t<rest>"
v=4; case $1 in -4) shift ;; -6) v=6; shift ;; esac
o=$1 c=$2; shift 2
f=$FW/ip$v.$o; touch "$f"
case $o.$c in
    route.show) grep -- "^$1 .* table $3\$" "$f" || true ;;
    route.replace|route.del) n=$#; tb=${!n}; grep -v -- "^$1 .* table $tb\$" "$f" > "$f.new"; mv "$f.new" "$f"
        [ $c = replace ] && echo "$*" >> "$f" ;;
    rule.show) echo "0:	from all lookup local"; cat "$f" ;;
    rule.add) p=$2; shift 2; printf '%s:\t%s\n' "$p" "$*" >> "$f" ;;
    rule.del) grep -v "^$2:" "$f" > "$f.new"; mv "$f.new" "$f" ;;
esac
S
printf '#!/bin/sh\ncat "$FW/prop" 2>/dev/null\n' > "$F/bin/getprop"
printf '#!/bin/sh\necho "$*" >> "$FW/logcat"\n' > "$F/bin/log"   # the unit's toolbox log: logcat's HMG-API tag
chmod +x "$F/bin/"*
keeper() { FW=$F/fw HMGAPI_PROCSYS=$F/proc PATH=$F/bin:$PATH $UNIT_SH "$D/state/net.sh" "$@" 2>&1; }
ipt() { FW=$F/fw PATH=$F/bin:$PATH iptables "$@"; }
first() { ipt "$@" | grep -m1 '^-A ' || true; }
# the stock firewall: INPUT jumps to WLIST_IN, which sends each interface to its own whitelist
stockfw() { ipt -N WL_WLAN0_IN; ipt -A WL_WLAN0_IN -p udp --dport 53 -j ACCEPT; ipt -N WLIST_IN; ipt -A WLIST_IN -i wlan0 -j WL_WLAN0_IN; ipt -A INPUT -j WLIST_IN; }
stockfw

echo running > "$F/fw/prop"
check "waits while the stock firewall loads" "" "$(keeper once)"
check "... nothing in yet" no "$([ -f "$D/state/net.applied" ] && echo yes || echo no)"
echo stopped > "$F/fw/prop"
log=$(keeper once)
has "rules in" "in: 60 firewall rule(s), 1 route(s), 1 routing rule(s), 1 setting(s)" "$log"
has "... in HMG-API's log tag too" "-p i -t HMG-API [hmgapi:net] in: 60 firewall rule(s)" "$(cat "$F/fw/logcat")"
hasnt "... without the time (logcat has its own)" "[hmgapi:net] 1" "$(cat "$F/fw/logcat")"
hasnt "nothing refused" "refused" "$log"
check "HMG-API's chain first in INPUT" "-A INPUT -j HMGAPI_IN" "$(first -S INPUT)"
check "the stock chain still there after it" "-A INPUT -j WLIST_IN" "$(ipt -S INPUT | grep -- '-A' | sed -n 2p)"
check "every rule in HMGAPI_IN" 28 "$(ipt -S HMGAPI_IN | grep -c '^-A')"
has "... the hotspot filled in: wlan0 and its addresses" "-A HMGAPI_IN -i wlan0 -s 192.168.0.0/24 -p tcp --dport 5000:5001 -j ACCEPT" "$(ipt -S HMGAPI_IN)"
has "... in the nat rule too" "-A HMGAPI_POST -o rmnet+ -s 192.168.0.0/24 -j MASQUERADE" "$(ipt -t nat -S HMGAPI_POST)"
check "IPv6 too" 29 "$(FW=$F/fw PATH=$F/bin:$PATH ip6tables -S HMGAPI_IN | grep -c '^-A')"
check "nat chain first in POSTROUTING" "-A POSTROUTING -j HMGAPI_POST" "$(first -t nat -S POSTROUTING)"
check "sysctl set" 1 "$(cat "$F/proc/net/ipv4/ip_forward")"
check "... its stock value kept" 0 "$(cat "$D/state/net-stock/net:ipv4:ip_forward")"
check "route in" "10.8.0.0/24 dev tun0 table 100" "$(cat "$F/fw/ip4.route")"
has "routing rule in" "1000:	fwmark 16 table 100" "$(cat "$F/fw/ip4.rule")"
check "all there: a check is quiet" "" "$(keeper once)"

ipt -I INPUT 1 -j WLIST_IN   # the stock firewall jumps to its own chain first again
has "moved behind the stock chain: put back" "firewall rules put back" "$(keeper once)"
check "... first again" "-A INPUT -j HMGAPI_IN" "$(first -S INPUT)"
# another tool's chain that only accepts may go first: HMG-API's rules still see everything else
ipt -N OTHER_CP_IN; ipt -A OTHER_CP_IN -i wlan0 -p tcp --dport 7000 -j ACCEPT; ipt -I INPUT 1 -j OTHER_CP_IN
check "an accept-only chain ahead: left there, nothing redone" "" "$(keeper once)"
check "... it stays first" "-A INPUT -j OTHER_CP_IN" "$(first -S INPUT)"
ipt -I INPUT 1 -i wlan0 -j DROP
has "a drop ahead: HMG-API's chain first again" "firewall rules put back" "$(keeper once)"
check "... first" "-A INPUT -j HMGAPI_IN" "$(first -S INPUT)"
rm -rf "$F/fw/4" "$F/fw/6"   # the stock firewall flushed everything
stockfw
has "flushed: put back" "firewall rules put back" "$(keeper once)"
check "... all of them" 28 "$(ipt -S HMGAPI_IN | grep -c '^-A')"
: > "$F/fw/ip4.route"   # a Wi-Fi restart took the route
has "route put back" "route 10.8.0.0/24 dev tun0 (table 100) in" "$(keeper once)"

: > "$D/mods/vpn/.disabled"
eng publish-state
has "a mod off: the keeper stays to take its asks out" "hmgapi net " "$(cat "$D/state/services.txt")"
log=$(keeper once)
has "changed: everything out, the rest back in" "everything out" "$log"
has "... and in again" "in: 57 firewall rule(s), 0 route(s), 0 routing rule(s), 0 setting(s)" "$log"
check "sysctl back to stock" 0 "$(cat "$F/proc/net/ipv4/ip_forward")"
check "nat chain gone" "" "$(first -t nat -S POSTROUTING)"
check "route gone" "" "$(cat "$F/fw/ip4.route")"
hasnt "routing rule gone" "1000:" "$(cat "$F/fw/ip4.rule")"

: > "$D/mods/cp/.disabled"
eng publish-state
keeper once >/dev/null
check "nothing wanted: HMG-API's chain gone" "-A INPUT -j WLIST_IN" "$(first -S INPUT)"
check "... and nothing applied" no "$([ -f "$D/state/net.applied" ] && echo yes || echo no)"
eng publish-state
has "mods still on: the keeper stays, for their cellular block" "hmgapi net " "$(cat "$D/state/services.txt")"
: > "$D/mods/other/.disabled"; : > "$D/mods/bad/.disabled"
eng publish-state
keeper once >/dev/null
check "no mods: their cellular block out" no "$([ -f "$D/state/mods-net.applied" ] && echo yes || echo no)"
eng publish-state
check "no keeper once nothing is in" "" "$(grep '^hmgapi net ' "$D/state/services.txt")"

rm "$D/mods/cp/.disabled" "$D/mods/vpn/.disabled" "$D/mods/other/.disabled" "$D/mods/bad/.disabled"
eng publish-state
keeper once >/dev/null
keeper down >/dev/null
check "down (the uninstaller): INPUT stock" "-A INPUT -j WLIST_IN" "$(first -S INPUT)"
check "... no HMG-API chains" "" "$(ls "$F/fw/4/filter" "$F/fw/4/nat" "$F/fw/6/filter" | grep HMGAPI || true)"
check "... sysctl stock" 0 "$(cat "$F/proc/net/ipv4/ip_forward")"

# ---- ap2 mode: the projection hotspot on tether (the home Wi-Fi keeper's), wlan0 the car's Wi-Fi client
ipt6() { FW=$F/fw PATH=$F/bin:$PATH ip6tables "$@"; }
stockfw6() { ipt6 -N WLIST_IN; ipt6 -A INPUT -j WLIST_IN; }
stockfw6
mkdir -p "$F/proc/kernel/random" "$D/settings/allow" "$D/wifi/ap2"
echo boot-1 > "$F/proc/kernel/random/boot_id"
# ap2 mode as the keeper publishes it for this boot (public/ap2.json): the switch alone isn't it
a2on() { mkdir -p "$D/public"; echo "{\"mode\": \"on\", \"boot\": \"${1:-boot-1}\", \"state\": 13, \"iface\": \"${2:-tether}\", \"channel\": 6, \"gen\": 1, \"apmode\": 2}" > "$D/public/ap2.json"; }
: > "$D/settings/allow/wifi_ap2"
keeper once >/dev/null
check "the switch alone (no keeper's word for this boot): the hotspot rules stay on wlan0" 0 "$(ipt -S HMGAPI_IN | grep -c -- '-i tether')"
a2on boot-0; keeper once >/dev/null
check "... nor the keeper's from before a restart" 0 "$(ipt -S HMGAPI_IN | grep -c -- '-i tether')"
a2on
log=$(keeper once)
hasnt "ap2 mode, its hotspot not up yet: nothing of tether's own" "tether's own" "$log"
check "... the mods' hotspot rules never on wlan0 (the client now)" 0 "$(ipt -S HMGAPI_IN | grep -c -- '-i wlan0')"
has "... but on tether" "-A HMGAPI_IN -i tether -s 192.168.0.0/24 -p tcp --dport 7000 -j DROP" "$(ipt -S HMGAPI_IN)"
check "... no chain of tether's own yet" "" "$(ls "$F/fw/4/filter" "$F/fw/6/filter" | grep A2 || true)"
echo boot-0 > "$D/wifi/ap2/active"; echo 192.168.77 > "$D/wifi/ap2/subnet"
log=$(keeper once)
hasnt "a hotspot from before a restart: nothing of its own" "tether's own" "$log"
echo boot-1 > "$D/wifi/ap2/active"
log=$(keeper once)
has "the hotspot up: tether's own rules in (the stock firewall has none for it)" "72 of them tether's own (the projection hotspot, subnet 192.168.77.0/24)" "$log"
check "... the mods' chain first in INPUT" "-A INPUT -j HMGAPI_IN" "$(first -S INPUT)"
check "... tether's right after it, ahead of the stock whitelist" "-A INPUT -j HMGAPI_A2IN
-A INPUT -j WLIST_IN" "$(ipt -S INPUT | grep -- '^-A' | sed -n 2,3p)"
a2in=$(ipt -S HMGAPI_A2IN)
check "... IPv4: DHCP, DNS, Bonjour and the projection ports" 35 "$(echo "$a2in" | grep -c '^-A')"
has "... DHCP from any address (the phone has none yet)" "-A HMGAPI_A2IN -i tether -p udp --dport 67 -j ACCEPT" "$a2in"
has "... Bonjour from its subnet" "-A HMGAPI_A2IN -i tether -s 192.168.77.0/24 -p udp --dport 5353 -j ACCEPT" "$a2in"
has "... CarPlay's ports either way" "-A HMGAPI_A2IN -i tether -s 192.168.77.0/24 -p tcp --sport 7000 -j ACCEPT" "$a2in"
has "... Android Auto's" "-A HMGAPI_A2IN -i tether -s 192.168.77.0/24 -p tcp --dport 40515 -j ACCEPT" "$a2in"
hasnt "... nothing on wlan0" "wlan0" "$a2in"
check "... everything out on tether, as the stock hotspot on wlan0" "-A HMGAPI_A2OUT -o tether -j ACCEPT" "$(ipt -S HMGAPI_A2OUT | grep '^-A')"
check "... IPv6 out on tether too (neighbour discovery, the phone's link-local address)" "-A HMGAPI_A2OUT -o tether -j ACCEPT" "$(ipt6 -S HMGAPI_A2OUT | grep '^-A')"
has "... and in IPv6 OUTPUT" "-A OUTPUT -j HMGAPI_A2OUT" "$(ipt6 -S OUTPUT)"
check "... after the mods' cellular block, which stays first in OUTPUT" "-A OUTPUT -j HMGAPI_CELL
-A OUTPUT -j HMGAPI_A2OUT" "$(ipt -S OUTPUT | grep -- '^-A' | sed -n 1,2p)"
a2in6=$(ipt6 -S HMGAPI_A2IN)
check "... IPv6 link-local: neighbour discovery, Bonjour, the projection ports" 35 "$(echo "$a2in6" | grep -c '^-A')"
has "... neighbour discovery" "-A HMGAPI_A2IN -i tether -s fe80::/10 -p icmpv6 -j ACCEPT" "$a2in6"
has "the mods' hotspot rules: tether and its subnet" "-A HMGAPI_IN -i tether -s 192.168.77.0/24 -p tcp --dport 7000 -j DROP" "$(ipt -S HMGAPI_IN)"
has "... in nat too" "-A HMGAPI_POST -o rmnet+ -s 192.168.77.0/24 -j MASQUERADE" "$(ipt -t nat -S HMGAPI_POST)"
check "... still none on wlan0" 0 "$(ipt -S HMGAPI_IN | grep -c -- '-i wlan0')"
check "all there: a check is quiet" "" "$(keeper once)"
# the keeper published wlan1 (a driver that wouldn't make tether): the second hotspot's rules and the mods' follow it
a2on boot-1 wlan1; keeper once >/dev/null
has "the hotspot on wlan1 (the driver wouldn't make tether): its own rules there" "-A HMGAPI_A2IN -i wlan1 -p udp --dport 67 -j ACCEPT" "$(ipt -S HMGAPI_A2IN)"
has "... the mods' hotspot rules too" "-A HMGAPI_IN -i wlan1 -s 192.168.77.0/24 -p tcp --dport 7000 -j DROP" "$(ipt -S HMGAPI_IN)"
check "... none left on tether" 0 "$({ ipt -S HMGAPI_A2IN; ipt -S HMGAPI_IN; ipt6 -S HMGAPI_A2IN; } | grep -c -- '-i tether')"
a2on boot-1; keeper once >/dev/null
has "... back on tether once it says so" "-A HMGAPI_A2IN -i tether -p udp --dport 67 -j ACCEPT" "$(ipt -S HMGAPI_A2IN)"
echo 1 > "$D/wifi/ap2/apmode"; keeper once >/dev/null
check "the owner's own hotspot on tether (apMode 1): DHCP, DNS and Bonjour, no projection ports" "6 3" "$(ipt -S HMGAPI_A2IN | grep -c '^-A') $(ipt6 -S HMGAPI_A2IN | grep -c '^-A')"
hasnt "... CarPlay's and Android Auto's ports not opened" "7000" "$(ipt -S HMGAPI_A2IN; ipt6 -S HMGAPI_A2IN)"
echo 2 > "$D/wifi/ap2/apmode"; keeper once >/dev/null
check "the projection hotspot again: its ports back" "35 35" "$(ipt -S HMGAPI_A2IN | grep -c '^-A') $(ipt6 -S HMGAPI_A2IN | grep -c '^-A')"
check "... no lock left after a pass" no "$([ -d "$D/state/.net.lock" ] && echo yes || echo no)"
sh -c 'exit 0' & dead=$!; wait $dead; mkdir "$D/state/.net.lock"; echo $dead > "$D/state/.net.lock/pid"
check "a pass that died holding the lock: taken over" "" "$(keeper once)"
check "... and let go" no "$([ -d "$D/state/.net.lock" ] && echo yes || echo no)"
sleep 60 & live=$!
mkdir "$D/state/.net.lock"; echo "boot-0 $live" > "$D/state/.net.lock/pid"
check "a lock from another boot, its pid alive now (another process): taken over" "" "$(keeper once)"
mkdir "$D/state/.net.lock"; echo "$(cat "$F/proc/kernel/random/boot_id") $live" > "$D/state/.net.lock/pid"
r=0; out=$(keeper once) || r=$?   # (it waits its 30 s first)
has "a live pass of this boot holding it: waited for, then said" "another pass is still running" "$out"
rm -rf "$D/state/.net.lock"; kill $live 2>/dev/null; wait $live 2>/dev/null || true
# the owner's hotspot sharing the car's hotspot connection (wifi.sh: ap2/data.up): FORWARD tether -> it
cell=$(ipt -S HMGAPI_CELL)
echo "rmnet1 192.168.77" > "$D/wifi/ap2/data.up"
keeper once >/dev/null
check "sharing, no stock FORWARD whitelist: no forward rule of its own" "" "$(ls "$F/fw/4/filter" | grep A2FWD || true)"
ipt -N WLIST_FW; ipt -A FORWARD -j WLIST_FW
has "sharing, the stock FORWARD whitelist: tether's forward rule in" "everything out" "$(keeper once)"
check "... the phones' traffic to the hotspot connection only" "-A HMGAPI_A2FWD -i tether -s 192.168.77.0/24 -o rmnet1 -j ACCEPT" "$(ipt -S HMGAPI_A2FWD | grep '^-A')"
check "... after the mods' own chain, ahead of the stock whitelist" "-A FORWARD -j HMGAPI_FWD|-A FORWARD -j HMGAPI_A2FWD|-A FORWARD -j WLIST_FW" "$(ipt -S FORWARD | grep '^-A' | paste -sd'|' -)"
check "... mods still kept off cellular: the block first in OUTPUT, every rule there" "-A OUTPUT -j HMGAPI_CELL|$cell" "$(first -S OUTPUT)|$(ipt -S HMGAPI_CELL)"
hasnt "... nothing of the sort in OUTPUT" "rmnet1" "$(ipt -S OUTPUT; ipt -S HMGAPI_A2OUT)"
check "... a pass after: quiet" "" "$(keeper once)"
echo "rmnet1 10.9.9" > "$D/wifi/ap2/data.up"
keeper once >/dev/null
check "a data.up for another subnet: no forward rule" "" "$(ls "$F/fw/4/filter" | grep A2FWD || true)"
echo "rm;x 192.168.77" > "$D/wifi/ap2/data.up"
keeper once >/dev/null
check "an interface that isn't one: no forward rule" "" "$(ls "$F/fw/4/filter" | grep A2FWD || true)"
rm -f "$D/wifi/ap2/data.up"; keeper once >/dev/null
check "not shared any more: gone" "" "$(ls "$F/fw/4/filter" | grep A2FWD || true)"
ipt -N HMGAPI_HOMELO; ipt -A HMGAPI_HOMELO -i wlan0 -d 127.0.0.0/8 -j DROP; ipt -I INPUT 1 -j HMGAPI_HOMELO
check "home Wi-Fi's 127.x guard first in INPUT: left there, nothing redone" "" "$(keeper once)"
ipt -D INPUT -j HMGAPI_HOMELO; ipt -X HMGAPI_HOMELO
echo running > "$F/fw/prop"
check "the stock firewall loading: waits" "" "$(keeper once)"
rm -rf "$F/fw/4" "$F/fw/6"; stockfw; stockfw6   # ... and it flushed everything
echo stopped > "$F/fw/prop"
has "loaded again: put back" "firewall rules put back" "$(keeper once)"
check "... tether's too" 35 "$(ipt -S HMGAPI_A2IN | grep -c '^-A')"
check "... in order" "-A INPUT -j HMGAPI_IN
-A INPUT -j HMGAPI_A2IN" "$(ipt -S INPUT | grep -- '^-A' | sed -n 1,2p)"
echo 172.20.77 > "$D/wifi/ap2/subnet"   # back up on another subnet
log=$(keeper once)
has "another subnet: out and in again" "everything out" "$log"
has "... on the new subnet" "-A HMGAPI_A2IN -i tether -s 172.20.77.0/24 -p tcp --dport 7000 -j ACCEPT" "$(ipt -S HMGAPI_A2IN)"
has "... the mods' too" "-A HMGAPI_IN -i tether -s 172.20.77.0/24 -p tcp --dport 7000 -j DROP" "$(ipt -S HMGAPI_IN)"
echo '1.2.3;x' > "$D/wifi/ap2/subnet"
hasnt "a subnet that isn't one: nothing of tether's own" "tether's own" "$(keeper once)"
echo 172.20.77 > "$D/wifi/ap2/subnet"; keeper once >/dev/null
rm -f "$D/wifi/ap2/active" "$D/wifi/ap2/subnet"   # ap2 down
log=$(keeper once)
has "the hotspot down: its rules out" "everything out" "$log"
check "... tether's own chains gone" "" "$(ls "$F/fw/4/filter" "$F/fw/6/filter" | grep A2 || true)"
check "... the stock chains as they were" "-A INPUT -j HMGAPI_IN
-A INPUT -j WLIST_IN" "$(ipt -S INPUT | grep -- '^-A')"
has "... the mods' hotspot rules stay on tether (ap2 mode)" "-A HMGAPI_IN -i tether -s 192.168.0.0/24" "$(ipt -S HMGAPI_IN)"
rm -f "$D/settings/allow/wifi_ap2"; echo '{"mode": "off"}' > "$D/public/ap2.json"
keeper once >/dev/null
has "ap2 mode off: the hotspot on wlan0 again" "-A HMGAPI_IN -i wlan0 -s 192.168.0.0/24 -p tcp --dport 7000 -j DROP" "$(ipt -S HMGAPI_IN)"
check "... none on tether" 0 "$(ipt -S HMGAPI_IN | grep -c -- '-i tether')"
: > "$D/settings/allow/wifi_ap2"; echo '{"mode": "fallback", "boot": "boot-1", "state": 11, "iface": "tether", "channel": 0, "gen": 3, "apmode": 2, "ready": true}' > "$D/public/ap2.json"
keeper once >/dev/null
has "fallen back to the car's own hotspot this boot (switch on): the hotspot rules on wlan0" "-A HMGAPI_IN -i wlan0 -s 192.168.0.0/24 -p tcp --dport 7000 -j DROP" "$(ipt -S HMGAPI_IN)"
check "... none on tether" 0 "$(ipt -S HMGAPI_IN | grep -c -- '-i tether')"
rm -f "$D/settings/allow/wifi_ap2"
# a car without the stock whitelist firewall: nothing of tether's own, the mods' hotspot rules on tether
keeper down >/dev/null; rm -rf "$F/fw/4" "$F/fw/6"
: > "$D/settings/allow/wifi_ap2"; a2on; echo boot-1 > "$D/wifi/ap2/active"; echo 192.168.77 > "$D/wifi/ap2/subnet"
log=$(keeper once)
hasnt "no stock firewall: no rules of tether's own" "tether's own" "$log"
check "... no chains of its own" "" "$(ls "$F/fw/4/filter" "$F/fw/6/filter" | grep A2 || true)"
has "... the mods' hotspot rules on tether" "-A HMGAPI_IN -i tether -s 192.168.77.0/24 -p tcp --dport 7000 -j DROP" "$(ipt -S HMGAPI_IN)"
stockfw; stockfw6
has "the stock firewall loaded later: tether's rules in then" "72 of them tether's own" "$(keeper once)"
keeper down >/dev/null
check "down: no HMG-API chains, tether's included" "" "$(ls "$F/fw/4/filter" "$F/fw/4/nat" "$F/fw/6/filter" | grep HMGAPI || true)"
rm -rf "$D/settings/allow/wifi_ap2" "$D/wifi" "$D/public/ap2.json"

# ---- the Car Report's network section (canned tool output; the stock firewall from the car's init)
B=$F/rbin
mkdir -p "$B" "$R/system/etc" "$R/proc/sys/net/ipv4"
printf 'service iptrules /system/bin/sh /system/etc/iptrules.sh\n    oneshot\nservice ueventd /sbin/ueventd\n' > "$R/init.daudio.rc"
printf '#!/system/bin/sh\niptables -P INPUT DROP\niptables -N WL_NCM0_IN\n' > "$R/system/etc/iptrules.sh"
echo 0 > "$R/proc/sys/net/ipv4/ip_forward"
cat > "$B/iptables" <<'S'
#!/bin/sh
[ -z "$WARN" ] || echo "WARNING: linker: $WARN" >&2
case "${0##*/} $*" in *"${NOREAD:-@}"*) echo "$NOREAD: can't initialize" >&2; exit 4 ;; *"${EMPTY:-@}"*) ;; "ip6tables "*"-t mangle -L"*) printf 'Chain HMGAPI_X (0 references)\n' ;; *"-t mangle -L"*) printf 'Chain POSTROUTING (policy ACCEPT 900 packets, 64000 bytes)\n    pkts      bytes target     prot opt in     out     source               destination\n     429    31000 HMGAPI_HOMECELL  all  --  *      *       0.0.0.0/0            0.0.0.0/0\n\nChain HMGAPI_HOMECELL (1 references)\n    pkts      bytes target     prot opt in     out     source               destination\n     429    31000 DROP       all  --  *      rmnet+  0.0.0.0/0            0.0.0.0/0            mark match 0x2951\n' ;; *"-t nat -L"*) printf 'Chain HMGAPI_HOMEOUT (1 references)\n    pkts      bytes target     prot opt in     out     source               destination\n       7      420 MASQUERADE  all  --  *      wlan0   0.0.0.0/0            0.0.0.0/0            mark match 0x2951\n' ;; *-S*) printf -- '-P INPUT DROP\n-N WLIST_IN\n-N WL_NCM0_IN\n-A WL_NCM0_IN -p tcp --dport 7000 -j ACCEPT\n-A st_mangle_EXEMPT -d 100.77.12.34/32 -j MARK --set-xmark 0x1/0xffffffff\n-A st_mangle_EXEMPT -d 198.51.100.7/32 -j MARK --set-xmark 0x1/0xffffffff\n-A st_mangle_EXEMPT -d 172.16.172.10/32 -j MARK --set-xmark 0x1/0xffffffff\n' ;; *) printf 'Chain INPUT (policy DROP 12 packets, 3400 bytes)\n'; [ -z "$CELL" ] || printf 'Chain HMGAPI_CELL (1 references)\n    pkts      bytes target     prot opt in     out     source               destination\n      12      720 REJECT     all  --  *      rmnet+  0.0.0.0/0            0.0.0.0/0            owner GID match 2950\n'; printf 'Chain st_mangle_EXEMPT (1 references)\n    0     0 MARK       all  --  *      *       0.0.0.0/0            100.77.12.34         MARK set 0x1\n' ;; esac
S
cp "$B/iptables" "$B/ip6tables"
cat > "$B/ip" <<'S'
#!/bin/sh
case "$*" in
    "-o addr show") printf '1: wlan0    inet 192.168.0.1/24 brd 192.168.0.255 scope global wlan0\n4: rmnet0    inet 100.77.12.34/30 scope global rmnet0\n1: wlan0    inet6 fe80::21a:2bff:fe3c:4d5e/64 scope link\n4: rmnet0    inet6 2600:1010:b04e:1234:5678:9abc:def0:1234/64 scope global\n' ;;
    "-o link show") printf '1: wlan0: <BROADCAST,UP> mtu 1500 state UP link/ether 00:1a:2b:3c:4d:5e brd ff:ff:ff:ff:ff:ff\n' ;;
    *) echo "default via 100.77.12.33 dev rmnet0" ;;
esac
S
printf '#!/bin/sh\necho "[  612.1] NFLOG_IN IN=wlan0 OUT= MAC=33:33:00:00:00:01:aa:bb:cc:dd:ee:ff:86:dd SRC=fe80:0000:0000:0000:1c2d:3eff:fe4f:5a6b DST=fe80:0000:0000:0000:021a:2bff:fe3c:4d5e PROTO=TCP SPT=49152 DPT=5001"\necho "[  613.0] wlan0: associated"\n' > "$B/dmesg"
chmod +x "$B/"*
# the keeper's log goes in too: a line with addresses in it (a mod's route, a phone) is scrubbed like the rest
mkdir -p "$D/logs/hmgapi"
printf '11-14 08:00:01 route 203.0.113.77 via wlan0\n11-14 08:00:02 peer 0c:1d:2e:3f:4a:5b fe80::e1d:2eff:fe3f:4a5b\n11-14 08:00:03 hotspot 192.168.0.1 up\n11-14 08:00:04 a tool said: 2026-11-14 08:00:04.120 no\n' > "$D/logs/hmgapi/net.log"
# and the Wi-Fi keeper's: network names (saved and seen), a config line and addresses never go in
mkdir -p "$R/data/misc/wifi" "$D/wifi"
printf 'network={\n\tssid="Lieberhaus 5G"\n\tpsk="hunter22hunter"\n}\n' > "$R/data/misc/wifi/wpa_supplicant.conf"
printf '5180\t-60\t[WPA2-PSK-CCMP]\tNeighbourNet\n' > "$D/wifi/seen"
printf '11-14 07:59:00 from the older file\n' > "$D/logs/hmgapi/wifi.log.1"
printf '11-14 08:01:00 the car off: the hotspot off, the car'"'"'s Wi-Fi client on (ok)\n11-14 08:01:30 joined Lieberhaus 5G on 5180 MHz, 10.1.4.20 via 10.1.0.1\n11-14 08:01:31 NeighbourNet seen\n11-14 08:01:32 hostapd: bad line ssid=CarHotspot wpa_passphrase=abcdefgh\n11-14 17:42:10 back from a suspend (34838 s): the projection AP checked again\n  a line of its own\n11-14 17:42:15 home Wi-Fi lost\n11-14 17:43:15 the hotspot that was on wlan0, now on tether: 11-14 17:43:12 projection: home Wi-Fi moved to 5 GHz for the hotspot (OK) up\n11-14 06:00:00 the clock was set back\n' > "$D/logs/hmgapi/wifi.log"
set +e
# ZZEV: a model code no car has (CEEV, used before, is the Ioniq 6 since its map came in)
out=$(PATH=$B:$PATH HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=ZZEV.USA.0000.V015 HMGAPI_PROPS="init.svc.iptrules=stopped" java -cp "$CP" hmgapi.engine.Engine report 2>&1); rc=$?
set -e
check "report runs" 0 $rc
has "report: network summary for the owner" "network: firewall iptrules (stopped); IPv4 input DROP, 2 chains" "$out"
j=$(cat "$D"/public/reports/*.json)
has "report: the stock firewall script" "iptables -N WL_NCM0_IN" "$j"
has "report: the rules" "-A WL_NCM0_IN -p tcp --dport 7000 -j ACCEPT" "$j"
has "report: the drop, its port kept" "DPT=5001" "$j"
hasnt "report: no MAC from the drop" "aa:bb:cc" "$j"
hasnt "report: no MAC from links" "00:1a:2b" "$j"
hasnt "report: no phone address (link-local from its MAC)" "1c2d" "$j"
has "report: link-local kept as such" "SRC=fe80::[removed]" "$j"
hasnt "report: no modem IPv4" "100.77.12.34" "$j"
has "report: Android's mobile-data chain kept, its addresses scrubbed" "-A st_mangle_EXEMPT -d 100.77.x.x/32 -j MARK" "$j"
hasnt "report: no carrier server IPv4 from the rules" "198.51.100.7" "$j"
has "report: private addresses in the rules kept" "172.16.172.10/32" "$j"
has "report: the rules' ports and policies kept" "-A WL_NCM0_IN -p tcp --dport 7000 -j ACCEPT" "$j"
has "report: ... cut to its network" "inet 100.77.x.x/30" "$j"
hasnt "report: no modem IPv6" "b04e" "$j"
has "report: hotspot address kept" "inet 192.168.0.1/24" "$j"
has "report: the keeper's log is there" "hotspot 192.168.0.1 up" "$j"
hasnt "report: keeper log, no public IPv4" "203.0.113.77" "$j"
has "report: keeper log, ... cut to its network" "route 203.0.x.x via wlan0" "$j"
hasnt "report: keeper log, no MAC" "0c:1d:2e" "$j"
hasnt "report: keeper log, no address made from a MAC" "4a5b" "$j"
has "report: nat counters" "MASQUERADE  all" "$j"
has "report: mangle counters, where a post-reroute DROP is counted" "429    31000 DROP" "$j"
has "report: the summary names HMG-API's own drops by table and chain" "HMG-API's rules dropped or refused: 429 (IPv4 mangle HMGAPI_HOMECELL 429)" "$out"
has "... the mods' own rules are said to be the mods'" "; mods' network rules in: " "$out"
again() { env "$@" PATH="$B:$PATH" HMGAPI_ROOT="$R" HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=ZZEV.USA.0000.V015 java -cp "$CP" hmgapi.engine.Engine report 2>&1 | grep '^network: ' || true; }
has "report: mangle counters that can't be read: not \"none\"" "HMG-API's rules dropped or refused: none counted (IPv4 mangle not readable, IPv6 mangle not readable)" "$(again NOREAD='-t mangle -L')"
has "... nor when nothing comes back" "HMG-API's rules dropped or refused: none counted (IPv4 mangle not readable, IPv6 mangle not readable)" "$(again EMPTY='-t mangle -L')"
has "... another table's: named next to what was counted" "HMG-API's rules dropped or refused: 429 (IPv4 mangle HMGAPI_HOMECELL 429, IPv4 nat not readable)" "$(again NOREAD='-t nat -L')"
has "... a warning before the counters: read all the same" "HMG-API's rules dropped or refused: 429 (IPv4 mangle HMGAPI_HOMECELL 429)" "$(again WARN='unused DT entry')"
hasnt "... and not called unreadable" "not readable" "$(again WARN='unused DT entry')"
has "... a warning and no counters: not \"none\"" "none counted (IPv4 mangle not readable, IPv6 mangle not readable)" "$(again WARN='unused DT entry' EMPTY='-t mangle -L')"
has "... mods kept off mobile data: counted apart" "HMG-API's rules dropped or refused: 429 (IPv4 mangle HMGAPI_HOMECELL 429); mods kept off mobile data: 24" "$(again CELL=1)"
has "report: the Wi-Fi keeper's log is there" "the hotspot off, the car's Wi-Fi client on" "$j"
has "... after hmgapid's older file" '"+0 s from the older file"' "$j"
has "... seconds since its first line" "+150 s joined [network] on 5180 MHz" "$j"
has "... a long gap: only that it was later, not how long (the car stood), nor how long a suspend took" '"(later) +0 s back from a suspend: the projection AP checked again"' "$j"
has "... a line without a time: as it is" '"  a line of its own"' "$j"
has "... and the count goes on from there" '"+5 s home Wi-Fi lost"' "$j"
has "... a line that quotes another one: that one's date and time out too" '"+65 s the hotspot that was on wlan0, now on tether: projection: home Wi-Fi moved to 5 GHz for the hotspot (OK) up"' "$j"
has "... in the network keeper's log too" '"+3 s a tool said: no"' "$j"
has "... the clock set back: the count starts again" '"(later) +0 s the clock was set back"' "$j"
has "... the network keeper's the same" '"+2 s hotspot 192.168.0.1 up"' "$j"
check "... no date or clock time from either log" "" "$(printf '%s' "$j" | grep -oE '11-14|0[678]:[0-9]{2}:[0-9]{2}|17:4[23]' || true)"
hasnt "... no saved network's name" "Lieberhaus" "$j"
hasnt "... no seen network's name" "NeighbourNet" "$j"
hasnt "... no key" "hunter22" "$j"
hasnt "... nothing after ssid=" "CarHotspot" "$j"
hasnt "... nothing after ssid= (the passphrase)" "abcdefgh" "$j"
hasnt "... no home network address" "10.1.4.20" "$j"
has "report: sysctl" "\"net.ipv4.ip_forward\": \"0\"" "$j"
has "report: a car HMG-API has no name for goes by its model code" "# Car Report: ZZEV USA" "$(cat "$D"/public/reports/*.md)"
has "... in the issue's title too (never \"null\")" "title=Car+Report%3A+ZZEV+USA" "$out"
has "report: markdown has the network" "## Network" "$(cat "$D"/public/reports/*.md)"
exit $fail
