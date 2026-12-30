#!/bin/sh
# Off-car test of home Wi-Fi and mods kept off the car's cellular link (HomeWifi):
# what the engine makes of the owner's switch, mod.json "wifi": {"home": true} and
# overrides.allow_cellular (state/mods-net.txt, service-gids.txt, the keepers' lines,
# the plan), then the network keeper's mods section (net.sh) and the home Wi-Fi keeper
# (wifi.sh) against fake tools that keep their state in files.
# UNIT_SH: the shell to run the keepers with (mksh, the unit's, when it's installed).
set -e
sedi() { sed -i.bak "$@"; for _f; do :; done; rm -f "$_f.bak"; }   # GNU and BSD (macOS) sed both take -i.bak
perm() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }         # a file's mode bits: GNU stat, else BSD
cd "$(dirname "$0")/../.."
case "$UNIT_SH" in *busybox*) UNIT_SH= ;; esac
UNIT_SH=${UNIT_SH:-$(command -v mksh || command -v bash)}
CP=$(mktemp -d)
sh tools/engine-classes.sh "$CP"
javac --release 8 -cp "$CP" -d "$CP" core/runtime/test/hmgapi/engine/WifiApTest.java core/runtime/test/hmgapi/engine/Ap2StateTest.java
CPS=$(mktemp -d)   # tcc897x's framework builder stand-in, for WifiApTest only (the keeper's tests run without it)
javac --release 8 -d "$CPS" core/runtime/test/android/net/wifi/WifiApConfigStore.java
java -cp "$CP" hmgapi.engine.Ap2StateTest || exit 1
# WifiAp.crc's chown system:wifi: a stand-in that fails only for a "chownfail" path (the test's failure case)
CB=$(mktemp -d)
printf '#!/bin/sh\ncase "$*" in *chownfail*) echo "chown: not permitted" >&2; exit 1 ;; esac\nexit 0\n' > "$CB/chown"; chmod +x "$CB/chown"
PATH=$CB:$PATH java -cp "$CP:$CPS" hmgapi.engine.WifiApTest
rm -rf "$CB"
T=$(mktemp -d)
cleanup() { r=$?; [ $r != 0 ] && [ -z "$done" ] && echo "FAIL  stopped (exit $r) after: ${last:-the start}"; [ -f "$T/fake/fw/wpa.sleep" ] && kill "$(cat "$T/fake/fw/wpa.sleep")" 2>/dev/null || true; rm -rf "$T" "$CP" "$CPS"; }
trap cleanup EXIT
R=$T/root
D=$R/data/hmgapi
fail=0
check() { last=$1; if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { last=$1; case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
hasnt() { last=$1; case "$3" in *"$2"*) echo "FAIL  $1: [$2] in [$3]"; fail=1 ;; *) echo "ok    $1" ;; esac; }
eng() { set +e; out=$(HMGAPI_ROOT=$R HMGAPI_HOST=1 HMGAPI_TEST_ANY_CAR=1 HMGAPI_PRODUCT=CVEV.USA.0000.V015 java -cp "$CP" hmgapi.engine.Engine "$@" 2>&1); rc=$?; set -e; }

mkdir -p "$D/mods/dl" "$D/mods/quiet" "$D/mods/cell" "$D/settings" "$D/state"
echo '{"id": "dl", "version": "1.0.0", "wifi": {"home": true}, "apps": [{"package": "com.example.dl", "apk": "dl.apk"}]}' > "$D/mods/dl/mod.json"
echo '{"id": "quiet", "version": "1.0.0", "apps": [{"package": "com.example.quiet", "apk": "q.apk"}]}' > "$D/mods/quiet/mod.json"
echo '{"id": "cell", "version": "1.0.0", "wifi": {"home": true}}' > "$D/mods/cell/mod.json"
: > "$D/mods/dl/dl.apk"; : > "$D/mods/quiet/q.apk"

# ---- the engine: home Wi-Fi off (the default)
eng publish-state
check "publish runs" 0 $rc
check "every mod kept off cellular" "block cell
block dl
block quiet" "$(cat "$D/state/mods-net.txt")"
check "their services' groups" "cell 2950
dl 2950
quiet 2950" "$(cat "$D/state/service-gids.txt")"
has "a mod that asks, home Wi-Fi off: told" "dl: asks for home Wi-Fi, which is off" "$out"
has "the network keeper runs for it" "hmgapi net " "$(cat "$D/state/services.txt")"
hasnt "no home Wi-Fi keeper while it's off" "hmgapi wifi " "$(cat "$D/state/services.txt")"

# ---- the owner's switch on (the app's file), one mod allowed cellular
mkdir -p "$D/settings/allow"; : > "$D/settings/allow/home_wifi"
echo '{"overrides": {"allow_cellular": ["cell"]}}' > "$D/settings/hmgapi.json"
eng publish-state
check "home for the mod that asked, block for the one that didn't, allow for the override" "allow cell
home dl
block quiet
homewifi on" "$(cat "$D/state/mods-net.txt")"
check "groups: none for the allowed one, home and plain" "cell 0
dl 2951
quiet 2950" "$(cat "$D/state/service-gids.txt")"
has "allowing cellular warns" "WARNING: cell: may use the car's cellular link (overrides.allow_cellular): at your own risk" "$out"
has "the home Wi-Fi keeper runs, from boot" "hmgapi wifi root boot yes script /data/hmgapi/state/wifi.sh" "$(cat "$D/state/services.txt")"
check "its script written" yes "$([ -s "$D/state/wifi.sh" ] && echo yes || echo no)"
eng plan
has "the plan: home Wi-Fi on" "home Wi-Fi  on" "$out"
has "the plan: home Wi-Fi only for the mod that asked" "network  home Wi-Fi only (no cellular) [dl]" "$out"
has "the plan: the allowed one" "may use cellular (overrides.allow_cellular, at your own risk) [cell]" "$out"
has "the plan: the car's own Wi-Fi client feature, HMG-API's own" "android.hardware.wifi.xml [hmgapi]" "$out"
has "the vehicle service runs for it (parked, power)" "hmgapi vehicle " "$(cat "$D/state/services.txt")"
echo '{"id": "bad", "version": "1.0.0", "wifi": {"home": "yes"}}' > "$D/mods/cell/mod.json"
eng plan
has "a bad \"wifi\" ask refused" "\"home\": true}" "$out"
echo '{"id": "cell", "version": "1.0.0", "wifi": {"home": true}}' > "$D/mods/cell/mod.json"

# ---- the network keeper's mods section, against fake tools
F=$T/fake
mkdir -p "$F/bin" "$F/fw"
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
case $op in -A|-I|-D|-F|-N|-X) echo "ipt$v $t $op $c $*" >> "$FW/order.log" ;; esac
[ "$op $c" = "-F HMGAPI_HOMELO" ] && [ -n "$LOCALNET_FILE" ] && { cat "$LOCALNET_FILE" 2>/dev/null || echo none; } >> "$FW/lo-at-flush"
if ! stock "$c" && [ "$op" != -N ] && [ ! -f "$f" ]; then echo "iptables: No chain/target/match by that name." >&2; exit 1; fi
case $op in
    -S) if stock "$c"; then echo "-P $c ACCEPT"; else echo "-N $c"; fi
        [ -f "$f" ] && while IFS= read -r l; do echo "-A $c $l"; done < "$f"; exit 0 ;;
    -N) [ -f "$f" ] && { echo "iptables: Chain already exists." >&2; exit 1; }; : > "$f" ;;
    -F) : > "$f" ;;
    -X) grep -qx -- "-j $c" "$d"/* 2>/dev/null && { echo "iptables: Too many links." >&2; exit 1; }; rm -f "$f" ;;
    -C) grep -qx -- "$*" "$f" 2>/dev/null ;;
    -D) grep -qx -- "$*" "$f" 2>/dev/null || exit 1
        awk -v r="$*" '!done && $0 == r { done = 1; next } { print }' "$f" > "$f.new"; mv "$f.new" "$f" ;;
    -I) shift; { echo "$*"; cat "$f" 2>/dev/null; } > "$f.new"; mv "$f.new" "$f" ;;
    -A) echo "$*" >> "$f" ;;
esac
S
cp "$F/bin/iptables" "$F/bin/ip6tables"
cat > "$F/bin/ip" <<'S'
#!/bin/bash
# a fake ip: routes as lines in ip4.route ("<route> table <t>"; main has no "table"), rules as "<prio>:\t<rest>"
v=4; case $1 in -4) shift ;; -6) v=6; shift ;; esac
o=$1 c=$2; shift 2
f=$FW/ip$v.$o; touch "$f"
rkey() {   # "<table> <destination> <metric>" of a route line
    set -- $1; case $1 in unicast|unreachable|blackhole|prohibit|throw|local) shift ;; esac
    dst=$1; [ "$dst" = default ] && dst=0.0.0.0/0; case $dst in */*) ;; *) dst=$dst/32 ;; esac
    m=0 tb=main; while [ $# -gt 0 ]; do case $1 in metric|priority) m=$2 ;; table) tb=$2 ;; esac; shift; done
    echo "$tb $dst $m"
}
case $o.$c in
    route.show) if [ "$1" = dev ]; then grep -- " dev $2 .*table main\$" "$f" | sed 's/ table main$//' || true
        elif [ "$1" = table ]; then grep -- " table $2\$" "$f" | sed "s/ table $2\$//" || true; else grep -- " table main\$" "$f" || true; fi ;;
    route.replace|route.add) n=$#; if [ "${@:$((n-1)):1}" = table ]; then tb=${!n}; set -- "${@:1:$((n-2))}"; else tb=main; fi
        # as the kernel: a route is its table, destination and metric; its type (unreachable, ...) and
        # the rest don't count. replace swaps the one with that key; add fails if there is one
        k=$(rkey "$* table $tb")
        while IFS= read -r l; do [ "$(rkey "$l")" = "$k" ] && found=1 || echo "$l"; done < "$f" > "$f.new"
        if [ $c = add ] && [ -n "$found" ]; then rm "$f.new"; echo "RTNETLINK answers: File exists" >&2; exit 2; fi
        echo "ip $c $* table $tb" >> "$FW/order.log"
        mv "$f.new" "$f"; echo "$* table $tb" >> "$f" ;;
    route.del) grep -q -e "^$1 .*dev $3 .*table main\$" -e "^$1 dev $3 .*table main\$" "$f" || exit 2
        awk -v r="$1" -v d="$3" '!x && $1 == r && index($0, " dev " d " ") { x = 1; next } { print }' "$f" > "$f.new"; mv "$f.new" "$f" ;;
    route.flush) grep -v -- " table $2\$" "$f" > "$f.new"; mv "$f.new" "$f" ;;
    route.get) [ "$2" = oif ] && grep -q "^10\.1\." <<< "$1" && echo "$1 dev $3" ;;
    addr.flush) : ;;
    neigh.show) cat "$FW/neigh" 2>/dev/null ;;
    rule.show) echo "0:	from all lookup local"; cat "$f" ;;
    rule.add) p=$2; shift 2; printf '%s:\t%s\n' "$p" "$*" >> "$f"; echo "ip rule add $p $*" >> "$FW/order.log" ;;
    rule.del) grep -q "^$2:" "$f" || exit 2; grep -v "^$2:" "$f" > "$f.new"; mv "$f.new" "$f" ;;
esac
S
cat > "$F/bin/getprop" <<'S'
#!/bin/sh
cat "$FW/props/$1" 2>/dev/null
S
cat > "$F/bin/setprop" <<'S'
#!/bin/sh
mkdir -p "$FW/props"; printf '%s' "$2" > "$FW/props/$1"
S
# ndc: netd's answer, exit 0 either way as the real one; $FW/ndc.fail: netd refuses setifdns (with the
# file's answer, a 5xx when it's empty)
printf '#!/bin/sh\necho "$*" >> "$FW/ndc.log"\ncase "$*" in *setifdns*) [ -f "$FW/ndc.fail" ] && { [ -s "$FW/ndc.fail" ] && cat "$FW/ndc.fail" || echo "500 0 Resolver command failed"; } ;; esac\nexit 0\n' > "$F/bin/ndc"
cat > "$F/bin/service" <<'S'
#!/bin/sh
# toolbox's service: Android's Wi-Fi service is there once $FW/wifisvc is
[ "$1 $2" = "check wifi" ] || exit 1
if [ -f "$FW/wifisvc" ]; then echo "Service wifi: found"; else echo "Service wifi: not found"; fi
S
chmod +x "$F/bin/"*
export FW=$F/fw
keeper() { HMGAPI_PACKAGES=$F/packages.list PATH=$F/bin:$PATH $UNIT_SH "$D/state/net.sh" "$@" 2>&1; }
ipt() { PATH=$F/bin:$PATH iptables "$@"; }
printf 'com.example.dl 10071 0 /data/data/com.example.dl default 3003\ncom.example.quiet 10072 0 /data/data/com.example.quiet default 3003\n' > "$F/packages.list"
printf 'com.example.dl dl\ncom.example.quiet quiet\n' > "$D/state/apps.txt"

: > "$F/fw/order.log"
log=$(keeper once)
# the order it's built in: no moment with the IPv4 home REJECTs gone and nothing else in their place
at() { grep -n -m1 -F -- "$1" "$F/fw/order.log" | cut -d: -f1; }
cell=$(at "ipt4 filter -I OUTPUT 1 -j HMGAPI_CELL")
check "built first: the post-reroute block, the mark, masquerade, table 95, the fwmark rule" yes "$(for l in "ipt4 mangle -A HMGAPI_HOMECELL -o rmnet+" "ipt4 mangle -I POSTROUTING 1 -j HMGAPI_HOMECELL" "ipt4 mangle -I OUTPUT 1 -j HMGAPI_HOME" "ipt4 nat -I POSTROUTING 1 -j HMGAPI_HOMEOUT" "ip add unreachable default table 95" "ip rule add 900 fwmark"; do a=$(at "$l"); [ -n "$a" ] && [ "$a" -lt "$cell" ] || { echo "no: $l"; exit; }; done; echo yes)"
check "... the cellular chain filled before OUTPUT jumps to it" yes "$([ "$(at "ipt4 filter -A HMGAPI_CELL -o rmnet+ -m owner --uid-owner 10072")" -lt "$cell" ] && echo yes || echo no)"
check "... marks before the jump to them" yes "$([ "$(at "ipt4 mangle -A HMGAPI_HOME -m owner --uid-owner 10071")" -lt "$(at "ipt4 mangle -I OUTPUT 1 -j HMGAPI_HOME")" ] && echo yes || echo no)"
has "mods kept off cellular" "mods kept off cellular: 2 app(s) and every mod service, home Wi-Fi routing in" "$log"
check "the cellular chain first in OUTPUT" "-A OUTPUT -j HMGAPI_CELL" "$(ipt -S OUTPUT | grep -m1 '^-A')"
check "its IPv4 rules: the plain group and the app that didn't ask (home ones: after the reroute)" "-o rmnet+ -m owner --gid-owner 2950 -j REJECT
-o rmnet+ -m owner --uid-owner 10072 -j REJECT" "$(cat "$F/fw/4/filter/HMGAPI_CELL")"
check "IPv6: all four (never routed to home Wi-Fi)" 4 "$(grep -c REJECT "$F/fw/6/filter/HMGAPI_CELL")"
check "home Wi-Fi traffic never out on mobile data, checked after the reroute: by the mark, and by owner without it" "-o rmnet+ -m mark --mark 0x2951 -j DROP
-o rmnet+ -m owner --gid-owner 2951 -j DROP
-o rmnet+ -m owner --uid-owner 10071 -j DROP" "$(cat "$F/fw/4/mangle/HMGAPI_HOMECELL")"
check "... first in POSTROUTING" "-j HMGAPI_HOMECELL" "$(head -1 "$F/fw/4/mangle/POSTROUTING")"
check "only the mod that asked marked for home Wi-Fi (and the home group)" "-m owner --gid-owner 2951 -j MARK --set-mark 0x2951
-m owner --uid-owner 10071 -j MARK --set-mark 0x2951" "$(cat "$F/fw/4/mangle/HMGAPI_HOME")"
check "masqueraded on wlan0 (home Wi-Fi: the car's own client)" "-o wlan0 -m mark --mark 0x2951 -j MASQUERADE" "$(cat "$F/fw/4/nat/HMGAPI_HOMEOUT")"
has "marked traffic to table 95" "900:	fwmark 0x2951 table 95" "$(cat "$F/fw/ip4.rule")"
check "both mods' apps look names up through wlan0, never cellular DNS" "resolver setifaceforuidrange wlan0 10071 10071
resolver setifaceforuidrange wlan0 10072 10072" "$(cat "$F/fw/ndc.log")"
check "all there: a check is quiet" "" "$(keeper once)"
ipt -t mangle -F HMGAPI_HOMECELL   # the jump left, the DROP in it gone
has "the post-reroute DROP gone (its jump still there): put back" "mods' cellular block put back" "$(keeper once)"
check "... the DROPs again" 3 "$(grep -c DROP "$F/fw/4/mangle/HMGAPI_HOMECELL")"
ipt -t mangle -D HMGAPI_HOMECELL -o rmnet+ -m owner --uid-owner 10071 -j DROP   # one owner DROP gone
has "an owner DROP gone: put back" "mods' cellular block put back" "$(keeper once)"
has "... it's there again" "--uid-owner 10071 -j DROP" "$(cat "$F/fw/4/mangle/HMGAPI_HOMECELL")"
ipt -I OUTPUT 1 -o rmnet+ -j ACCEPT   # the stock firewall puts an accept first
has "moved: put back first" "mods' cellular block put back" "$(keeper once)"
check "... first again" "-A OUTPUT -j HMGAPI_CELL" "$(ipt -S OUTPUT | grep -m1 '^-A')"
printf 'com.example.dl 10091 0 /data/data/com.example.dl default 3003\ncom.example.quiet 10072 0 /data/data/com.example.quiet default 3003\n' > "$F/packages.list"
keeper once >/dev/null
has "a reinstalled app's new uid" "--uid-owner 10091 -j REJECT" "$(cat "$F/fw/6/filter/HMGAPI_CELL")"
has "... marked with it" "--uid-owner 10091 -j MARK" "$(cat "$F/fw/4/mangle/HMGAPI_HOME")"
hasnt "... the old one gone" "10071" "$(cat "$F/fw/6/filter/HMGAPI_CELL" "$F/fw/4/mangle/HMGAPI_HOME")"
rm "$D/settings/allow/home_wifi"
eng publish-state
keeper once >/dev/null
check "home Wi-Fi off: no marks" no "$([ -f "$F/fw/4/mangle/HMGAPI_HOME" ] && echo yes || echo no)"
hasnt "... no routing rule" "900:" "$(cat "$F/fw/ip4.rule")"
check "... still off cellular: all four refused in OUTPUT again" 4 "$(grep -c REJECT "$F/fw/4/filter/HMGAPI_CELL")"
check "... no post-reroute block (nothing is marked)" no "$([ -f "$F/fw/4/mangle/HMGAPI_HOMECELL" ] && echo yes || echo no)"
FW=$F/fw PATH=$F/bin:$PATH ip route replace unreachable default table 95
keeper down >/dev/null
hasnt "down: the cellular chain gone" "HMGAPI_CELL" "$(ipt -S OUTPUT)"
check "... table 95 empty (the uninstaller; wifi.sh's, in case it couldn't)" "" "$(grep 'table 95' "$F/fw/ip4.route" || true)"
: > "$D/settings/allow/home_wifi"
eng publish-state

# ---- the home Wi-Fi keeper, against fake tools
X=$T/unit
mkdir -p "$X/data/misc/wifi/sockets" "$X/data/hmgapi/public" "$X/proc/sys/kernel/random" "$X/proc/sys/net/ipv4/conf/wlan0"
echo boot-1 > "$X/proc/sys/kernel/random/boot_id"
echo "1000.00 2000.00" > "$X/proc/uptime"
CLF=$X/system/etc/permissions/android.hardware.wifi.xml   # the car's Wi-Fi client feature, in with the base state
mkdir -p "${CLF%/*}"; : > "$CLF"
cat > "$F/bin/hmgapid" <<'S'
#!/bin/bash
case $1 in
    vehicle) v=$(cat "$FW/veh.$2" 2>/dev/null); [ -n "$v" ] && echo "$2 $v"; exit 0 ;;
    wpa) c=$3; echo "$*" >> "$FW/args.log"
        [ "$c" != - ] || IFS= read -r c   # the command from stdin (one with a key in it)
        case $c in "SET_NETWORK "*" psk "*) echo "${c%% psk *} psk (hidden)" ;; *) echo "$c" ;; esac >> "$FW/wpa.log"
        [ -f "$FW/client" ] || exit 1   # the car's client isn't running: no socket
        "$FW/../bin/nets" "$c" && exit 0
        case $c in
            STATUS) cat "$FW/wpa.status" ;;
            SIGNAL_POLL) echo "RSSI=-61" ;;
            SCAN_RESULTS) printf 'bssid / frequency / signal level / flags / ssid\naa:aa\t2437\t-61\t[WPA2-PSK-CCMP][ESS]\tWillows\nbb:bb\t5180\t-70\t[WPA2-PSK-CCMP][ESS]\tOther\n' ;;
            *) echo OK ;;
        esac ;;
esac
S
# the networks the running client knows ($FW/nets: id|name|key|key_mgmt|enabled), as wpa_supplicant answers for them
cat > "$F/bin/nets" <<'S'
#!/bin/bash
N=$FW/nets; [ -f "$N" ] || : > "$N"
c=$1; v=${c%% *}; rest=${c#"$v"}; rest=${rest# }; id=${rest%% *}; rest=${rest#"$id"}; rest=${rest# }; f=${rest%% *}; val=${rest#"$f"}; val=${val# }
line=$(grep "^$id|" "$N"); IFS='|' read -r _ name key km en <<X
$line
X
put() { grep -v "^$id|" "$N" > "$N.new"; echo "$id|$name|$key|$km|$en" >> "$N.new"; mv "$N.new" "$N"; echo OK; }
have() { [ -n "$line" ] || { echo FAIL; exit 0; }; }
case $v in
    PING) [ -f "$FW/wpa.silent" ] || echo PONG ;;
    LIST_NETWORKS) echo "network id / ssid / bssid / flags"; while IFS='|' read -r i n _; do printf '%s\t%s\tany\t\n' "$i" "$n"; done < "$N" ;;
    ADD_NETWORK) id=0; while grep -q "^$id|" "$N"; do id=$((id + 1)); done; echo "$id||||0" >> "$N"; echo $id ;;
    GET_NETWORK) [ "$f" = ssid ] || exit 1; have
        if [ -n "$(printf '%s' "$name" | LC_ALL=C tr -d ' -~')" ]; then printf '%s' "$name" | od -An -tx1 | tr -d ' \n'; echo; else echo "\"$name\""; fi ;;
    SET_NETWORK) case $f in ssid|psk|key_mgmt|priority|scan_ssid) ;; *) exit 1 ;; esac
        have; [ ! -f "$FW/setnet.fail" ] || { echo FAIL; exit 0; }
        case $f in ssid) val=${val#\"}; name=${val%\"} ;; psk) val=${val#\"}; key=${val%\"} ;; key_mgmt) km=$val ;; esac; put ;;
    ENABLE_NETWORK) if [ "$id" = all ]; then [ -f "$FW/enable.fail" ] && { echo FAIL; exit 0; }; sed 's/[01]$/1/' "$N" > "$N.new"; mv "$N.new" "$N"; echo OK; exit 0; fi
        have; en=1; put ;;
    SELECT_NETWORK) have; sed -e 's/[01]$/0/' -e "s/^\($id|.*\)0$/\11/" "$N" > "$N.new"; mv "$N.new" "$N"; echo OK   # that one, no other: joined to another, it leaves that
        [ "$(sed -n 's/^id=//p' "$FW/wpa.status")" = "$id" ] || { sed 's/^wpa_state=COMPLETED/wpa_state=SCANNING/' "$FW/wpa.status" > "$N.new"; mv "$N.new" "$FW/wpa.status"; } ;;
    DISABLE_NETWORK) have; en=0; put
        [ "$(sed -n 's/^id=//p' "$FW/wpa.status")" != "$id" ] || { sed 's/^wpa_state=COMPLETED/wpa_state=SCANNING/' "$FW/wpa.status" > "$N.new"; mv "$N.new" "$FW/wpa.status"; } ;;   # joined to it: left
    REMOVE_NETWORK) have; grep -v "^$id|" "$N" > "$N.new"; mv "$N.new" "$N"; echo OK
        # joined to it: left
        [ "$(sed -n 's/^id=//p' "$FW/wpa.status")" != "$id" ] || { sed 's/^wpa_state=.*/wpa_state=SCANNING/' "$FW/wpa.status" > "$N.new"; mv "$N.new" "$FW/wpa.status"; } ;;
    *) exit 1 ;;
esac
S
cat > "$F/bin/app_process" <<'S'
#!/bin/bash
# WifiAp: the hotspot ($FW/ap: its mode) and the car's own client ($FW/client)
echo "app_process $*" >> "$FW/apps.log"
case "$3 $4" in
    "stop ") [ -f "$FW/stop.fail" ] && { rm -f "$FW/ap"; echo "java.lang.reflect.InvocationTargetException"; exit 1; }   # down, then failed
        if [ -f "$FW/ap" ]; then cat "$FW/ap"; rm "$FW/ap"; else echo 0; fi ;;
    "start "*) [ -f "$FW/start.fail" ] && { echo "hotspot didn't come on"; exit 1; }
        echo "$4" > "$FW/ap"; echo "hotspot on" ;;
    "retry "*) [ -f "$FW/ap" ] && { echo "already on"; exit 3; }
        [ -f "$FW/start.fail" ] && { echo "hotspot didn't come on"; exit 1; }
        echo "$4" > "$FW/ap"; echo "hotspot on" ;;
    "ensure-projection ")
        if [ "$(cat "$FW/props/init.svc.wpa_supplicant")" = running ]; then
            echo "the car's own Wi-Fi client is on or set to restore, left alone"
        elif [ -f "$FW/ap" ]; then
            echo "already up"
        else
            echo 2 > "$FW/ap"; echo "up in mode 2"
        fi ;;
    "client on") [ -f "$FW/client.fail" ] && { echo "client state 2"; exit 1; }; [ -f "$FW/on.drive" ] && echo 0 > "$FW/veh.gear.park"; : > "$FW/client"; echo running > "$FW/props/init.svc.wpa_supplicant"; echo "client on" ;;
    "client off") [ -f "$FW/clientoff.fail" ] && { echo "client state 0"; exit 1; }
        rm -f "$FW/client"; echo stopped > "$FW/props/init.svc.wpa_supplicant"; echo "client off" ;;
    "crc "*) echo crc >> "$FW/crc.log"
        [ -f "$FW/crc.fail" ] && { echo "checksum not written: chown system:wifi: exit 1"; exit 1; }
        echo 01234567 ;;
esac
S
printf '#!/bin/sh\n:\n' > "$F/bin/chown"
chmod +x "$F/bin/"*
mkdir -p "$F/fw/props" "$X/data/hmgapi/state"
echo 2 > "$F/fw/ap"   # the projection hotspot is up
: > "$F/fw/wifisvc"   # Android's Wi-Fi service is up
echo 1 > "$F/fw/props/sys.boot_completed"   # Android has finished booting (its Wi-Fi service's driver check is over)
cp "$D/state/wifi.txt" "$X/data/hmgapi/state/wifi.txt"
check "the keeper's asks: home Wi-Fi only" "home" "$(cat "$X/data/hmgapi/state/wifi.txt")"
# the keeper's loop replaced by N keeps
sed -e 's/^while :; do$/for _k in $(seq 1 ${KEEPS:-1}); do keep; done; exit 0/' "$D/state/wifi.sh" > "$D/state/wifi.sh.n"
wk() { r=0; HMGAPI_TEST_ROOT=$X KEEPS=${1:-1} PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.n" 2>&1 || r=$?
    [ $r = 0 ] || { echo "FAIL  the keeper exited $r, after: $last" >&2; fail=1; }; }
# macOS's sh (bash 3.2 in POSIX mode) keeps a "VAR=x verb ..." prefix set after the function returns, as
# dash and mksh don't: the per-call ones go again, so one join's key never reaches the next
verb() { HMGAPI_TEST_ROOT=$X PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh" "$@" 2>&1; _rc=$?; unset HMGAPI_WIFI_PSK HMGAPI_WIFI_PSK_FILE NETCHK; return $_rc; }
pub() { cat "$X/data/hmgapi/public/wifi.json" 2>/dev/null; }
state() { pub | sed 's/.*"state": "\([a-z]*\)".*/\1/'; }
at_s() { echo "$1.00 0" > "$X/proc/uptime"; }   # the unit's clock
ap() { cat "$F/fw/ap" 2>/dev/null || echo off; }
NET=$X/data/misc/wifi/wpa_supplicant.conf

echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
wk >/dev/null
check "the car on: waits for parked" waiting "$(state)"
check "... the hotspot left as it is" 2 "$(cat "$F/fw/ap")"
echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"
wk >/dev/null
check "parked with no saved networks: nothing switched" nonetworks "$(state)"
check "... the hotspot still up" 2 "$(cat "$F/fw/ap")"

# the app's verbs, on Android's own config
cat > "$NET" <<'C'
ctrl_interface=wlan0
update_config=1
p2p_disabled=1

network={
	ssid="Willows"
	psk="secret-not-shown"
	key_mgmt=WPA-PSK
}
C
check "saved: the names" "Willows" "$(verb saved)"
out=$(HMGAPI_WIFI_PSK=short verb join "Cascadia" || true)
check "join: a key under 8 characters refused" "a Wi-Fi key is 8 to 63 characters" "$out"
out=$(HMGAPI_WIFI_PSK='has"quote' verb join "Cascadia" || true)
has "join: a key that could break the config refused" "can't be used" "$out"
out=$(HMGAPI_WIFI_PSK= verb join 'Bad"Name' || true)
has "join: a name that could break the config refused" "can't be used" "$out"
: > "$F/fw/crc.log"
check "join: saved" "saved: Cascadia" "$(HMGAPI_WIFI_PSK=cascadia-key verb join Cascadia)"
check "... the checksum the car's Wi-Fi library checks, updated" crc "$(cat "$F/fw/crc.log")"
check "... both now" "Willows
Cascadia" "$(verb saved)"
has "... Android's own settings kept" "p2p_disabled=1" "$(cat "$NET")"
has "... its key in the config, nothing printed" 'psk="cascadia-key"' "$(cat "$NET")"
HMGAPI_WIFI_PSK=new-willows-key verb join Willows >/dev/null
check "join again: replaced, not doubled" 1 "$(grep -c 'ssid="Willows"' "$NET")"
has "... with its new key" 'psk="new-willows-key"' "$(cat "$NET")"
check "an open network" "saved: Cafe" "$(HMGAPI_WIFI_PSK= verb join Cafe)"
check "forget" "forgotten: Cafe" "$(verb forget Cafe)"
check "... gone, the others kept" "Cascadia
Willows" "$(verb saved | sort)"
check "seen: nothing before home Wi-Fi was on" "" "$(verb seen)"
# /data full: the new config can't be written (its copy beside it leads to /dev/full)
keep=$(cat "$NET")
ln -s /dev/full "$NET.hmgapi"
rc=0; out=$(HMGAPI_WIFI_PSK=full-disk-key verb join Full) || rc=$?
has "join with /data full: not saved, and said" "not saved: the car's Wi-Fi config couldn't be written (is /data full?), so nothing changed" "$out"
check "... exit 1 (the app shows the answer)" 1 $rc
hasnt "... never \"saved\"" "saved: Full" "$out"
hasnt "... the key never in the answer" "full-disk-key" "$out"
# (never cat it as a link: one to /dev/full reads forever)
netnow() { if [ -L "$NET" ]; then echo "a link"; rm -f "$NET"; printf '%s\n' "$keep" > "$NET"; else cat "$NET"; fi; }
check "... the config as it was, a file still" "$keep" "$(netnow)"
check "... nothing left beside it" no "$([ -e "$NET.hmgapi" ] || [ -L "$NET.hmgapi" ] && echo yes || echo no)"
rm -f "$NET.hmgapi"
ln -s /dev/full "$NET.hmgapi"
rc=0; out=$(verb forget Cascadia) || rc=$?
has "forget with /data full: not forgotten, and said" "not forgotten: the car's Wi-Fi config couldn't be written (is /data full?), so nothing changed" "$out"
check "... exit 1" 1 $rc
check "... the config as it was" "$keep" "$(netnow)"
rm -f "$NET.hmgapi"
# no key for a network home Wi-Fi saw with a password: refused (it would be saved as open, never joined)
mkdir -p "$X/data/hmgapi/wifi"
printf '5745\t-68\t[WPA2-PSK-CCMP][ESS]\tLocked\n2437\t-60\t[ESS]\tOpenCafe\n' > "$X/data/hmgapi/wifi/seen"
out=$(HMGAPI_WIFI_PSK= verb join Locked || true)
check "join: no key for a network seen with a password: refused" "Locked has a password (home Wi-Fi saw it secured): give its key" "$out"
hasnt "... nothing saved" 'ssid="Locked"' "$(cat "$NET")"
check "... an open one it saw: saved open" "saved: OpenCafe" "$(HMGAPI_WIFI_PSK= verb join OpenCafe)"
verb forget OpenCafe >/dev/null
# a hidden network: the client only finds it by asking for it by name (scan_ssid). One the list has isn't asked for
scan1() { sed -n "/ssid=\"$1\"/,/^}/p" "$NET" | grep -c scan_ssid=1 || true; }
HMGAPI_WIFI_PSK=hidden-key-1 verb join HiddenHome >/dev/null; HMGAPI_WIFI_PSK=locked-key-1 verb join Locked >/dev/null
check "join: a name no search has shown: saved as a hidden one; one from the list isn't" "1 0" "$(scan1 HiddenHome) $(scan1 Locked)"
printf '5745\t-68\t[WPA2-PSK-CCMP][ESS]\tHiddenHome\n' >> "$X/data/hmgapi/wifi/seen"
HMGAPI_WIFI_PSK=hidden-key-2 verb join HiddenHome >/dev/null
check "... found since, so it's in the list too: a new key keeps it" "1 1" "$(scan1 HiddenHome) $(grep -c 'psk="hidden-key-2"' "$NET")"
verb forget HiddenHome >/dev/null; HMGAPI_WIFI_PSK=hidden-key-3 verb join HiddenHome >/dev/null
check "... forgotten and picked from the list: still" "1 1" "$(scan1 HiddenHome) $(grep -c HiddenHome "$X/data/hmgapi/wifi/hidden")"
verb forget HiddenHome >/dev/null; rm "$X/data/hmgapi/wifi/hidden"
printf 'network={\n\tssid="HiddenHome"\n\tscan_ssid=1\n\tkey_mgmt=NONE\n}\n' >> "$NET"; HMGAPI_WIFI_PSK=hidden-key-4 verb join HiddenHome >/dev/null
check "... saved so by the car's own settings: kept too" 1 "$(scan1 HiddenHome)"
verb forget HiddenHome >/dev/null; verb forget Locked >/dev/null; rm -f "$X/data/hmgapi/wifi/hidden"
# the key from a file, taken as it is ($ and the like intact; no newline needed)
printf '%s' 'pa$$w0rd$HOME!' > "$T/keyfile"
check "join: the key from HMGAPI_WIFI_PSK_FILE" "saved: Locked" "$(HMGAPI_WIFI_PSK_FILE=$T/keyfile verb join Locked)"
has "... byte for byte" 'psk="pa$$w0rd$HOME!"' "$(cat "$NET")"
check "... a key file that can't be read: refused" "the key file can't be read" "$(HMGAPI_WIFI_PSK_FILE=$T/nofile verb join Locked || true)"
verb forget Locked >/dev/null
# an empty key file (empty, a blank first line, a folder) never saves the network as open
: > "$T/keyfile"; check "join: an empty key file: refused" "the key file is empty (the key goes on its first line)" "$(HMGAPI_WIFI_PSK_FILE=$T/keyfile verb join New || true)"
printf '\nsecret-on-line-2\n' > "$T/keyfile"; check "... a blank first line: refused" "the key file is empty (the key goes on its first line)" "$(HMGAPI_WIFI_PSK_FILE=$T/keyfile verb join New || true)"
mkdir -p "$T/keydir"; check "... a folder: refused" "the key file can't be read" "$(HMGAPI_WIFI_PSK_FILE=$T/keydir verb join New || true)"
hasnt "... none of them saved" 'ssid="New"' "$(cat "$NET")"
# Windows line endings: the key without its \r
printf 'realkey123\r\n' > "$T/keyfile"; HMGAPI_WIFI_PSK_FILE=$T/keyfile verb join Locked >/dev/null
has "join: a key file with Windows line endings: the key without the \\r" 'psk="realkey123"' "$(cat "$NET")"
hasnt "... no \\r saved" "$(printf 'realkey123\r')" "$(cat "$NET")"
# no key for a network saved with one: refused (a working key isn't replaced by none); forgetting it first allows open
rm -f "$X/data/hmgapi/wifi/seen"
check "join: no key for a network saved with one, not seen: refused" "Locked is saved with a key: give it, or forget the network first to save it open" "$(HMGAPI_WIFI_PSK= verb join Locked || true)"
has "... its key kept" 'psk="realkey123"' "$(cat "$NET")"
verb forget Locked >/dev/null
check "... forgotten first: saved open" "saved: Locked" "$(HMGAPI_WIFI_PSK= verb join Locked)"
verb forget Locked >/dev/null
# an open network and a secured one with the same name: the strongest line decides, as in the app
printf '2437\t-40\t[ESS]\tNETGEAR\n5745\t-88\t[WPA2-PSK-CCMP][ESS]\tNETGEAR\n' > "$X/data/hmgapi/wifi/seen"
check "join: open at -40, secured at -88, same name: saved open" "saved: NETGEAR" "$(HMGAPI_WIFI_PSK= verb join NETGEAR)"
verb forget NETGEAR >/dev/null
printf '2437\t-80\t[ESS]\tNETGEAR\n5745\t-50\t[WPA2-PSK-CCMP][ESS]\tNETGEAR\n' > "$X/data/hmgapi/wifi/seen"
check "... secured the strongest: refused without a key" "NETGEAR has a password (home Wi-Fi saw it secured): give its key" "$(HMGAPI_WIFI_PSK= verb join NETGEAR || true)"
# WEP and company sign-in networks: said, never saved as WPA-PSK
printf '2437\t-50\t[WEP][ESS]\tOldOne\n2437\t-50\t[WPA2-EAP-CCMP][ESS]\tOffice\n' > "$X/data/hmgapi/wifi/seen"
check "join: a WEP network: refused" "OldOne uses WEP: home Wi-Fi can't join those" "$(HMGAPI_WIFI_PSK=0123456789 verb join OldOne || true)"
check "join: an enterprise network: refused" "Office uses a company sign-in (WPA Enterprise): home Wi-Fi can't join those" "$(HMGAPI_WIFI_PSK=some-password verb join Office || true)"
hasnt "... neither saved" 'ssid="O' "$(cat "$NET")"
rm -rf "$X/data/hmgapi/wifi/seen" "$T/keyfile" "$T/keydir"
: > "$F/fw/crc.fail"
out=$(HMGAPI_WIFI_PSK= verb join Cafe)
has "join: a checksum that can't be written is said" "the car's Wi-Fi checksum not updated, so its Wi-Fi client may not start: checksum not written: chown" "$out"
has "... the network still saved" "saved: Cafe" "$out"
check "... in the answer as it is, without the log's time" "the car's Wi-Fi checksum not updated" "$(echo "$out" | grep checksum | cut -c1-36)"
verb forget Cafe >/dev/null; rm "$F/fw/crc.fail"
mv "$NET" "$NET.keep"; mkdir -p "$X/system/etc/wifi"; printf 'update_config=1\nctrl_interface=wlan0\npmf=1\n' > "$X/system/etc/wifi/wpa_supplicant.conf"
# put_net's chown says whether a config was already there: join writes nothing of its own before put_net
printf '#!/bin/sh\n[ -n "$NETCHK" ] && { [ -e "$NETCHK" ] && echo there || echo none; } >> "$FW/net.before"\nexit 0\n' > "$F/bin/chown"
: > "$F/fw/net.before"
NETCHK=$NET HMGAPI_WIFI_PSK=first-net-key verb join First >/dev/null
check "join with no config yet: no config of ours before put_net" none "$(cat "$F/fw/net.before")"
printf '#!/bin/sh\n:\n' > "$F/bin/chown"
has "join with no config yet: started from the car's template" "pmf=1" "$(cat "$NET")"
has "... with the network" 'ssid="First"' "$(cat "$NET")"
check "... the template's lines first, as the car's library writes them" "update_config=1" "$(sed -n 1p "$NET")"
check "... Android's mode" "-rw-rw----" "$(ls -l "$NET" | cut -c1-10)"
mv "$NET.keep" "$NET"

# parked: the hotspot off, the car's client on
echo "wpa_state=SCANNING" > "$F/fw/wpa.status"
: > "$F/fw/apps.log"
: > "$F/fw/crc.fail"
log=$(wk)
rm "$F/fw/crc.fail"
has "parked: switched at once" "the car off: the hotspot off, the car's Wi-Fi client on" "$log"
has "... the checksum checked before the client goes on" crc "$(cat "$F/fw/crc.log")"
has "... a checksum that can't be written: in the keeper's log, not just \"searching\"" "the car's Wi-Fi checksum not updated" "$log"
check "... the hotspot off" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
has "... through Android's Wi-Fi service" "hmgapi.engine.WifiAp client on" "$(cat "$F/fw/apps.log")"
check "... looking" searching "$(state)"
# a network added, changed or forgotten while home Wi-Fi is on: into the file and the running client (it reads the file
# only when it starts). The key never in an argument, a log or the answer
printf '0|Cascadia|cascadia-key|WPA-PSK|1\n1|Willows|new-willows-key|WPA-PSK|1\n' > "$F/fw/nets"; : > "$F/fw/wpa.log"; : > "$F/fw/args.log"
rc=0; out=$(HMGAPI_WIFI_PSK='some new $key' verb join Other) || rc=$?
check "home Wi-Fi on, a network added: saved" "0 saved: Other" "$rc $out"
has "... in the file" 'psk="some new $key"' "$(cat "$NET")"
check "... and in the running client, on" '2|Other|some new $key|WPA-PSK|1' "$(grep Other "$F/fw/nets")"
check "... never seen, so the client asks for it by name" "SET_NETWORK 2 scan_ssid 1" "$(grep scan_ssid "$F/fw/wpa.log")"
check "... which looks for it" RECONNECT "$(grep -x -e RECONNECT -e DISCONNECT "$F/fw/wpa.log")"
hasnt "... its key in no command line" 'new $key' "$(cat "$F/fw/args.log")"
rc=0; out=$(verb forget Other) || rc=$?
check "forget while home Wi-Fi is on: forgotten" "0 forgotten: Other" "$rc $out"
check "... out of the file and the running client, the others kept" "0 0 2" "$(grep -c Other "$NET" || true) $(grep -c Other "$F/fw/nets" || true) $(grep -c . "$F/fw/nets")"

# joined: the car's own traffic on mobile data, the mods that asked on home Wi-Fi
printf 'wpa_state=COMPLETED\nfreq=2437\n' > "$F/fw/wpa.status"
# ... but no gateway yet (Android's DHCP still coming: no default route, no lease): searching, not failed
log=$(wk)
check "joined, no gateway yet: searching" searching "$(state)"
hasnt "... nothing said failed" "home Wi-Fi joined, but" "$log"
check "... nothing written for it (no lease)" no "$([ -e "$X/data/hmgapi/wifi/lease" ] && echo yes || echo no)"
FW=$F/fw PATH=$F/bin:$PATH ip route replace default via 10.4.0.1 dev wlan0     # Android's, when Wi-Fi is default
FW=$F/fw PATH=$F/bin:$PATH ip route replace 10.4.0.0/16 dev wlan0 proto kernel
printf 10.10.10.100 > "$F/fw/props/dhcp.wlan0.dns1"
: > "$F/fw/ndc.log"
log=$(wk)
has "up" "home Wi-Fi up: the mods that asked go through it; the car stays on mobile data" "$log"
check "... the update check started, once" "update check" "$(cat "$X/data/hmgapi/wifi/update-check.test")"
has "... after wifi.json says up (the engine reads it to know it's online)" '"state": "up"' "$(cat "$X/data/hmgapi/wifi/update-check.pub")"
mkdir -p "$X/proc/sys/net/ipv4/conf/wlan0"; wk >/dev/null
check "... not again while still up" 1 "$(grep -c . "$X/data/hmgapi/wifi/update-check.test")"
check "status: up, signal, channel, no network name" '{"state": "up", "rssi": -61, "freq": 2437, "on": true}' "$(pub)"
hasnt "the car's default route back off Wi-Fi" "default via 10.4.0.1 dev wlan0 table main" "$(cat "$F/fw/ip4.route")"
has "table 95: Wi-Fi's default" "default via 10.4.0.1 dev wlan0 table 95" "$(cat "$F/fw/ip4.route")"
has "table 95: the subnet" "10.4.0.0/16 dev wlan0 table 95" "$(cat "$F/fw/ip4.route")"
has "the car's own lookups on its carrier's DNS" "resolver setdefaultif rmnet0" "$(cat "$F/fw/ndc.log")"
has "wlan0's DNS servers for the mods" "resolver setifdns wlan0  10.10.10.100" "$(cat "$F/fw/ndc.log")"
has "a DNS server off the subnet: through the gateway" "10.10.10.100/32 via 10.4.0.1 dev wlan0 metric 1000" "$(cat "$F/fw/ip4.route")"
check "mods' services' DNS to the home router's" "-m owner --gid-owner 2951 -p udp --dport 53 -j DNAT --to-destination 10.10.10.100
-m owner --gid-owner 2951 -p tcp --dport 53 -j DNAT --to-destination 10.10.10.100" "$(cat "$F/fw/4/nat/HMGAPI_HOMEDNS")"
check "services' lookups (their resolver asks 127.0.0.1) may come back in through wlan0: the DNS server's answers only" "-i wlan0 -s 10.10.10.100/32 -d 127.0.0.0/8 -p udp --sport 53 -m state --state ESTABLISHED -j RETURN
-i wlan0 -s 10.10.10.100/32 -d 127.0.0.0/8 -p tcp --sport 53 -m state --state ESTABLISHED -j RETURN
-i wlan0 -d 127.0.0.0/8 -j DROP" "$(cat "$F/fw/4/filter/HMGAPI_HOMELO")"
check "... first in INPUT" "-j HMGAPI_HOMELO" "$(head -1 "$F/fw/4/filter/INPUT")"
check "... route_localnet on, behind it" 1 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
check "table 95: Wi-Fi's default replaced the unreachable one (one default, as the kernel keeps)" "default via 10.4.0.1 dev wlan0" "$(FW=$F/fw PATH=$F/bin:$PATH ip route show table 95 | grep default)"
# the stock firewall restarts (iptrules: INPUT flushed, its whitelist jump back), the lease the same
: > "$F/fw/4/filter/INPUT"; ipt -N WLIST_IN 2>/dev/null || true; ipt -A INPUT -j WLIST_IN
log=$(wk)
has "the stock firewall reloaded, the lease unchanged: the guard put back" "home Wi-Fi's 127.x guard put back" "$log"
check "... first in INPUT again" "-j HMGAPI_HOMELO" "$(head -1 "$F/fw/4/filter/INPUT")"
check "... the stock jump kept, after it" "-j WLIST_IN" "$(sed -n 2p "$F/fw/4/filter/INPUT")"
check "... route_localnet still on" 1 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
ipt -I INPUT 1 -j WLIST_IN   # the stock jump put first, ours still there
wk >/dev/null
check "not first any more: moved back first" "-j HMGAPI_HOMELO" "$(head -1 "$F/fw/4/filter/INPUT")"
check "... once" 1 "$(grep -c HMGAPI_HOMELO "$F/fw/4/filter/INPUT")"
check "all in place: the next pass is quiet" "" "$(wk)"
export LOCALNET_FILE=$X/proc/sys/net/ipv4/conf/wlan0/route_localnet; : > "$F/fw/lo-at-flush"
was=$(cat "$F/fw/props/dhcp.wlan0.dns1"); printf 10.10.10.101 > "$F/fw/props/dhcp.wlan0.dns1"
wk >/dev/null
check "a new DNS server: route_localnet off before the old guard is flushed (each flush)" "0 0" "$(echo $(cat "$F/fw/lo-at-flush"))"
check "... the guard for the new server, and route_localnet on behind it" "1 -s 10.10.10.101/32" "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet") $(grep -o -m1 -- '-s 10.10.10.101/32' "$F/fw/4/filter/HMGAPI_HOMELO")"
printf '%s' "$was" > "$F/fw/props/dhcp.wlan0.dns1"; wk >/dev/null; unset LOCALNET_FILE
ipt -F INPUT; ipt -N HMGAPI_BROKEN 2>/dev/null; printf '#!/bin/bash\ncase "$*" in *"-I INPUT 1 -j HMGAPI_HOMELO"*) exit 1 ;; esac\nexec "$(dirname "$0")/iptables.real" "$@"\n' > "$F/bin/iptables.wrap"
mv "$F/bin/iptables" "$F/bin/iptables.real"; mv "$F/bin/iptables.wrap" "$F/bin/iptables"; chmod +x "$F/bin/iptables"
log=$(wk)
has "the guard can't go in: said" "home Wi-Fi's 127.x guard can't be put in" "$log"
check "... route_localnet off" 0 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
mv "$F/bin/iptables.real" "$F/bin/iptables"
wk >/dev/null
check "... and on once it can" 1 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
has "what it saw, for the app" "2437	-61	[WPA2-PSK-CCMP][ESS]	Willows" "$(verb seen)"
hasnt "the key never in the log" "secret" "$log"
FW=$F/fw PATH=$F/bin:$PATH ip route replace default via 10.4.0.1 dev wlan0   # Android puts it back (a renewal)
wk >/dev/null
hasnt "... taken out again" "default via 10.4.0.1 dev wlan0 table main" "$(cat "$F/fw/ip4.route")"

# a refused DNS redirect (only mods' services need it): said once, home Wi-Fi stays up, as for the 127.x guard
WH=$X/data/hmgapi/wifi
mv "$F/bin/iptables" "$F/bin/iptables.real"
printf '#!/bin/bash\ncase "$*" in *"-j DNAT"*) echo "iptables: No chain/target/match by that name." >&2; exit 1 ;; esac\nexec "$(dirname "$0")/iptables.real" "$@"\n' > "$F/bin/iptables"; chmod +x "$F/bin/iptables"
was=$(cat "$F/fw/props/dhcp.wlan0.dns1"); printf 10.10.10.102 > "$F/fw/props/dhcp.wlan0.dns1"   # a new lease: the DNS steps again
log=$(wk)
check "the mods' DNS redirect refused: still up" up "$(state)"
has "... said why" "home Wi-Fi up, but the mods' services' DNS redirect (iptables nat) can't be put in: their lookups stay off" "$log"
hasnt "... not a failed step" "home Wi-Fi joined, but" "$log"
has "... table 95: Wi-Fi's default" "default via 10.4.0.1 dev wlan0 table 95" "$(cat "$F/fw/ip4.route")"
check "... no redirect to the old server left" "" "$(cat "$F/fw/4/nat/HMGAPI_HOMEDNS")"
check "... route_localnet off (nothing to guard for)" 0 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
log=$(wk)
check "... still up at the next check" up "$(state)"
hasnt "... said once" "DNS redirect" "$log"
mv "$F/bin/iptables.real" "$F/bin/iptables"
log=$(wk)
has "... in once it can" "home Wi-Fi's DNS redirect for mods' services in now" "$log"
check "... the redirect to the new server" 2 "$(grep -c 'to-destination 10.10.10.102' "$F/fw/4/nat/HMGAPI_HOMEDNS")"
check "... route_localnet on again" 1 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
# one refused step while up: kept up for that check; a second in a row takes it down
mv "$F/bin/ip" "$F/bin/ip.real"
printf '#!/bin/bash\ncase "$*" in "route replace default via"*) echo "RTNETLINK answers: Network is unreachable" >&2; exit 2 ;; esac\nexec "$(dirname "$0")/ip.real" "$@"\n' > "$F/bin/ip"; chmod +x "$F/bin/ip"
log=$(wk)
check "its route refused once while up: still up" up "$(state)"
has "... said, for one check" "home Wi-Fi: its default route (table 95) can't be put in, for one check" "$log"
has "... table 95 not cut" "default via 10.4.0.1 dev wlan0 table 95" "$(cat "$F/fw/ip4.route")"
mv "$F/bin/ip" "$F/bin/ip.bad"; mv "$F/bin/ip.real" "$F/bin/ip"
log=$(wk)
check "... fine at the next: up" up "$(state)"
hasnt "... never taken down" "home Wi-Fi joined, but" "$log"
mv "$F/bin/ip" "$F/bin/ip.real"; mv "$F/bin/ip.bad" "$F/bin/ip"
wk >/dev/null
check "refused once again: a check that came up in between starts the count again" up "$(state)"
: > "$F/fw/ndc.log"
log=$(wk)
mv "$F/bin/ip.real" "$F/bin/ip"
check "refused at a second check in a row: failed" failed "$(state)"
check "... the car's own lookups back on its carrier's DNS before wlan0's servers go (route_up stopped before its setdefaultif)" "resolver setdefaultif rmnet0
resolver setifdns wlan0  255.255.255.255" "$(grep 'setdefaultif\|setifdns' "$F/fw/ndc.log")"
has "... said why" "home Wi-Fi joined, but its default route (table 95) can't be put in" "$log"
check "... nothing half set up: table 95 unreachable" "unreachable default table 95" "$(grep 'table 95' "$F/fw/ip4.route" || true)"
check "... route_localnet off" 0 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
check "... netd's DNS servers for wlan0 cleared (none can be set: the broadcast, never sent)" "resolver setifdns wlan0  255.255.255.255" "$(grep setifdns "$F/fw/ndc.log" | tail -1)"
hasnt "... no route to the DNS server left (main would send it on mobile data)" "10.10.10.102/32" "$(cat "$F/fw/ip4.route")"
has "... up again once it can (the gateway kept for the next try)" "home Wi-Fi up" "$(wk)"
check "... wifi.json up" up "$(state)"
: > "$F/fw/ndc.fail"
log=$(wk)
check "netd refuses the mods' DNS servers once while up: still up" up "$(state)"
has "... said" "home Wi-Fi: the mods' DNS servers can't be set (ndc), for one check" "$log"
log=$(wk)
check "... refused again (ndc says so with exit 0): failed" failed "$(state)"
has "... said why" "home Wi-Fi joined, but the mods' DNS servers can't be set (ndc)" "$log"
wk >/dev/null
rm "$F/fw/ndc.fail"
check "... a third: still failed (no more grace once it's down)" failed "$(state)"
check "... up again once it can" up "$(wk >/dev/null; state)"
# a 4xx answer is a refusal too (exit 0 all the same)
echo "400 0 Resolver command failed: wrong number of arguments" > "$F/fw/ndc.fail"
wk >/dev/null; log=$(wk)
check "netd answers 4xx at two checks: failed" failed "$(state)"
has "... said why" "home Wi-Fi joined, but the mods' DNS servers can't be set (ndc)" "$log"
rm "$F/fw/ndc.fail"
check "... up again once it can" up "$(wk >/dev/null; state)"
# the route to a DNS server off the subnet refused (a new lease, so the DNS steps run again)
dwas=$(cat "$F/fw/props/dhcp.wlan0.dns1"); printf 10.10.10.106 > "$F/fw/props/dhcp.wlan0.dns1"
mv "$F/bin/ip" "$F/bin/ip.real"
printf '#!/bin/bash\ncase "$*" in "route replace 10.10.10.106/32 "*) echo "RTNETLINK answers: Network is unreachable" >&2; exit 2 ;; esac\nexec "$(dirname "$0")/ip.real" "$@"\n' > "$F/bin/ip"; chmod +x "$F/bin/ip"
log=$(wk)
check "the route to its DNS server refused once while up: still up" up "$(state)"
has "... said, for one check" "home Wi-Fi: the route to its DNS server can't be put in, for one check" "$log"
log=$(wk)
mv "$F/bin/ip.real" "$F/bin/ip"
check "... refused at the next check too: failed" failed "$(state)"
has "... said why" "home Wi-Fi joined, but the route to its DNS server can't be put in" "$log"
check "... up again once it can" up "$(wk >/dev/null; state)"
has "... with that route" "10.10.10.106/32 via 10.4.0.1 dev wlan0 metric 1000" "$(cat "$F/fw/ip4.route")"
printf '%s' "$dwas" > "$F/fw/props/dhcp.wlan0.dns1"; wk >/dev/null
# the client moved to another network between two checks, and a step refused at that check: the one
# check's grace, then the new network's gateway, never the old lease's
FW=$F/fw PATH=$F/bin:$PATH ip route del 10.4.0.0/16 dev wlan0
FW=$F/fw PATH=$F/bin:$PATH ip route replace 10.5.0.0/16 dev wlan0 proto kernel
FW=$F/fw PATH=$F/bin:$PATH ip route replace default via 10.5.0.1 dev wlan0
: > "$F/fw/ndc.fail"
log=$(wk)
rm "$F/fw/ndc.fail"
check "another network, a step refused at once: still up for that check" up "$(state)"
check "... the new gateway kept, no longer up by the lease" "10.5.0.1 -" "$(cat "$WH/lease")"
log=$(wk)
check "... up at the next check" up "$(state)"
check "... through the new network's gateway" "default via 10.5.0.1 dev wlan0" "$(FW=$F/fw PATH=$F/bin:$PATH ip route show table 95 | grep default)"
has "... its DNS route through it too" "$dwas/32 via 10.5.0.1 dev wlan0 metric 1000" "$(cat "$F/fw/ip4.route")"
# ... and back on the first network
FW=$F/fw PATH=$F/bin:$PATH ip route del 10.5.0.0/16 dev wlan0
FW=$F/fw PATH=$F/bin:$PATH ip route replace 10.4.0.0/16 dev wlan0 proto kernel
FW=$F/fw PATH=$F/bin:$PATH ip route replace default via 10.4.0.1 dev wlan0
check "... back on the first network: up" up "$(wk >/dev/null; state)"
check "... through its gateway" "default via 10.4.0.1 dev wlan0" "$(FW=$F/fw PATH=$F/bin:$PATH ip route show table 95 | grep default)"
FW=$F/fw PATH=$F/bin:$PATH ip route del 10.5.0.0/16 dev wlan0 2>/dev/null || true
# its subnet's route refused: the same, at the second check
mv "$F/bin/ip" "$F/bin/ip.real"
printf '#!/bin/bash\ncase "$*" in "route replace 10.4.0.0/16 dev wlan0 table"*) echo "RTNETLINK answers: No such process" >&2; exit 2 ;; esac\nexec "$(dirname "$0")/ip.real" "$@"\n' > "$F/bin/ip"; chmod +x "$F/bin/ip"
wk >/dev/null
log=$(wk)
mv "$F/bin/ip.real" "$F/bin/ip"
check "its subnet's route refused at two checks: failed" failed "$(state)"
has "... said why" "home Wi-Fi joined, but its subnet's route (table 95) can't be put in" "$log"
check "... up again once it can" up "$(wk >/dev/null; state)"
# the lease can't be written (/data full or read-only): failed, never up
printf 10.10.10.103 > "$F/fw/props/dhcp.wlan0.dns1"
rm -f "$WH/lease"; mkdir "$WH/lease"
FW=$F/fw PATH=$F/bin:$PATH ip route replace default via 10.4.0.1 dev wlan0   # Android's (the gateway isn't in the lease)
log=$(wk 2)
rmdir "$WH/lease"
check "the lease can't be written, at two checks in one keeper: failed at the second too, not searching (Android's default route is gone after the first: the keeper kept the gateway)" failed "$(state)"
has "... said why" "home Wi-Fi joined, but its state can't be saved in" "$log"
hasnt "... never said up" "home Wi-Fi up" "$log"
hasnt "... its DNS route out again" "10.10.10.103/32" "$(cat "$F/fw/ip4.route")"
FW=$F/fw PATH=$F/bin:$PATH ip route replace default via 10.4.0.1 dev wlan0   # a new keeper (each wk) has no gateway of its own: Android's again
check "... up again once it can" up "$(wk >/dev/null; state)"
# a DNS route that can't be recorded (/data gone read-only after the route went in): taken out again at once
printf 10.10.10.104 > "$F/fw/props/dhcp.wlan0.dns1"
# (the fake ip turns the record into a folder right after that route goes in: nothing can be added to it)
broken_after() {   # $1: the ip command after which the DNS routes' record can't be written
    mv "$F/bin/ip" "$F/bin/ip.real"
    cat > "$F/bin/ip" <<S
#!/bin/bash
"\$(dirname "\$0")/ip.real" "\$@"; r=\$?
case "\$*" in "$1"*) rm -f "$WH/dnsroutes"; mkdir -p "$WH/dnsroutes" ;; esac
exit \$r
S
    chmod +x "$F/bin/ip"
}
broken_after "route replace 10.10.10.104/32 "
log=$(wk)
mv "$F/bin/ip.real" "$F/bin/ip"
hasnt "a DNS route that can't be recorded: not left in" "10.10.10.104/32" "$(cat "$F/fw/ip4.route")"
has "... said, for one check (it was up)" "home Wi-Fi: its state can't be saved in" "$log"
log=$(wk)
rmdir "$WH/dnsroutes"
check "... at the second check: failed" failed "$(state)"
hasnt "... still not left in" "10.10.10.104/32" "$(cat "$F/fw/ip4.route")"
check "... up again once it can" up "$(wk >/dev/null; state)"
has "... the route recorded then" "10.10.10.104/32" "$(cat "$WH/dnsroutes")"
# the record can't be emptied for the new lease (read, its routes out, then /data read-only): failed
printf 10.10.10.105 > "$F/fw/props/dhcp.wlan0.dns1"
broken_after "route del 10.10.10.104/32 "
wk >/dev/null
mv "$F/bin/ip.real" "$F/bin/ip"
log=$(wk)
rmdir "$WH/dnsroutes"
check "the DNS routes' record can't be emptied: failed" failed "$(state)"
has "... said why" "home Wi-Fi joined, but its state can't be saved in" "$log"
hasnt "... the old DNS route out" "10.10.10.104/32" "$(cat "$F/fw/ip4.route")"
hasnt "... no route to the new DNS server left unrecorded" "10.10.10.105/32" "$(cat "$F/fw/ip4.route")"
check "... up again once it can" up "$(wk >/dev/null; state)"
printf '%s' "$was" > "$F/fw/props/dhcp.wlan0.dns1"; wk >/dev/null
check "... and up on the old server again" up "$(state)"

# failed just before the car goes on: the reason it was said for goes with the client (said again at the next join)
: > "$F/fw/ndc.fail"; wk >/dev/null; wk >/dev/null; rm "$F/fw/ndc.fail"
check "failed, the car still off: its reason kept, so it's said once" "failed yes" "$(state) $([ -f "$WH/upfail" ] && echo yes || echo no)"

# the car on again
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
: > "$F/fw/apps.log"
log=$(wk)
has "the car on: back" "back to the car's Wi-Fi (the car is on): the car's Wi-Fi client off, the hotspot back" "$log"
check "... the failed step's reason gone with the client" no "$([ -f "$WH/upfail" ] && echo yes || echo no)"
check "... the projection hotspot, in its mode" 2 "$(cat "$F/fw/ap")"
check "... netd's DNS servers for wlan0 cleared first (the hotspot's wlan0 never keeps the home ones)" "resolver setifdns wlan0  255.255.255.255" "$(grep setifdns "$F/fw/ndc.log" | tail -1)"
check "... client off, then the hotspot" "client off
start 2" "$(grep -o 'client off\|start [12]' "$F/fw/apps.log")"
check "... table 95: unreachable, never the main table's mobile data" "unreachable default table 95" "$(grep 'table 95' "$F/fw/ip4.route" || true)"
check "... route_localnet off again" 0 "$(cat "$X/proc/sys/net/ipv4/conf/wlan0/route_localnet")"
check "... the 127.x guard gone" no "$([ -f "$F/fw/4/filter/HMGAPI_HOMELO" ] && echo yes || echo no)"
check "... waiting again" waiting "$(state)"

# the car off without parked (the screen goes dark with it): 30 s, then home Wi-Fi
echo adm > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
echo "2000.00 2000.00" > "$X/proc/uptime"
wk >/dev/null
check "the car just off: not yet (a stop for a moment)" 2 "$(cat "$F/fw/ap")"
echo "2020.00 2000.00" > "$X/proc/uptime"
wk >/dev/null
check "... 20 s: not yet" 2 "$(cat "$F/fw/ap")"
echo on > "$F/fw/veh.power"; wk >/dev/null; echo adm > "$F/fw/veh.power"
echo "2040.00 2000.00" > "$X/proc/uptime"
wk >/dev/null
check "on and off again: the 30 s start over" 2 "$(cat "$F/fw/ap")"
echo "2071.00 2000.00" > "$X/proc/uptime"
has "off 30 s: switched" "the car off: the hotspot off" "$(wk)"
check "... the hotspot off" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
echo on > "$F/fw/veh.power"
has "on again: back at once" "back to the car's Wi-Fi (the car is on): the car's Wi-Fi client off, the hotspot back" "$(wk)"

# a power status that can't be read is not "off": the car may be driving
echo - > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.gear.park"; at_s 2100
wk >/dev/null; at_s 2200; wk >/dev/null
check "the power status unreadable (-) for 100 s: the hotspot left alone" "2 waiting" "$(ap) $(state)"
echo 1 > "$F/fw/veh.parked"; wk >/dev/null
check "... an old parked reading doesn't change that" 2 "$(ap)"
rm "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; wk >/dev/null; at_s 2240; wk >/dev/null
check "no answer from the vehicle service: the same" 2 "$(ap)"
echo adm > "$F/fw/veh.power"; wk >/dev/null; at_s 2255; wk >/dev/null
echo - > "$F/fw/veh.power"; wk >/dev/null; echo adm > "$F/fw/veh.power"; at_s 2275; wk >/dev/null
check "off, unreadable, off again: the 30 s start over" 2 "$(ap)"
at_s 2306; echo 1 > "$F/fw/veh.gear.park"; wk >/dev/null
check "... then home Wi-Fi" off "$(ap)"
echo - > "$F/fw/veh.power"; wk >/dev/null
check "home Wi-Fi on with the car off, then unreadable in P: it stays" off "$(ap)"
echo 0 > "$F/fw/veh.gear.park"
has "... out of P: back" "out of P: the car's Wi-Fi client off, the hotspot back" "$(wk)"
echo 1 > "$F/fw/veh.gear.park"; wk >/dev/null; verb now 5 >/dev/null
has "Connect now with the status unreadable: on request" "on request: the hotspot off, the car's Wi-Fi client on" "$(wk)"
wk >/dev/null; check "... it stays in P" off "$(ap)"
at_s 2700; has "... and ends when the minutes are up, as with the car on" "the hotspot back" "$(wk)"
verb now 5 >/dev/null; wk >/dev/null; echo 0 > "$F/fw/veh.gear.park"
has "... and out of P" "out of P: the car's Wi-Fi client off, the hotspot back" "$(wk)"
echo 1 > "$F/fw/veh.gear.park"; echo on > "$F/fw/veh.power"; verb now 5 >/dev/null; wk >/dev/null; echo adm > "$F/fw/veh.power"; wk >/dev/null; at_s 3100; wk >/dev/null
echo - > "$F/fw/veh.power"; wk >/dev/null
check "Connect now, then the car off, the minutes up, unreadable for a moment: it stays" off "$(ap)"
echo on > "$F/fw/veh.power"; wk >/dev/null; at_s 2100

# on request (the app's "Connect now"; later the updater): in P, with the car on
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; echo 0 > "$F/fw/veh.gear.park"
wk >/dev/null
out=$(verb now 5 || true)
has "now: refused out of P" "shift to P first" "$out"
echo 1 > "$F/fw/veh.gear.park"
check "now: minutes checked" "minutes: 1 to 240, or 0 for no time limit" "$(verb now 999 || true)"
has "now: in P" "home Wi-Fi on for 5 minutes" "$(verb now 5)"
has "... switched on the next check" "on request: the hotspot off, the car's Wi-Fi client on" "$(wk)"
check "... the hotspot off" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
wk >/dev/null
check "... stays while the car is on, in P" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
echo 0 > "$F/fw/veh.gear.park"
has "out of P: back at once" "out of P: the car's Wi-Fi client off, the hotspot back" "$(wk)"
check "... the hotspot" 2 "$(cat "$F/fw/ap")"
echo 1 > "$F/fw/veh.gear.park"
verb now 1 >/dev/null; wk >/dev/null
verb back >/dev/null
has "back: the hotspot again" "the car's Wi-Fi client off, the hotspot back" "$(wk)"
verb now 1 >/dev/null; wk >/dev/null
echo "2400.00 2000.00" > "$X/proc/uptime"
has "the time up: back" "the car's Wi-Fi client off, the hotspot back" "$(wk)"
check "... the request gone" no "$([ -f "$X/data/hmgapi/wifi/manual" ] && echo yes || echo no)"
has "now 030: thirty minutes, not octal" "home Wi-Fi on for 30 minutes" "$(verb now 030)"
check "... ends 30 minutes on" "$(($(read -r u r < "$X/proc/uptime"; echo ${u%.*}) + 1800))" "$(read -r b m < "$X/data/hmgapi/wifi/manual"; echo "$m")"
verb back >/dev/null; wk >/dev/null
has "now 0: no time limit" "home Wi-Fi on until you shift out of P" "$(verb now 0)"
has "... switched on" "on request: the hotspot off, the car's Wi-Fi client on" "$(wk)"
echo "99999.00 2000.00" > "$X/proc/uptime"
wk >/dev/null
check "... still on hours later, in P" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
echo 0 > "$F/fw/veh.gear.park"
has "... out of P: back" "out of P: the car's Wi-Fi client off, the hotspot back" "$(wk)"
check "... the request gone" no "$([ -f "$X/data/hmgapi/wifi/manual" ] && echo yes || echo no)"
echo 1 > "$F/fw/veh.gear.park"
echo "2400.00 2000.00" > "$X/proc/uptime"
# this script stays when home Wi-Fi goes off, so it answers for that; switched on and not published yet isn't "off"
printf 'projection aa\n' > "$X/data/hmgapi/state/wifi.txt"
r=0; out=$(verb now 5) || r=$?; check "now with home Wi-Fi off: said" "1 home Wi-Fi is off (HMG-API settings)" "$r $out"
mkdir -p "$X/data/hmgapi/settings/allow"; : > "$X/data/hmgapi/settings/allow/home_wifi"
r=0; out=$(verb now 5) || r=$?; has "... just switched on: what to do, not \"off\"" "1 home Wi-Fi is on, but not set up yet: try again in a few seconds" "$r $out"
rm -f "$X/data/hmgapi/settings/allow/home_wifi"; printf 'home\n' > "$X/data/hmgapi/state/wifi.txt"
# every saved network forgotten during a request: nothing to look for, so the hotspot doesn't wait for the time to be up
cp "$NET" "$NET.keep"; cp "$F/fw/nets" "$F/fw/nets.keep"; first=$(verb saved | sed -n 1p); verb now 0 >/dev/null; wk >/dev/null
verb forget "$first" >/dev/null; wk >/dev/null
check "one of two networks forgotten during Connect now: still looking for the other" "searching off" "$(state) $(ap)"
verb saved | while IFS= read -r n; do verb forget "$n" </dev/null >/dev/null; done; log=$(wk)
has "... the last one too: over, the hotspot again" "the car's Wi-Fi client off, the hotspot back" "$log"
check "... the request gone" "waiting 2 no" "$(state) $(ap) $([ -f "$X/data/hmgapi/wifi/manual" ] && echo yes || echo no)"
mv "$NET.keep" "$NET"; mv "$F/fw/nets.keep" "$F/fw/nets"
mv "$NET" "$NET.keep"; check "now with no saved networks: refused" "no saved networks: add one first" "$(verb now 5 || true)"; mv "$NET.keep" "$NET"

# a restart while parked: Android remembers Wi-Fi on; the hotspot comes back first
echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"
wk >/dev/null
echo boot-2 > "$X/proc/sys/kernel/random/boot_id"; echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
has "after a restart: HMG-API's client from before put back to the hotspot" "after a restart while home Wi-Fi was on" "$(wk)"
check "... the hotspot" 2 "$(cat "$F/fw/ap")"

# the car's own Wi-Fi settings, not HMG-API: left alone
echo running > "$F/fw/props/init.svc.wpa_supplicant"
wk >/dev/null
check "the car's own client (its settings): left alone" stock "$(state)"
: > "$F/fw/ndc.log"; verb down >/dev/null
check "... home Wi-Fi off meanwhile: its DNS servers (Android's) left alone" "" "$(grep setifdns "$F/fw/ndc.log" || true)"
echo stopped > "$F/fw/props/init.svc.wpa_supplicant"

# home Wi-Fi turned off while parked and on: the hotspot back
echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"
wk >/dev/null
: > "$F/fw/apps.log"
verb down >/dev/null
check "down while parked: the hotspot back" 2 "$(cat "$F/fw/ap")"
check "... the client off" no "$([ -f "$F/fw/client" ] && echo yes || echo no)"
check "... table 95's unreachable default out too (home Wi-Fi off, the uninstaller)" "" "$(grep 'table 95' "$F/fw/ip4.route" || true)"

# the hotspot off before home Wi-Fi switched: it stays off afterwards (no mod asks for the projection AP)
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; wk >/dev/null
rm -f "$F/fw/ap"
echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"
has "the hotspot off, parked: the client on" "the car off: the hotspot off, the car's Wi-Fi client on" "$(wk)"
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
: > "$F/fw/apps.log"
has "the car on: the client off, the hotspot left off as it was" "the hotspot left off, as it was" "$(wk)"
check "... no hotspot started" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
check "... nothing asked to start one" "" "$(grep -o 'start [12]' "$F/fw/apps.log" || true)"
# one wrong reading never leaves the hotspot off for good (no mod asks for the projection AP here)
WS=$X/data/hmgapi/wifi
park() { echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"; }
caron() { echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; }
# a start that fails: the mode is owed, and the next switch brings it back
echo 2 > "$F/fw/ap"; park; wk >/dev/null
: > "$F/fw/start.fail"; caron
has "the hotspot doesn't come back: said, tried again shortly" "the hotspot didn't come back" "$(wk)"
check "... owed: mode 2" 2 "$(cat "$WS/apowed" 2>/dev/null)"
rm -f "$F/fw/start.fail"; park; wk >/dev/null
check "... parked again, the hotspot still off: the owed mode saved, not 0" 2 "$(cat "$WS/apmode")"
caron
has "... the car on: back" "the hotspot back" "$(wk)"
check "... in mode 2, nothing owed now" "2 no" "$(cat "$F/fw/ap") $([ -f "$WS/apowed" ] && echo yes || echo no)"
# a failed start retried with the car on, every 30 s, a stop first (Android can sit at "starting" with no hostapd)
park; wk >/dev/null
: > "$F/fw/start.fail"; caron; wk >/dev/null
check "a failed start with the car on: owed" 2 "$(cat "$WS/apowed" 2>/dev/null)"
echo "3000.00 2000.00" > "$X/proc/uptime"
has "... the next check: tried again" "the hotspot still didn't come back, try 1 of 10" "$(wk)"
hasnt "... not again within 30 s" "try 2" "$(wk)"
echo "3031.00 2000.00" > "$X/proc/uptime"
has "... 30 s later: again" "try 2 of 10" "$(wk)"
rm -f "$F/fw/start.fail"; : > "$F/fw/apps.log"; echo "3062.00 2000.00" > "$X/proc/uptime"
has "... and back" "the hotspot back, try 3" "$(wk)"
check "... one call that looks first (no stop of its own)" "retry" "$(grep -o -E '(stop|start|retry) ?[12]?$' "$F/fw/apps.log" | sed 's/ [12]$//' | tr '\n' ' ' | sed 's/ $//')"
check "... in mode 2, nothing owed, the count gone" "2 no no" "$(cat "$F/fw/ap") $([ -f "$WS/apowed" ] && echo yes || echo no) $([ -f "$WS/apretry" ] && echo yes || echo no)"
: > "$F/fw/start.fail"; park; wk >/dev/null; caron; wk >/dev/null
for u in 4000 4031 4062 4093 4124 4155 4186 4217 4248 4279 4310; do echo "$u.00 2000.00" > "$X/proc/uptime"; wk >/dev/null; done
check "... 10 tries a failure, then it waits for the next switch" "10" "$(cut -d' ' -f2 "$WS/apretry")"
echo "4341.00 2000.00" > "$X/proc/uptime"
hasnt "... no 11th" "try 11" "$(wk)"
park; wk >/dev/null; caron; wk >/dev/null
check "... the switch back starts the count again" no "$([ -f "$WS/apretry" ] && echo yes || echo no)"
echo "4400.00 2000.00" > "$X/proc/uptime"
has "... the next failure: 10 more tries, in the same boot" "try 1 of 10" "$(wk)"
# a hotspot that came up some other way while owed (a slow start, the car's own service, the owner's own
# hotspot): left as it is, not stopped and started in mode 2
echo 1 > "$F/fw/ap"; : > "$F/fw/apps.log"; echo "4431.00 2000.00" > "$X/proc/uptime"
has "owed, but the owner's hotspot is up (mode 1): left as it is" "left as it is" "$(wk)"
check "... still mode 1, nothing stopped or started" "1 " "$(cat "$F/fw/ap") $(grep -o -E '(stop|start [12])$' "$F/fw/apps.log" || true)"
check "... nothing owed, the count gone" "no no" "$([ -f "$WS/apowed" ] && echo yes || echo no) $([ -f "$WS/apretry" ] && echo yes || echo no)"
echo "4462.00 2000.00" > "$X/proc/uptime"
hasnt "... and not tried again" "try " "$(wk)"
rm -f "$F/fw/start.fail"
# the client doesn't go off with the car on: still HMG-API's (not taken for the car's own), no hotspot
# start while it runs, tried again
rm -f "$F/fw/ap"; echo 2 > "$F/fw/ap"; park; wk >/dev/null
: > "$F/fw/clientoff.fail"; : > "$F/fw/apps.log"; caron
has "the client doesn't go off: said, tried again" "the car's Wi-Fi client didn't go off (client state 0): tried again shortly" "$(wk)"
check "... no hotspot start while it runs" "" "$(grep -o -E 'start [12]$' "$F/fw/apps.log" || true)"
check "... still HMG-API's client (not the car's own)" yes "$([ -f "$WS/mode" ] && echo yes || echo no)"
has "... the next check: tried again" "didn't go off" "$(wk)"
rm -f "$F/fw/clientoff.fail"
has "... then it goes off, the hotspot back" "the car's Wi-Fi client off, the hotspot back" "$(wk)"
check "... in mode 2" 2 "$(cat "$F/fw/ap")"
# a client that never reads off (260903: Android's state can rest at 4, unknown): the third time the hotspot anyway
rm -f "$F/fw/ap"; echo 2 > "$F/fw/ap"; park; wk >/dev/null
: > "$F/fw/clientoff.fail"; rm -f "$F/fw/ap"; caron; : > "$F/fw/apps.log"
has "a client that never reads off: the third time (one keeper, three checks), the hotspot back anyway" "the hotspot back" "$(wk 3)"
check "... in mode 2" 2 "$(cat "$F/fw/ap" 2>/dev/null)"
rm -f "$F/fw/clientoff.fail"
# home Wi-Fi switched off after a restart while it had the client, a mod still asking for projection: tried again
rm -f "$F/fw/ap"; echo 2 > "$F/fw/ap"; park; wk >/dev/null; rm -f "$F/fw/ap"; cat "$X/proc/sys/kernel/random/boot_id" > "$WS/mode"
cp "$X/data/hmgapi/state/wifi.txt" "$X/data/hmgapi/state/wifi.txt.k"; echo 'projection aa' > "$X/data/hmgapi/state/wifi.txt"
: > "$F/fw/clientoff.fail"; caron; wk >/dev/null; rm -f "$F/fw/clientoff.fail"
has "home Wi-Fi off, the client didn't go off once: tried again, the hotspot back" "the hotspot back" "$(wk)"
mv "$X/data/hmgapi/state/wifi.txt.k" "$X/data/hmgapi/state/wifi.txt"
park; wk >/dev/null; echo boot-2b > "$X/proc/sys/kernel/random/boot_id"; rm -f "$F/fw/start.fail" "$WS/apretry"
# a restart: nothing switched until Android has finished booting (its Wi-Fi service loads and unloads the driver once then)
caron; rm -f "$F/fw/props/sys.boot_completed"
hasnt "a restart before Android finished booting: nothing switched" "after a restart" "$(wk)"
check "... HMG-API's client left on for now" yes "$([ -f "$F/fw/client" ] && echo yes || echo no)"
echo 1 > "$F/fw/props/sys.boot_completed"; echo "20.00 10.00" > "$X/proc/uptime"
hasnt "... booted, but under 30 s up: still nothing" "after a restart" "$(wk)"
echo "35.00 20.00" > "$X/proc/uptime"
has "... then: the hotspot back" "after a restart while home Wi-Fi was on: the car's Wi-Fi client off, the hotspot back" "$(wk)"
echo 0 > "$F/fw/props/sys.boot_completed"   # an app install, for a moment
park
has "... settled once this boot: an app install's moment doesn't pause it" "the car off: the hotspot off, the car's Wi-Fi client on" "$(wk)"
: > "$F/fw/start.fail"
out=$(verb down)
has "wifi.sh down, the hotspot doesn't come back: not promised again" "not tried again" "$out"
hasnt "... no \"tried again shortly\"" "tried again shortly" "$out"
rm -f "$F/fw/start.fail" "$WS/apowed"; echo 1 > "$F/fw/props/sys.boot_completed"; echo 2 > "$F/fw/ap"; caron; wk >/dev/null
echo "2400.00 2000.00" > "$X/proc/uptime"
# the car's own Wi-Fi service stopped the hotspot first (EV6 260903 at ACC OFF), wireless Android Auto on the car
rm -f "$F/fw/ap"; mkdir -p "$X/system/etc/permissions"; : > "$X/system/etc/permissions/com.hkmc.software.connectivity.androidauto_wireless.xml"
park; wk >/dev/null
check "the car stopped the hotspot first, its wireless Android Auto feature on: 2 saved" 2 "$(cat "$WS/apmode")"
caron; wk >/dev/null
check "... the car on: back in mode 2" 2 "$(cat "$F/fw/ap" 2>/dev/null)"
rm -f "$X/system/etc/permissions/com.hkmc.software.connectivity.androidauto_wireless.xml"
# stop takes the hotspot down, then fails
echo 1 > "$F/fw/ap"; : > "$F/fw/stop.fail"; park; wk >/dev/null; rm -f "$F/fw/stop.fail"
check "stop fails after taking the hotspot down: 2 saved, not 0" 2 "$(cat "$WS/apmode")"
caron; wk >/dev/null
check "... the car on: back" 2 "$(cat "$F/fw/ap" 2>/dev/null)"
rm -f "$F/fw/ap"
echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"; wk >/dev/null
verb down >/dev/null
check "down while parked, the hotspot off before: still off" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"

# ---- the projection AP ("wifi": {"projection": true}): the engine
rm -f "$D/settings/allow/home_wifi" "$D/settings/hmgapi.json"
mkdir -p "$D/mods/aa"
echo '{"id": "aa", "version": "1.0.0", "wifi": {"projection": true}}' > "$D/mods/aa/mod.json"
eng publish-state
check "publish with a projection ask runs" 0 $rc
check "the keeper's asks: the projection AP for aa, no home Wi-Fi" "projection aa" "$(cat "$D/state/wifi.txt")"
has "the keeper runs without home Wi-Fi, from boot" "hmgapi wifi root boot yes script /data/hmgapi/state/wifi.sh" "$(cat "$D/state/services.txt")"
has "... the vehicle service runs anyway (the gear check)" "hmgapi vehicle " "$(cat "$D/state/services.txt")"
eng plan
has "the plan: the projection AP" "wifi     the projection AP up from boot, once each boot, unless a Wi-Fi client is on [aa]" "$out"
has "the plan: the hotspot feature comes with it (the chip powered)" "com.hkmc.software.wifihotspot" "$out"
has "the plan: home Wi-Fi still off" "home Wi-Fi  off" "$out"
mkdir -p "$D/mods/bad-wifi"
echo '{"id": "bad-wifi", "version": "1.0.0", "wifi": {"projection": true, "hotspot": "yes"}}' > "$D/mods/bad-wifi/mod.json"
eng publish-state
check "a malformed Wi-Fi request doesn't break state publication" 0 $rc
check "only the valid projection request is published" "projection aa" "$(cat "$D/state/wifi.txt")"
rm -rf "$D/mods/bad-wifi"

# ---- the projection AP: the keeper
cp "$D/state/wifi.txt" "$X/data/hmgapi/state/wifi.txt"
echo boot-3 > "$X/proc/sys/kernel/random/boot_id"
rm -f "$F/fw/ap" "$F/fw/wifisvc" "$X/data/hmgapi/wifi/mode"
echo stopped > "$F/fw/props/init.svc.wpa_supplicant"
: > "$F/fw/apps.log"
wk >/dev/null
check "from boot, no Wi-Fi service yet: nothing tried" "" "$(cat "$F/fw/apps.log")"
: > "$F/fw/wifisvc"
log=$(wk)
has "the Wi-Fi service there: the projection AP up" "projection AP: up in mode 2 (requested by aa)" "$log"
check "... in mode 2 (connectivity)" 2 "$(cat "$F/fw/ap")"
check "... home Wi-Fi off in the status" off "$(state)"
rm "$F/fw/ap"; : > "$F/fw/apps.log"
wk >/dev/null
check "... once a boot: the car turning it off later is left alone" "" "$(cat "$F/fw/apps.log")"
echo boot-4 > "$X/proc/sys/kernel/random/boot_id"
echo 1 > "$F/fw/ap"
has "a new boot, the plain hotspot already up: left as it is" "projection AP: already up" "$(wk)"
check "... still the plain one" 1 "$(cat "$F/fw/ap")"
echo boot-5 > "$X/proc/sys/kernel/random/boot_id"
rm "$F/fw/ap"; echo running > "$F/fw/props/init.svc.wpa_supplicant"
has "the car's own Wi-Fi client on: left alone" "the car's own Wi-Fi client is on or set to restore, left alone" "$(wk)"
check "... no AP" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
echo stopped > "$F/fw/props/init.svc.wpa_supplicant"
echo boot-6 > "$X/proc/sys/kernel/random/boot_id"
mv "$F/bin/app_process" "$F/bin/app_process.ok"
printf '#!/bin/sh\necho "app_process $*" >> "$FW/apps.log"; echo "projection AP didn\x27t come on"; exit 1\n' > "$F/bin/app_process"; chmod +x "$F/bin/app_process"
has "it doesn't come on: said once" "projection AP: not up yet, trying again" "$(wk)"
hasnt "... and not again" "not up yet" "$(wk)"
mv "$F/bin/app_process.ok" "$F/bin/app_process"
has "... tried again, up" "projection AP: up in mode 2 (requested by aa)" "$(wk)"
# Android says it's on, but there's no wlan0 yet (a USB Wi-Fi adapter plugged in after the start, #386)
echo boot-6a > "$X/proc/sys/kernel/random/boot_id"; rm -f "$F/fw/ap"
mv "$F/bin/app_process" "$F/bin/app_process.ok"
printf '#!/bin/sh\necho "app_process $*" >> "$FW/apps.log"; echo "already up, but there\x27s no wlan0"; exit 3\n' > "$F/bin/app_process"; chmod +x "$F/bin/app_process"
has "on without wlan0: said" "projection AP: already up, but there's no wlan0; looked at again once there is" "$(wk)"
mv "$F/bin/app_process.ok" "$F/bin/app_process"
: > "$F/fw/apps.log"
check "... no wlan0 still: nothing said" "" "$(wk | grep "projection AP")"
check "... and no Dalvik start for it" "" "$(cat "$F/fw/apps.log")"
mkdir -p "$X/sys/class/net/wlan0"
has "... looked at again once it's there" "projection AP: up in mode 2 (requested by aa)" "$(wk)"
: > "$F/fw/apps.log"; wk >/dev/null
check "... and then done for this boot" "" "$(cat "$F/fw/apps.log")"
rm -r "$X/sys/class/net/wlan0"
# QuickBoot: the same boot resumes; the keeper's sleep took far longer than asked (/proc/uptime counts
# the suspend). A fake sleep moves the clock: by what it was asked, or by 400 s more (a suspend).
mkdir -p "$F/sleepbin"
printf '#!/bin/sh\necho "$1" >> "$FW/sleeps"; read -r u r < "%s/proc/uptime"; u=${u%%.*}; echo "$((u + $1 + ${SUSPEND:-0})).00 0" > "%s/proc/uptime"\n' "$X" "$X" > "$F/sleepbin/sleep"; chmod +x "$F/sleepbin/sleep"
# slept <sed expression> <file>: wifi.sh with its loop changed, and the fake sleep as a function too: mksh (the
# unit's shell) has sleep built in, so PATH alone never reaches it
slept() { sed -e "$1" "$D/state/wifi.sh" | { IFS= read -r l1; printf '%s\nsleep() { "%s" "$@"; }\n' "$l1" "$F/sleepbin/sleep"; cat; } > "$2"; }
slept 's/^while :; do$/for _k in $(seq 1 ${KEEPS:-1}); do keep; tick; done; keep; exit 0/' "$D/state/wifi.sh.t"
wt() { r=0; HMGAPI_TEST_ROOT=$X FW=$F/fw KEEPS=${1:-1} SUSPEND=${SUSPEND:-0} PATH=$F/sleepbin:$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.t" 2>&1 || r=$?
    [ $r = 0 ] || { echo "FAIL  the keeper exited $r, after: $last" >&2; fail=1; }; }
rm "$F/fw/ap"; : > "$F/fw/apps.log"
log=$(wt)
hasnt "a plain sleep, the AP off since: still the car's choice" "projection AP" "$log"
check "... not started" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
mkdir -p "$F/fw/props"; echo 1 > "$F/fw/props/sys.hmgapi.ap.restarted"
rm -f "$WS/apowed"; echo "$(cat "$X/proc/sys/kernel/random/boot_id") 10 0" > "$WS/apretry"
SUSPEND=400; log=$(wt); SUSPEND=0
check "... a suspend starts the hotspot's 10 tries again" no "$([ -f "$WS/apretry" ] && echo yes || echo no)"
has "back from a QuickBoot suspend: said" "back from a suspend" "$log"
check "... a restart from before it (hostapd missing) doesn't count any more" 0 "$(cat "$F/fw/props/sys.hmgapi.ap.restarted")"
has "... the projection AP up again" "projection AP: up in mode 2 (requested by aa)" "$log"
check "... in mode 2" 2 "$(cat "$F/fw/ap")"
echo boot-6b > "$X/proc/sys/kernel/random/boot_id"
rm "$F/fw/ap"; : > "$F/fw/sleeps"
mv "$F/bin/app_process" "$F/bin/app_process.ok"
printf '#!/bin/sh\necho "app_process $*" >> "$FW/apps.log"; echo "projection AP didn\x27t come on"; exit 1\n' > "$F/bin/app_process"; chmod +x "$F/bin/app_process"
wt 31 >/dev/null
check "it keeps not coming on: every 2 s for about a minute (29 checks), then every 30 s (2, in steps of 2)" "59 2" "$(grep -c . "$F/fw/sleeps") $(sort -u "$F/fw/sleeps")"
mv "$F/bin/app_process.ok" "$F/bin/app_process"
has "... and up once it can" "projection AP: up in mode 2 (requested by aa)" "$(wt)"
# ---- the car off, projection wanted (hook.Wifi.takeForProjection: the owner tapped Reconnect; a phone in use)
printf 'home\nprojection aa\n' > "$X/data/hmgapi/state/wifi.txt"
HOLD=$X/data/hmgapi/wifi/hold
off() {   # the car just off at 10000 s, its screen on, doors closed, the projection hotspot up
    rm -f "$HOLD" "$X/data/hmgapi/wifi/offsince" "$X/data/hmgapi/wifi/manual" "$X/data/hmgapi/wifi/mode" "$F/fw/neigh" "$F/fw/client" "$X/data/hmgapi/state/engine.lock"
    echo 2 > "$F/fw/ap"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"
    echo adm > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; echo 1 > "$F/fw/veh.doors.closed"; echo 1 > "$F/fw/veh.gear.park"; at_s 10000
}
home() { off; wk >/dev/null; at_s 10031; wk >/dev/null; }   # ... and home Wi-Fi has the radio since 10031 s
held() { home; verb projection >/dev/null; wk >/dev/null; }   # ... and it was asked back
door() { echo $1 > "$F/fw/veh.doors.closed"; wk; }
phone() { echo "$1" > "$F/fw/neigh"; }
# the client feature's file not in (the base state off, home Wi-Fi switched on, not applied yet): the radio left alone
rm -f "$CLF"; home
check "switched on, the client not applied yet: the hotspot left up, says so" "2 apply" "$(ap) $(state)"
r=0; out=$(verb now 5) || r=$?; has "... Connect now: apply and restart" "1 home Wi-Fi is on, but the car's Wi-Fi client isn't yet: tap Apply changes in the HMG-API app, then restart" "$r $out"
: > "$CLF"
home; check "off 30 s, no phone in use: home Wi-Fi, as before" off "$(ap)"
verb back >/dev/null; wk >/dev/null
check "back doesn't end it with the car off, as before" off "$(ap)"
echo 1 > "$X/data/hmgapi/wifi/apmode"
check "projection: answered" "switching from home Wi-Fi" "$(verb projection)"
has "... the hotspot back" "asked for by projection: the car's Wi-Fi client off, the hotspot back" "$(wk)"
check "... the projection one, even if the plain one was on before; wifi.json says projection" "2 projection" "$(ap) $(state)"
at_s 10600; wk 3 >/dev/null
check "... held 9 minutes on" 2 "$(ap)"
check "asked again: held" held "$(verb projection)"
check "... for 30 minutes from then" "$((10600 + 1800))" "$(read -r b u d < "$HOLD"; echo "$u")"
at_s 12399; wk >/dev/null; check "... held at 29:59" 2 "$(ap)"
at_s 12400; has "30 minutes: let go" "not held for projection any more: 30 minutes are up" "$(wk)"
check "... home Wi-Fi again" off "$(ap)"
held; at_s 11831; phone "192.168.0.9 lladdr aa REACHABLE"; wk >/dev/null
check "30 minutes, a phone still in use: let go all the same (30 minutes in all)" off "$(ap)"
off; verb projection >/dev/null; wk >/dev/null; at_s 11800; phone "192.168.0.9 lladdr aa REACHABLE"; wk >/dev/null
check "... also when asked before home Wi-Fi had it" off "$(ap)"
# the driver gone: a door opened, then closed, no phone in use
held; at_s 10200; door 0 >/dev/null; check "a door open: held" 2 "$(ap)"
has "... closed again: let go" "not held for projection any more: a door opened and closed" "$(door 1)"
held; at_s 10060; door 0 >/dev/null; door 1 >/dev/null
check "a door within 2 minutes (a passenger, the phone still joining): held" 2 "$(ap)"
at_s 10152; has "... no phone by then: let go" "a door opened and closed" "$(wk)"
held; at_s 10200; phone "192.168.0.9 lladdr aa REACHABLE"; door 0 >/dev/null; door 1 >/dev/null
check "a passenger out, the phone in use: held" 2 "$(ap)"
rm "$F/fw/neigh"; has "... then the phone gone too: let go" "a door opened and closed" "$(wk)"
home; echo 0 > "$F/fw/veh.doors.closed"; verb projection >/dev/null; wk >/dev/null; at_s 10200; door 1 >/dev/null
check "a door already open at the tap, closed: that's getting in, held" 2 "$(ap)"
door 0 >/dev/null; has "... the next one is getting out" "a door opened and closed" "$(door 1)"
home; echo - > "$F/fw/veh.doors.closed"; verb projection >/dev/null; wk >/dev/null; at_s 10600; wk 3 >/dev/null
check "doors that can't be read: held" 2 "$(ap)"
at_s 11831; has "... until the 30 minutes" "30 minutes are up" "$(wk)"
# the car's screen off, the car on, a restart: never held
held; echo delay_mode > "$F/fw/veh.power"; has "the screen off: let go at once" "the car's screen is off" "$(wk)"
check "... home Wi-Fi again" off "$(ap)"
for p in delay_mode preparing_off off; do echo $p > "$F/fw/veh.power"; r=0; out=$(verb projection) || r=$?; check "refused with the screen off ($p)" "1 the car's screen is off no" "$r $out $([ -f "$HOLD" ] && echo yes || echo no)"; done
held; echo - > "$F/fw/veh.power"; wk >/dev/null; check "the power status unreadable: held" 2 "$(ap)"
at_s 11831; wk >/dev/null; check "... 30 minutes at most, then the hotspot stays (never taken on an unreadable status)" "2 waiting" "$(ap) $(state)"
held; echo on > "$F/fw/veh.power"; has "the car on: let go, the hotspot stays" "the car is on" "$(wk)"; check "... waiting" "2 waiting" "$(ap) $(state)"
check "asked with the car on: held, nothing to keep" "held no" "$(verb projection) $([ -f "$HOLD" ] && echo yes || echo no)"
verb now 5 >/dev/null; wk >/dev/null
check "Connect now on, asked with the car on: switched back" switching "$(set -- $(verb projection); echo $1)"
wk >/dev/null; check "... the hotspot, Connect now over" "2 no" "$(ap) $([ -f "$X/data/hmgapi/wifi/manual" ] && echo yes || echo no)"
held; echo boot-9 > "$X/proc/sys/kernel/random/boot_id"; has "a hold from before a restart" "a restart" "$(wk)"
# the hold's file empty (a power cut, or a full disk, while it was written): it must not keep home Wi-Fi off for good
off; : > "$HOLD"; wk >/dev/null; at_s 10031; wk >/dev/null
check "a hold that can't be read: gone, home Wi-Fi as without it" "off searching no" "$(ap) $(state) $([ -f "$HOLD" ] && echo yes || echo no)"
# the owner's way out of a hold
held; verb now 5 >/dev/null; wk >/dev/null
check "Connect now ends a hold" "off no" "$(ap) $([ -f "$HOLD" ] && echo yes || echo no)"
held; check "projection off: let go" "not held" "$(verb projection off)"
wk >/dev/null; check "... home Wi-Fi again" "off searching" "$(ap) $(state)"
# Reconnect while the hotspot comes back from home Wi-Fi joined with a step refused (the client's mode gone,
# wifi.json still failed): mods can't start it yet (WifiAp.attachProjection), so switching, not held
off; echo '{"state": "failed", "rssi": 0, "freq": 0}' > "$X/data/hmgapi/public/wifi.json"
check "projection while wifi.json still says failed: switching" "switching from home Wi-Fi" "$(verb projection)"
rm -f "$HOLD"
# HMG-API's own downloads over home Wi-Fi
home; mkdir -p "$X/proc/77"
STAGE=$X/data/hmgapi/settings/allow/auto_stage_updates; mkdir -p "${STAGE%/*}"
for c in update-check update catalog-install; do rm -f "$STAGE"; [ $c != update-check ] || : > "$STAGE"; echo "$c 77" > "$X/data/hmgapi/state/engine.lock"
    r=0; out=$(verb projection) || r=$?; check "a download running ($c): asked first" "3 busy: HMG-API is downloading" "$r $out"; done
wk >/dev/null; check "... nothing switched" off "$(ap)"
check "... anyway" "switching from home Wi-Fi" "$(verb projection anyway)"
home; echo "update-check 77" > "$X/data/hmgapi/state/engine.lock"; check "an update check that doesn't fetch mods isn't a download" "switching from home Wi-Fi" "$(verb projection)"
home; echo "apply 77" > "$X/data/hmgapi/state/engine.lock"; check "an apply isn't a download" "switching from home Wi-Fi" "$(verb projection)"
home; echo "update 77" > "$X/data/hmgapi/state/engine.lock"; rmdir "$X/proc/77"; check "a run that ended isn't one either" "switching from home Wi-Fi" "$(verb projection)"
r=0; out=$(verb projection now) || r=$?; check "another word: refused" "2 projection [anyway | off]" "$r $out"
printf 'projection aa\n' > "$X/data/hmgapi/state/wifi.txt"; r=0; out=$(verb projection) || r=$?; check "home Wi-Fi turned off: said" "1 home Wi-Fi is off" "$r $out"
printf 'home\nprojection aa\n' > "$X/data/hmgapi/state/wifi.txt"
# asked before home Wi-Fi has the radio, the phone still connecting: not taken at 30 s
off; wk >/dev/null; at_s 10010
check "asked 10 s after the car went off: held" held "$(verb projection)"
at_s 10031; wk >/dev/null; at_s 10080; wk >/dev/null
check "... no phone in use yet at 30 s: the hotspot stays up" "2 projection" "$(ap) $(state)"
# a Connect now the keeper hasn't acted on yet
off; echo on > "$F/fw/veh.power"; wk >/dev/null; verb now 5 >/dev/null
check "Connect now, then projection before the keeper's next check: held" held "$(verb projection)"
wk >/dev/null; check "... the hotspot stays" "2 waiting" "$(ap) $(state)"
# asked while the keeper is switching to home Wi-Fi: during <tool> $1's call $2, the answer and wifi.json in $FW/asked
during() {
    mv "$F/bin/$1" "$F/bin/$1.ok"; rm -f "$F/fw/asked"
    printf '#!/bin/bash\n[ "$*" = "%s" ] && [ ! -f "$FW/asked" ] && { : > "$FW/asked"; { "%s" "%s" projection; cat "%s"; } > "$FW/asked" 2>&1; }\nexec "$0.ok" "$@"\n' \
        "$2" "$UNIT_SH" "$D/state/wifi.sh" "$X/data/hmgapi/public/wifi.json" > "$F/bin/$1"; chmod +x "$F/bin/$1"
    log=$(wk); mv "$F/bin/$1.ok" "$F/bin/$1"
    asked=$(sed 's/.*"state": "\([a-z]*\)".*/\1/' "$F/fw/asked")
}
for c in stop "client on"; do
    off; wk >/dev/null; at_s 10031; : > "$F/fw/apps.log"
    during app_process "/system/bin hmgapi.engine.WifiAp $c"
    check "asked while home Wi-Fi takes the radio (WifiAp $c): switching, and wifi.json keeps mods off it" "switching from home Wi-Fi
searching" "$asked"
    n=$(grep -c "client on" "$F/fw/apps.log" || true); wk >/dev/null
    check "... the hotspot back at the next check" "2 projection" "$(ap) $(state)"
    [ "$c" = "client on" ] || check "... the client not started for nothing" 0 "$n"
done
# asked while the hotspot is on its way back: mods can't start it yet (WifiAp.attachProjection goes by wifi.json)
home; echo on > "$F/fw/veh.power"; during app_process "/system/bin hmgapi.engine.WifiAp start 2"
check "the car just on, asked while the hotspot comes back: switching, not held" "switching from home Wi-Fi
searching" "$asked"
check "... then held" "2 waiting held" "$(ap) $(state) $(verb projection)"
home; verb projection >/dev/null; during app_process "/system/bin hmgapi.engine.WifiAp start 2"
check "the car off, asked again meanwhile: the same" "switching from home Wi-Fi
searching" "$asked"
check "... then held" "2 projection held" "$(ap) $(state) $(verb projection)"
off; wk >/dev/null; at_s 10031; : > "$F/fw/apps.log"; during ip "neigh show dev wlan0"
check "asked just before it takes the radio: held" "held
waiting" "$asked"
check "... and it doesn't take it" "2 no" "$(ap) $(grep -q 'WifiAp stop' "$F/fw/apps.log" && echo yes || echo no)"
wk >/dev/null; check "... nor later" "2 projection" "$(ap) $(state)"
off; echo on > "$F/fw/veh.power"; wk >/dev/null; verb now 5 >/dev/null; : > "$F/fw/apps.log"; during hmgapid "vehicle gear.park"
check "the car on, asked just before Connect now takes it: held" "held
waiting" "$asked"
check "... and it doesn't take it" "2 no" "$(ap) $(grep -q 'WifiAp stop' "$F/fw/apps.log" && echo yes || echo no)"
wk >/dev/null; check "... nor later" "2 waiting" "$(ap) $(state)"
# the hotspot doesn't come back at the first try: the projection AP's own check tries again
home; verb projection >/dev/null; mv "$F/bin/app_process" "$F/bin/app_process.ok"
printf '#!/bin/bash\n[ "$3" = start ] && { echo "projection AP didn\x27t come on"; exit 1; }\nexec "$0.ok" "$@"\n' > "$F/bin/app_process"; chmod +x "$F/bin/app_process"
wk >/dev/null; mv "$F/bin/app_process.ok" "$F/bin/app_process"
check "asked for, but the hotspot doesn't start: off for now" off "$(ap)"
has "... up at the next check" "projection AP: up in mode 2 (requested by aa)" "$(wk)"; check "... held" "2 projection" "$(ap) $(state)"
# a phone in use, the car off with its screen on (adm): not taken at all
off; phone "fe80::1 lladdr aa router DELAY"; wk >/dev/null; at_s 10600
has "a phone in use: home Wi-Fi waits, said" "a phone is using the car's Wi-Fi: home Wi-Fi waits" "$(wk)"
check "... wifi.json says projection" "2 projection" "$(ap) $(state)"
echo 1 > "$F/fw/veh.parked"; wk >/dev/null; check "... nor taken at parked" 2 "$(ap)"
at_s 11801; wk >/dev/null; check "... for 30 minutes at most" off "$(ap)"
for l in "192.168.0.9 lladdr aa STALE" "192.168.0.9  FAILED" "192.168.0.9  INCOMPLETE" ""; do
    off; phone "$l"; wk >/dev/null; at_s 10031; wk >/dev/null; check "a phone that left ([$l]): home Wi-Fi" off "$(ap)"; done
off; phone "fe80::1 lladdr aa REACHABLE"; echo delay_mode > "$F/fw/veh.power"; wk >/dev/null; at_s 10031; wk >/dev/null
check "the screen off: as before, a phone or not" off "$(ap)"
off; phone "192.168.0.9 lladdr aa REACHABLE"; echo 1 > "$F/fw/veh.parked"
printf '#!/bin/bash\n[ "$1" = neigh ] && { cat "$FW/neigh"; echo "192.168.0.9 lladdr aa STALE" > "$FW/neigh"; exit; }\nexec "$(dirname "$0")/ip.real" "$@"\n' > "$F/bin/ip.stale"
mv "$F/bin/ip" "$F/bin/ip.real"; mv "$F/bin/ip.stale" "$F/bin/ip"; chmod +x "$F/bin/ip"
wk 3 >/dev/null; mv "$F/bin/ip.real" "$F/bin/ip"
check "STALE for a moment between two packets: still in use" 2 "$(ap)"
wk >/dev/null; check "... (a keeper that never saw it in use: taken)" off "$(ap)"
# the keeper's loop: it looks for a request every 2 s, its other checks every 10
home; : > "$F/fw/sleeps"; wt >/dev/null
check "home Wi-Fi on: 10 s in steps of 2" "2 2 2 2 2" "$(echo $(cat "$F/fw/sleeps"))"
: > "$F/fw/sleeps"; : > "$WS/poke"; wt >/dev/null
check "... a search or a chosen network asked for: seen after 2 s" "2 no" "$(echo $(cat "$F/fw/sleeps")) $([ -f "$WS/poke" ] && echo yes || echo no)"
home; verb projection >/dev/null; : > "$F/fw/sleeps"
slept 's/^while :; do$/tick; keep; tick; exit 0/' "$D/state/wifi.sh.t2"
HMGAPI_TEST_ROOT=$X PATH=$F/sleepbin:$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.t2" >/dev/null 2>&1 || true
check "... a request seen after 2 s; held: a check every 6" "2 2 2 2" "$(echo $(cat "$F/fw/sleeps"))"
# hmgapid and wifi.sh of different versions (an update: the daemon is the old one until the restart)
c=$(sed -n 's/^#define WIFI_PROJECTION "\(.*\)"   .*/\1/p' core/hmgapid/hmgapid.c | sed 's/\\"/"/g')
check "hmgapid knows this script's projection line" 1 "$(grep -c -x -F -- "$c" "$D/state/wifi.sh")"
r=0; out=$(HMGAPI_TEST_ROOT=$X PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.n" frobnicate 2>&1) || r=$?; check "a word the script doesn't know: refused, no second keeper" "2 wifi.sh: unknown: frobnicate" "$r $out"
off; at_s 10000; echo on > "$F/fw/veh.power"; rm -f "$X/data/hmgapi/public/wifi.json"
HMGAPI_TEST_ROOT=$X KEEPS=1 PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.n" "$(sed -n 's/^hmgapi wifi .* //p' "$D/state/services.txt")" >/dev/null 2>&1
check "the service's own argument (its hash): the keeper runs" waiting "$(state)"
off; rm -f "$HOLD" "$X/data/hmgapi/wifi/offsince" "$D/settings/allow/home_wifi"
# with home Wi-Fi on too: home Wi-Fi has the radio while parked, and brings the AP back itself
: > "$D/settings/allow/home_wifi"
eng publish-state
check "both asks" "home
projection aa" "$(cat "$D/state/wifi.txt")"
cp "$D/state/wifi.txt" "$X/data/hmgapi/state/wifi.txt"
echo boot-7 > "$X/proc/sys/kernel/random/boot_id"
echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"
echo 2 > "$F/fw/ap"
log=$(wk 2)
has "parked: home Wi-Fi switches as before" "the car off: the hotspot off, the car's Wi-Fi client on" "$log"
check "... the AP stays off while the client is on" no "$([ -f "$F/fw/ap" ] && echo yes || echo no)"
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
has "the car on: the AP back (home Wi-Fi's)" "the hotspot back" "$(wk)"
check "... mode 2" 2 "$(cat "$F/fw/ap")"
# the AP off when home Wi-Fi switched, a mod asking for it: it comes back in mode 2
rm -f "$F/fw/ap"
echo delay_mode > "$F/fw/veh.power"; echo 1 > "$F/fw/veh.parked"
wk >/dev/null
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
has "the AP off before, a projection mod: back in mode 2 when the car is on" "the hotspot back" "$(wk)"
check "... mode 2" 2 "$(cat "$F/fw/ap")"
# ---- a second hotspot on tether next to the car's client (root verbs: ap2, client5, client24)
A2=$X/data/hmgapi/wifi/ap2 WS=$X/data/hmgapi/wifi
mkdir -p "$X/sys/class/net/wlan0"; echo 00:90:4c:11:22:33 > "$X/sys/class/net/wlan0/address"
mv "$F/bin/hmgapid" "$F/bin/hmgapid.base"; mv "$F/bin/ip" "$F/bin/ip.base"; mv "$F/bin/app_process" "$F/bin/app_process.base"
cat > "$F/bin/hmgapid" <<'S'
#!/bin/bash
sedi() { sed -i.bak "$@"; for _f; do :; done; rm -f "$_f.bak"; }   # GNU and BSD (macOS) sed both take -i.bak
perm() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }         # a file's mode bits: GNU stat, else BSD
# the new ops (wifi dhd/iface/wl), hostapd's control socket, the client's band commands; the rest as before
case "$1 $2" in
    "wifi dhd") case $3 in
        get) echo "proptx $(cat "$FW/proptx" 2>/dev/null || echo 1)" ;;
        set) echo "dhd set $4 $5" >> "$FW/a2.log"; [ -f "$FW/dhd.fail" ] && { echo "dhd: error -19 (ENODEV)"; exit 1; }
            echo "$5" > "$FW/proptx"; echo "proptx $5" ;;
        esac; exit 0 ;;
    "wifi iface") case $3 in
        add) echo "iface add $4 $5" >> "$FW/a2.log"; [ -f "$FW/iface.refuse.$5" ] && { echo "wifi iface add: error -22 (EINVAL)"; exit 1; }
            mkdir -p "$HMGAPI_TEST_ROOT/sys/class/net/$5"
            echo 00:00:00:00:00:00 > "$HMGAPI_TEST_ROOT/sys/class/net/$5/address"; echo "added, with no MAC (all zero): set one before using it" ;;
        del) echo "iface del $4" >> "$FW/a2.log"; echo "the kernel said yes, but the interface is still listed (the driver may keep it until a restart)" ;;
        esac; exit 0 ;;
    "wifi wl") [ -f "$FW/chanspec" ] || { echo "wl: error -19 (ENODEV)"; exit 1; }; cat "$FW/chanspec"; exit 0 ;;
    "wifi ie") echo "wifi ie $3 $4" >> "$FW/a2.log"; A=$HMGAPI_TEST_ROOT/data/hmgapi/wifi/ap2
        case $3 in
            add) { printf '%s ' "$4"; sed -n 's/^ie=//p' "$A/projection" | tr -d '\n'; } > "$A/ie.sent"
                echo "Apple's element ($(( $(sed -n 's/^ie=//p' "$A/projection" | tr -d '\n' | wc -c) / 2 )) bytes) on $4: beacon ok, probe response ok, association response ok" ;;
            del) rm -f "$A/ie.sent"; echo "Apple's element removed" ;;
        esac; exit 0 ;;
    wpa\ */hmgapi-ap2/ctrl/*) echo "$3" >> "$FW/hapd.log"; [ -f "$FW/hapd.up" ] || exit 1
        i=$(sed -n 's/^interface=//p' "$FW/hostapd.conf.seen" 2>/dev/null); [ -z "$i" ] || [ "$i" = "${2##*/}" ] || exit 1   # its socket is named for its interface
        case $3 in STATUS) printf 'state=ENABLED\nfreq=%s\nchannel=%s\nnum_sta[0]=%s\n' "$(cat "$FW/hapd.freq")" "$(cat "$FW/hapd.ch")" "$(cat "$FW/phones" 2>/dev/null || echo 1)" ;; *) echo OK ;; esac; exit 0 ;;
    wpa\ *) echo "$*" >> "$FW/args.log"; c=$3
        [ "$c" != - ] || IFS= read -r c   # the command from stdin (one with a key in it)
        case $c in "SET_NETWORK "*" psk "*) echo "${c%% psk *} psk (hidden)" ;; *) echo "$c" ;; esac >> "$FW/wpa.cmds"
        [ ! -f "$FW/client" ] || ! "$FW/../bin/nets" "$c" || exit 0
        [ "$3" != - ] || exit 0
        case $3 in
            SCAN) [ -f "$FW/client" ] || exit 1; [ -f "$FW/scan.drive" ] && echo 0 > "$FW/veh.gear.park"
                [ -f "$FW/scan.gone" ] && rm -f "$HMGAPI_TEST_ROOT/data/hmgapi/wifi/search/"[0-9]*   # who asked gives up meanwhile
                n=$(cat "$FW/scan.busy" 2>/dev/null || echo 0); [ "$n" -gt 0 ] && { echo $((n - 1)) > "$FW/scan.busy"; echo FAIL-BUSY; exit 0; } ;;
            SCAN_RESULTS) [ -f "$FW/scan.fail" ] && { echo FAIL; exit 0; }; [ -f "$FW/scan5" ] && { cat "$FW/scan5"; exit 0; } ;;
            "GET_NETWORK "*" freq_list") if [ -f "$FW/netfreq" ]; then cat "$FW/netfreq"; else echo FAIL; fi; exit 0 ;;
            "SET_NETWORK "*" freq_list "*) v=${3#SET_NETWORK * freq_list }
                [ "$v" = '""' ] && [ -f "$FW/emptyfail" ] && { echo FAIL; exit 0; }
                echo "$v" > "$FW/freqlist"; echo OK; exit 0 ;;
            RECONNECT) nf=2437; fl=" $(cat "$FW/freqlist" 2>/dev/null) "   # limited to 5 GHz: the strongest listed one it sees
                ns=$(sed -n 's/^ssid=//p' "$FW/wpa.status")   # its own network only, the strongest it may join
                case $fl in *" "[25][0-9][0-9][0-9]" "*) bs=-999; [ -f "$FW/scan5" ] && while IFS=$(printf '\t') read -r b f sg fg nm; do [ "$nm" = "$ns" ] || continue; case $fl in *" $f "*) [ "$sg" -gt "$bs" ] 2>/dev/null && { bs=$sg; nf=$f; } ;; esac; done < "$FW/scan5" ;; esac
                sedi "s/^freq=.*/freq=$nf/" "$FW/wpa.status"
                case $fl in *" 5"[0-9][0-9][0-9]" "*) ;; *" 24"[0-9][0-9]" "*) echo "chanspec 0x10$(( (nf - 2407) / 5 )) channel $(( (nf - 2407) / 5 )) width 20 band 2.4" > "$FW/chanspec" ;; esac   # 2.4 GHz only: on that channel
                [ -f "$FW/model_cs" ] && [ "$nf" -ge 5000 ] && echo "chanspec 0xd8 channel $(( (nf - 5000) / 5 )) width 40 band 5" > "$FW/chanspec"
                [ -f "$FW/model_disc" ] && sedi "s/^wpa_state=.*/wpa_state=COMPLETED/" "$FW/wpa.status"; echo OK; exit 0 ;;
            DISCONNECT) [ -f "$FW/model_disc" ] && sedi "s/^wpa_state=.*/wpa_state=DISCONNECTED/" "$FW/wpa.status"; echo OK; exit 0 ;;
        esac ;;
esac
exec "$FW/../bin/hmgapid.base" "$@"
S
cat > "$F/bin/app_process" <<'S'
#!/bin/bash
# WifiAp projection-config: the network wireless CarPlay/Android Auto give the phone ($FW/projconf), 0600
case "$3" in projection-config)
    echo "app_process $*" >> "$FW/apps.log"
    [ -f "$FW/projconf" ] || { echo "no hotspot settings in Android's Wi-Fi service"; exit 1; }
    (umask 077; cp "$FW/projconf" "$4"); echo "written: $4"; exit 0 ;;
plain-key) echo "app_process $*" >> "$FW/apps.log"; exec java -cp "$HW_CP" hmgapi.engine.WifiAp plain-key "$4" ;;
hotspot-data)   # the car's hotspot connection: up on rmnet1 ($FW/data.fail: it doesn't come up)
    echo "app_process $*" >> "$FW/apps.log"
    if [ -f "$FW/data.fail" ]; then printf 'state=failed\nwhy=the hotspot connection did not come up in a minute\n' > "$4"; exit 1; fi
    printf 'state=up\niface=rmnet1\ndns=10.0.0.53 10.0.0.54\n' > "$4"; trap 'exit 0' TERM; while :; do sleep 0.2; done ;;
plain-config)
    echo "app_process $*" >> "$FW/apps.log"
    [ -f "$FW/plainconf" ] || { echo "no usable hotspot in Android's hotspot settings (hotspot fields)"; exit 1; }
    (umask 077; cp "$FW/plainconf" "$4"); echo "written: $4"; exit 0 ;;
esac
exec "$FW/../bin/app_process.base" "$@"
S
cat > "$F/bin/ip" <<'S'
#!/bin/bash
[ "$1" = -4 ] && shift
case "$1 $2" in
    "addr ") cat "$FW/a2.addr" 2>/dev/null ;;
    "route ") cat "$FW/a2.route" 2>/dev/null ;;
    "route show") cat "$FW/a2.show" 2>/dev/null ;;   # Android's routes on wlan0, once home Wi-Fi has an address
    "neigh show") cat "$FW/neigh" 2>/dev/null ;;
    "addr flush") echo "ip addr flush $4" >> "$FW/a2.log" ;;
    "link set") echo "ip link set $3 $4" >> "$FW/a2.log"; [ "$4" = address ] && echo "$5" > "$HMGAPI_TEST_ROOT/sys/class/net/$3/address" ;;
esac
exit 0
S
cat > "$F/bin/ifconfig" <<'S'
#!/bin/sh
echo "ifconfig $*" >> "$FW/a2.log"
S
cat > "$F/bin/hostapd" <<'S'
#!/bin/bash
sedi() { sed -i.bak "$@"; for _f; do :; done; rm -f "$_f.bak"; }   # GNU and BSD (macOS) sed both take -i.bak
perm() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }         # a file's mode bits: GNU stat, else BSD
# told to stop, it may take its time (hostapd.slow: seconds), and holds tether and its control socket until it's gone
c=$1; trap '[ ! -f "$FW/hostapd.slow" ] || sleep "$(cat "$FW/hostapd.slow")"; [ "$(cat "$FW/hapd.up" 2>/dev/null)" = $$ ] && rm -f "$FW/hapd.up"; exit 0' TERM   # its own only (a restart's new one may be up)
if [ -f "$FW/hostapd.slow" ] && o=$(cat "$FW/hapd.up" 2>/dev/null) && kill -0 "$o" 2>/dev/null; then echo "hostapd: ctrl_iface exists and seems to be in use - cannot override it" >> "$FW/a2.log"; exit 1; fi
[ ! -f "$FW/hostapd.stuck" ] || while :; do sleep 0.2; done   # never comes up
# hostapd drops to the wifi user before it reads its config: every folder on the way must let that user
# through (others' x; or the group's, under /data/misc/wifi, which is wifi's), the config readable by the
# group (root:wifi), the control folder the group's (wifi:wifi 770)
reach() {
    d=$1
    while [ -n "$d" ] && [ "$d" != "$HMGAPI_TEST_ROOT" ]; do
        m=$(perm "$d"); o=${m#"${m%?}"}; g=${m%?}; g=${g#"${g%?}"}
        case $d in "$HMGAPI_TEST_ROOT"/data/misc/wifi|"$HMGAPI_TEST_ROOT"/data/misc/wifi/*) x=$(( (g & 1) | (o & 1) )) ;; *) x=$((o & 1)) ;; esac
        [ $x = 1 ] || { echo "hostapd: $d isn't reachable for the wifi user ($m)" >> "$FW/a2.log"; exit 1; }
        d=${d%/*}
    done
}
reach "${c%/*}"
m=$(perm "$c"); g=${m%?}; g=${g#"${g%?}"}; [ $((g & 4)) = 4 ] || { echo "hostapd: $c isn't readable for the wifi group ($m)" >> "$FW/a2.log"; exit 1; }
cd=$(grep '^ctrl_interface=' "$c" | cut -d= -f2); [ -d "$cd" ] && reach "$cd" && [ "$(perm "$cd")" = 770 ] || { echo "hostapd: its control folder isn't wifi's ($cd)" >> "$FW/a2.log"; exit 1; }
ch=$(grep '^channel=' "$c" | cut -d= -f2); echo "$ch" > "$FW/hapd.ch"
if [ "$ch" -le 14 ]; then echo $((2407 + 5 * ch)) > "$FW/hapd.freq"; else echo $((5000 + 5 * ch)) > "$FW/hapd.freq"; fi
cp "$c" "$FW/hostapd.conf.seen"; perm "$c" > "$FW/hostapd.conf.mode"; echo "hostapd" >> "$FW/a2.log"; echo $$ > "$FW/hapd.up"
[ ! -f "$FW/a2.addr.up" ] || cp "$FW/a2.addr.up" "$FW/a2.addr"   # the unit's addresses once the hotspot is up, its own among them
while :; do sleep 0.2; done
S
cat > "$F/bin/dnsmasq" <<'S'
#!/bin/bash
# as on the unit: no /var/run, so without --pid-file (no path) it exits at once
case " $* " in *" --pid-file "*) ;; *) echo "dnsmasq: failed to open pidfile /var/run/dnsmasq.pid: No such file or directory" >&2; exit 5 ;; esac
echo "dnsmasq $*" >> "$FW/a2.log"; trap 'exit 0' TERM
# its stdin, as Android's dnsmasq waits on it: at its end (or readable) at once it spins, silent it sleeps
if [ -f "$FW/dns.look" ]; then t=$SECONDS; read -r -t 3 _; if [ $((SECONDS - t)) -ge 2 ]; then echo silent; else echo ready; fi > "$FW/dns.stdin"; fi
while :; do sleep 0.2; done
S
cat > "$F/bin/ping" <<'S'
#!/bin/sh
if [ -f "$FW/ping.fail" ]; then echo "5 packets transmitted, 0 received, 100% packet loss, time 800ms"; else echo "5 packets transmitted, 5 received, 0% packet loss, time 800ms"; fi
S
chmod +x "$F/bin/"*
printf '#!/bin/sh\n:\n' > "$F/bin/chown"
mkdir -p "$X/data/misc/wifi"
cat > "$X/data/misc/wifi/hostapd.conf" <<'C'
interface=wlan0
driver=nl80211
ctrl_interface=/data/misc/wifi/hostapd
ssid=Car_AP
channel=36
ieee80211n=1
hw_mode=a
max_num_sta=5
ht_capab=[HT40+][SHORT-GI-20][SHORT-GI-40]
apple_device_ie=0000020021
wpa=2
rsn_pairwise=CCMP
wpa_passphrase=st\ock$pass1
C
printf 'ssid=Kia_Ab3d\nkey=k\\ey$HOME12\nband=5\nchannel=149\nsource=connectivity\nie=00000200aa\n' > "$F/fw/projconf"
: > "$F/fw/client"; echo 1 > "$F/fw/proptx"; echo 10.1.0.1 > "$F/fw/props/dhcp.wlan0.gateway"; echo running > "$F/fw/props/init.svc.wpa_supplicant"
printf 'bssid=aa:aa\nfreq=2437\nssid=Willows\nid=0\nwpa_state=COMPLETED\n' > "$F/fw/wpa.status"
echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
printf '    inet 127.0.0.1/8 scope host lo\n    inet 192.168.0.123/24 brd 192.168.0.255 scope global eth0\n    inet 10.1.0.156/16 brd 10.1.255.255 scope global wlan0\n' > "$F/fw/a2.addr"
printf 'default via 10.1.0.1 dev wlan0\n10.1.0.0/16 dev wlan0  proto kernel  scope link  src 10.1.0.156\n192.168.0.0/24 dev eth0  proto kernel  scope link  src 192.168.0.123\n' > "$F/fw/a2.route"
bootnow() { cat "$X/proc/sys/kernel/random/boot_id"; }
yn() { "$@" >/dev/null 2>&1 && echo yes || echo no; }
bootnow > "$WS/mode"   # home Wi-Fi joined (HMG-API's client)
: > "$F/fw/a2.log"; : > "$F/fw/wpa.cmds"; : > "$F/fw/apps.log"
out=$(verb ap2 up)
has "ap2 up, home Wi-Fi joined: on the client's channel and width (its chanspec)" "up: tether on the car's client's channel, channel 6 (20 MHz)" "$out"
has "... on 192.168.77.0/24, clear of eth0's 192.168.0.123" "subnet 192.168.77.0/24" "$out"
at2() { grep -n -m1 -- "$1" "$F/fw/a2.log" | cut -d: -f1; }
check "... in order: proptx off, the interface added, its MAC, hostapd, then DHCP" yes "$([ "$(at2 'dhd set proptx 0')" -lt "$(at2 'iface add wlan0 tether')" ] && [ "$(at2 'iface add')" -lt "$(at2 'ip link set tether address')" ] && [ "$(at2 'ip link set tether address')" -lt "$(at2 '^hostapd')" ] && [ "$(at2 '^hostapd')" -lt "$(at2 '^dnsmasq')" ] && echo yes || echo no)"
check "... the all-zero MAC: wlan0's, locally administered" 02:90:4c:91:22:33 "$(cat "$X/sys/class/net/tether/address")"
check "... proptx off" 0 "$(cat "$F/fw/proptx")"
check "... the client left joined (home Wi-Fi wanted)" "" "$(grep -x DISCONNECT "$F/fw/wpa.cmds" || true)"
check "... hostapd's config readable by its wifi user only (640)" 640 "$(cat "$F/fw/hostapd.conf.mode")"
check "... the projection network as it is (a backslash and a \$ kept), WPA2, Apple's element from Android's settings" "apple_device_ie=00000200aa|rsn_pairwise=CCMP|ssid=Kia_Ab3d|wpa=2|wpa_key_mgmt=WPA-PSK|wpa_passphrase=k\\ey\$HOME12" "$(grep -E '^(ssid|wpa_passphrase|apple_device_ie|wpa|wpa_key_mgmt|rsn_pairwise)=' "$F/fw/hostapd.conf.seen" | LC_ALL=C sort | paste -sd'|' -)"
check "... interface, control socket and radio ours (2.4 GHz, 20 MHz)" "interface=tether|ctrl_interface=$X/data/misc/wifi/hmgapi-ap2/ctrl|hw_mode=g|channel=6|ht_capab=[SHORT-GI-20]" "$(grep -E '^(interface|ctrl_interface|channel|hw_mode|ht_capab)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
hasnt "... nothing of the stock hotspot's own name or key" "Car_AP" "$(cat "$F/fw/hostapd.conf.seen")"
has "... DHCP only, on tether, the chosen subnet, no pidfile (no /var/run on the unit)" "--port=0 --pid-file --bind-interfaces --interface=tether" "$(grep '^dnsmasq' "$F/fw/a2.log")"
has "... its range" "--dhcp-range=192.168.77.10,192.168.77.30,1h" "$(grep '^dnsmasq' "$F/fw/a2.log")"
has "... tether addressed" "ifconfig tether 192.168.77.1 netmask 255.255.255.0 up" "$(cat "$F/fw/a2.log")"
check "... ap2 mode, this boot" "$(bootnow)" "$(cat "$A2/active")"
check "ap2 up again while up: already up (the hooks' and the keeper's requests meet here)" "already up, channel 6" "$(verb ap2 up)"
check "ap2 status" "client COMPLETED 2437 MHz | hotspot on tether ENABLED channel 6, phones 1 | subnet 192.168.77 | mobile data off: local only" "$(verb ap2 status)"
# ap2 mode: the keeper never starts the stock wlan0 hotspot, and keeps the client on (idle when home Wi-Fi isn't wanted)
mkdir -p "$X/data/hmgapi/settings/allow"; : > "$X/data/hmgapi/settings/allow/wifi_ap2"   # (ap2 mode on for this part)
mkdir -p "$A2"; bootnow > "$A2/hooks"; rm -f "$A2/nohooks" "$A2/late"   # (from this boot's start: HMG-API's Wi-Fi hooks said they're in, as system_server does: hmgapid ap2 hooks)
printf 'home\nprojection aa\n' > "$X/data/hmgapi/state/wifi.txt.a2"; cp "$X/data/hmgapi/state/wifi.txt" "$X/data/hmgapi/state/wifi.txt.keep"; cp "$X/data/hmgapi/state/wifi.txt.a2" "$X/data/hmgapi/state/wifi.txt"
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; rm -f "$X/data/hmgapi/wifi/manual"
: > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"
out=$(wk)
check "ap2 mode, the car on: no stock hotspot started, no client off, no projection start" "" "$(grep -E 'start [12]|client off|ensure-projection' "$F/fw/apps.log" || true)"
check "... home Wi-Fi stays up (the hotspot is on tether)" "$(bootnow)" "$(cat "$WS/mode" 2>/dev/null)"
hasnt "... the client isn't taken for the owner's own" "stock" "$(state)"
: > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"; hp=$(cat "$A2/hostapd.pid")
out=$(verb down)
has "the keeper stopped (or HMG-API uninstalled): the hotspot on tether down too" "the hotspot on tether down" "$out"
sleep 0.3; check "... hostapd stopped, proptx back, no ap2.json left (later boots' hooks don't wait on it), no hostapd config" "no 1 gone gone" "$(kill -0 "$hp" 2>/dev/null && echo yes || echo no) $(cat "$F/fw/proptx") $([ -f "$X/data/hmgapi/public/ap2.json" ] && echo there || echo gone) $([ -d "$X/data/misc/wifi/hmgapi-ap2" ] && echo there || echo gone)"
check "... handed back as without ap2: the client ap2 kept on goes off (the car's own hotspot can start)" yes "$(grep -q 'client off' "$F/fw/apps.log" && echo yes || echo no)"
bootnow > "$WS/mode"; verb ap2 up >/dev/null; rm -f "$WS/mode"   # (home Wi-Fi not wanted now)
rm -f "$X/data/hmgapi/settings/allow/wifi_ap2"; echo old-boot > "$A2/active.keep"; cp "$A2/active" "$A2/active.now"; echo old-boot > "$A2/active"; mv "$A2/proptx.was" "$A2/proptx.now"   # (a new boot forgets that one: a2boot)
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
check "ap2 from another boot: not ap2 mode (the client is the owner's own again)" stock "$(wk >/dev/null; state)"
mv "$A2/active.now" "$A2/active"; mv "$A2/proptx.now" "$A2/proptx.was"; rm -f "$A2/active.keep"
cp "$X/data/hmgapi/state/wifi.txt.keep" "$X/data/hmgapi/state/wifi.txt"; rm -f "$X/data/hmgapi/state/wifi.txt.keep" "$X/data/hmgapi/state/wifi.txt.a2"
hp=$(cat "$A2/hostapd.pid"); : > "$F/fw/apps.log"
out=$(verb ap2 down)
has "ap2 down: the driver keeping tether is said, not an error" "still listed" "$out"
check "... proptx back as it was" 1 "$(cat "$F/fw/proptx")"
sleep 0.5; check "... hostapd stopped" no "$(kill -0 "$hp" 2>/dev/null && echo yes || echo no)"
check "... no pids, no ap2 mode, no projection file" "" "$(ls "$A2"/*.pid "$A2/active" "$A2/projection" 2>/dev/null)"
has "... home Wi-Fi not wanted: the client off again, as without ap2" "app_process /system/bin hmgapi.engine.WifiAp client off" "$(cat "$F/fw/apps.log")"
echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"
# nothing in 192.168.0 either; the client's 5 GHz channel at its real width (80 MHz)
printf '    inet 10.1.0.156/16 brd 10.1.255.255 scope global wlan0\n' > "$F/fw/a2.addr"; printf 'default via 10.1.0.1 dev wlan0\n10.1.0.0/16 dev wlan0\n' > "$F/fw/a2.route"
sedi 's/^freq=.*/freq=5745/' "$F/fw/wpa.status"; echo "chanspec 0xe09b channel 149 width 80 band 5" > "$F/fw/chanspec"; bootnow > "$WS/mode"
out=$(verb ap2 up)
has "nothing overlaps any of them: still not the stock 192.168.0.x" "subnet 192.168.77.0/24" "$out"
check "... the client on ch 149 at 80 MHz: the hotspot the same" "hw_mode=a|channel=149|ht_capab=[HT40+][SHORT-GI-20][SHORT-GI-40]|ieee80211ac=1|vht_oper_chwidth=1|vht_oper_centr_freq_seg0_idx=155" "$(grep -E '^(channel|hw_mode|ht_capab|ieee80211ac|vht_oper_chwidth|vht_oper_centr_freq_seg0_idx)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
verb ap2 down >/dev/null
echo "chanspec 0xd897 channel 149 width 40 band 5" > "$F/fw/chanspec"; bootnow > "$WS/mode"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"
verb ap2 up >/dev/null
check "... at 40 MHz: 40" "channel=149|ht_capab=[HT40+][SHORT-GI-20][SHORT-GI-40]" "$(grep -E '^(channel|ht_capab|ieee80211ac)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
verb ap2 down >/dev/null
# home Wi-Fi not wanted: the client idle (disconnected), the hotspot on its own channel
rm -f "$WS/mode"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"; : > "$F/fw/wpa.cmds"
has "home Wi-Fi not joined: its own channel" "its own channel (home Wi-Fi isn't joined), channel 44 (40 MHz)" "$(verb ap2 up 44 40)"
check "... the client disconnected (idle)" DISCONNECT "$(grep -x DISCONNECT "$F/fw/wpa.cmds")"
check "... 44 at 40 MHz" "channel=44|ht_capab=[HT40+][SHORT-GI-20][SHORT-GI-40]" "$(grep -E '^(channel|ht_capab)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
verb ap2 down >/dev/null
# the client off: turned on for tether first (the stock wlan0 hotspot off for it)
echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; rm -f "$F/fw/client"; : > "$F/fw/apps.log"
has "the client off: on first, for tether" "the car's client on for tether" "$(verb ap2 up 36 40)"
check "... the stock hotspot stopped, then the client on" "stop|client on" "$(grep -o -E 'WifiAp (stop|client on)$' "$F/fw/apps.log" | sed 's/WifiAp //' | paste -sd'|' -)"
verb ap2 down >/dev/null
echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"; bootnow > "$WS/mode"
sedi 's/^freq=.*/freq=2437/' "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
# the projection network unreadable: the car's last hotspot settings, with a warning, exactly as they are
rm -f "$F/fw/projconf"
out=$(verb ap2 up || true)
has "no projection network: a warning" "warning: the projection network couldn't be read" "$out"
has "... and up" "up: tether on the car's client's channel" "$out"
check "... the stock settings instead, a backslash and a \$ kept" "ssid=Car_AP|wpa_passphrase=st\\ock\$pass1" "$(grep -E '^(ssid|wpa_passphrase)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
verb ap2 down >/dev/null
# refusals
mv "$X/data/misc/wifi/hostapd.conf" "$X/data/misc/wifi/hostapd.conf.keep"; : > "$F/fw/a2.log"; bootnow > "$WS/mode"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"
has "no projection network and no stock settings: refused" "no projection network and no stock hotspot settings" "$(verb ap2 up || true)"
check "... proptx left off (ap2 keeps it off for the boot: turned on again, the driver may refuse the next off)" 0 "$(cat "$F/fw/proptx")"
check "... no hostapd started" "" "$(grep '^hostapd' "$F/fw/a2.log" || true)"
mv "$X/data/misc/wifi/hostapd.conf.keep" "$X/data/misc/wifi/hostapd.conf"
printf 'ssid=Kia_Ab3d\nkey=k\\ey$HOME12\nband=5\nchannel=149\nsource=connectivity\n' > "$F/fw/projconf"
# the driver refusing proptx 0 while it's on (the first start of a boot)
echo 1 > "$F/fw/proptx"; : > "$F/fw/dhd.fail"; : > "$F/fw/a2.log"
has "proptx can't be turned off: refused (the handshake would fail)" "the driver's proptx isn't off" "$(verb ap2 up || true)"
check "... nothing added" "" "$(grep 'iface add' "$F/fw/a2.log" || true)"
rm -f "$F/fw/dhd.fail" "$A2/active"
# a stop and start within ap2 (seen on a US EV6: the driver refused the second proptx 0 with EINVAL, and ap2 fell
# back to the car's own hotspot): proptx stays off at the stop, so the start doesn't ask the driver again
: > "$X/data/hmgapi/settings/allow/wifi_ap2"; verb ap2 up >/dev/null; verb ap2 down >/dev/null
check "a stop within ap2: proptx stays off" 0 "$(cat "$F/fw/proptx")"
: > "$F/fw/dhd.fail"; : > "$F/fw/a2.log"; out=$(verb ap2 up || true)
has "... the start after it: up, though the driver would refuse proptx again" "up: tether on" "$out"
check "... the driver not asked" "" "$(grep 'dhd set proptx' "$F/fw/a2.log" || true)"
rm -f "$F/fw/dhd.fail"; verb ap2 down >/dev/null; rm -f "$A2/active"
# ... and leaving ap2 (its switch off: the car's own hotspot next): proptx back as it was before ap2
verb ap2 up >/dev/null; rm -f "$X/data/hmgapi/settings/allow/wifi_ap2"; verb ap2 down >/dev/null
check "ap2 switched off, then its stop: proptx back as it was" 1 "$(cat "$F/fw/proptx")"
rm -f "$A2/active"
# the second hotspot's interface is "tether" (CarPlay's own code takes a link on any other name than wlan0 or tether for
# a wired one); a driver that won't make an interface by that name: wlan1 for the rest of the boot, everything on it
: > "$X/data/hmgapi/settings/allow/wifi_ap2"; rm -rf "$X/sys/class/net/tether" "$X/sys/class/net/wlan1"
: > "$F/fw/iface.refuse.tether"; : > "$F/fw/a2.log"; out=$(verb ap2 up)
has "tether refused by the driver: up on wlan1" "up: wlan1 on" "$out"
has "... said" "ap2: the driver didn't make tether (wifi iface add: error -22 (EINVAL)): the hotspot is on wlan1 this boot" "$out"
check "... tried tether first, then wlan1" "iface add wlan0 tether|iface add wlan0 wlan1" "$(grep '^iface add' "$F/fw/a2.log" | paste -sd'|' -)"
check "... the name kept for the boot" "$(bootnow) wlan1" "$(cat "$A2/iface")"
has "... and published" '"iface": "wlan1"' "$(cat "$X/data/hmgapi/public/ap2.json")"
check "... hostapd on it" "interface=wlan1" "$(grep '^interface=' "$F/fw/hostapd.conf.seen")"
out=$(verb ap2 status)
has "... another process (the keeper's next pass, a status) finds it on wlan1" "| hotspot on wlan1 " "$out"
verb ap2 down >/dev/null
check "... the stop takes wlan1 down (not tether)" "iface del wlan1" "$(grep '^iface del' "$F/fw/a2.log" | tail -1)"
rm -f "$F/fw/iface.refuse.tether"; rm -rf "$X/sys/class/net/wlan1"
bk0=$(bootnow); echo boot-tether > "$X/proc/sys/kernel/random/boot_id"; : > "$F/fw/a2.log"; out=$(verb ap2 up)
has "a new boot: tether again" "up: tether on" "$out"
check "... recorded" "boot-tether tether" "$(cat "$A2/iface")"
verb ap2 down >/dev/null; echo "$bk0" > "$X/proc/sys/kernel/random/boot_id"; rm -f "$A2/active"; rm -f "$X/data/hmgapi/settings/allow/wifi_ap2"
: > "$F/fw/client"; echo running > "$F/fw/props/init.svc.wpa_supplicant"   # (that boot's stop handed back as without ap2: the client on again for what follows)
# client5: a good 5 GHz side (strong, not DFS) picked, in memory only; client24 puts the network's own limit back
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2437\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:02\t5500\t-50\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:03\t5180\t-75\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:04\t5745\t-62\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:05\t5765\t-40\t[WPA2-PSK-CCMP][ESS]\tOther\n' > "$F/fw/scan5"
: > "$F/fw/wpa.cmds"; rm -f "$F/fw/ping.fail" "$F/fw/netfreq" "$A2/freqlist.orig"
has "client5: the strong non-radar 5 GHz side (DFS and weak ones skipped, other networks too)" "on 5 GHz: 5745 MHz (-62 dBm)" "$(verb client5)"
check "... limited in memory to its non-radar 5 GHz channels (the router may change channel)" "5180 5200 5220 5240 5745 5765 5785 5805 5825" "$(cat "$F/fw/freqlist")"
check "... the network's own limit kept first (none: FAIL)" "0 FAIL" "$(cat "$A2/freqlist.orig")"
check "... never RECONFIGURE or SAVE_CONFIG" "" "$(grep -E 'RECONFIGURE|SAVE_CONFIG' "$F/fw/wpa.cmds" || true)"
check "client5 again on 5 GHz: nothing to do" "already on 5 GHz (5745 MHz)" "$(verb client5)"
sedi 's/^freq=.*/freq=5500/' "$F/fw/wpa.status"
has "client5 on a radar channel (100): moved off it, not \"already on 5 GHz\"" "on 5 GHz: 5745 MHz" "$(verb client5)"
sedi 's/^freq=.*/freq=5745/' "$F/fw/wpa.status"
has "client24: no limit before: cleared (an empty list)" "both bands again: COMPLETED 2437 MHz" "$(verb client24)"
check "... SET_NETWORK freq_list \"\"" '""' "$(cat "$F/fw/freqlist")"
check "... the kept limit gone" no "$([ -f "$A2/freqlist.orig" ] && echo yes || echo no)"
echo "2412 2437 5745" > "$F/fw/netfreq"; verb client5 >/dev/null
verb client24 >/dev/null
check "client24: the network's own limit put back exactly" "2412 2437 5745" "$(cat "$F/fw/freqlist")"
rm -f "$F/fw/netfreq"; verb client5 >/dev/null; : > "$F/fw/emptyfail"
verb client24 >/dev/null
has "client24: an empty list refused: every channel instead" "2412 2417" "$(cat "$F/fw/freqlist")"
rm -f "$F/fw/emptyfail"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2437\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:02\t5500\t-50\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:03\t5180\t-75\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
: > "$F/fw/wpa.cmds"
has "client5: only a radar channel and a weak one: refused" "no 5 GHz side of the network strong enough" "$(verb client5 || true)"
check "... no band limit set" "" "$(grep 'SET_NETWORK' "$F/fw/wpa.cmds" || true)"
printf 'bssid / frequency / signal level / flags / ssid\naa:04\t5745\t-62\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"; : > "$F/fw/ping.fail"
has "client5: joined but the gateway doesn't answer: back to both bands" "5 GHz didn't work" "$(verb client5 || true)"
check "... the limit taken off again" '""' "$(cat "$F/fw/freqlist")"
# ---- ap2 mode (hmgapid allow wifi_ap2 on): automatic, for HMG-API's Wi-Fi hooks and the mods that ask
AL=$X/data/hmgapi/settings/allow; mkdir -p "$AL"; : > "$AL/wifi_ap2"; PUB2=$X/data/hmgapi/public/ap2.json; bootnow > "$A2/hooks"
cp "$X/data/hmgapi/state/wifi.txt" "$X/data/hmgapi/state/wifi.txt.ap2keep"; echo home > "$X/data/hmgapi/state/wifi.txt"   # no mod asks yet
: > "$F/fw/model_disc"; rm -f "$F/fw/scan5" "$F/fw/freqlist" "$F/fw/ping.fail" "$A2/freqlist.orig" "$A2/failed" "$A2/failed.t" "$A2/nosearch" "$A2/paused"
printf 'ssid=Kia_Ab3d\nkey=projkey12345\nband=5\nchannel=149\nsource=connectivity\n' > "$F/fw/projconf"
printf 'bssid=aa:aa\nfreq=2437\nssid=Willows\nid=0\nwpa_state=COMPLETED\n' > "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"; bootnow > "$WS/mode"; echo 1 > "$F/fw/proptx"
park; wk >/dev/null
check "ap2 mode: published for the Wi-Fi hooks (on, this boot, the hotspot off, its start count)" "{\"mode\": \"on\", \"boot\": \"$(bootnow)\", \"state\": 11, \"iface\": \"tether\", \"channel\": 0, \"gen\": $(cat "$A2/gen"), \"apmode\": 2, \"ready\": true}" "$(cat "$PUB2")"
check "... readable by system_server and the apps (644)" 644 "$(perm "$PUB2")"
# a projection start with home Wi-Fi on 2.4 GHz: moved to its 5 GHz side, the hotspot there
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2437\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:04\t5745\t-62\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
echo "chanspec 0xd897 channel 149 width 40 band 5" > "$F/fw/chanspec"; : > "$F/fw/wpa.cmds"
out=$(verb ap2 up projection)
has "projection on 2.4 GHz home Wi-Fi: moved to its 5 GHz side" "projection: home Wi-Fi moved to 5 GHz for the hotspot" "$out"
has "... the hotspot on the client's new channel" "up: tether on the car's client's channel, channel 149 (40 MHz)" "$out"
check "... published: on (13) on channel 149" "\"state\": 13, \"iface\": \"tether\", \"channel\": 149" "$(sed 's/.*"boot": "[^"]*", //;s/, "gen".*//' "$PUB2")"
g0=$(sed 's/.*"gen": \([0-9]*\).*/\1/' "$PUB2")
check "... a start counted" "$(cat "$A2/gen")" "$g0"
verb ap2 up projection >/dev/null
check "ap2 up while up: not a start (no count, no starting step for the apps)" "$g0" "$(sed 's/.*"gen": \([0-9]*\).*/\1/' "$PUB2")"
out=$(verb ap2 down)
check "projection over: home Wi-Fi's band limit taken off again" '""' "$(cat "$F/fw/freqlist")"
check "... published: off (11)" "11" "$(sed 's/.*"state": \([0-9]*\).*/\1/' "$PUB2")"
# no usable 5 GHz side, while driving: home Wi-Fi paused, the hotspot on its own 5 GHz channel, back afterwards
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
sedi 's/^freq=.*/freq=2437/' "$F/fw/wpa.status"; rm -f "$F/fw/freqlist"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2437\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:02\t5500\t-50\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
: > "$F/fw/wpa.cmds"; out=$(verb ap2 up projection)
has "no usable 5 GHz side (only a radar channel): home Wi-Fi paused" "projection: home Wi-Fi paused (no usable 5 GHz side: no 5 GHz side of the network strong enough" "$out"
has "... the hotspot on its own channel" "its own channel (home Wi-Fi isn't joined), channel 36 (40 MHz)" "$out"
check "... paused" "$(bootnow)" "$(cat "$A2/paused" 2>/dev/null)"
: > "$F/fw/wpa.cmds"; verb ap2 down >/dev/null
check "projection over: home Wi-Fi joins again" RECONNECT "$(grep -x RECONNECT "$F/fw/wpa.cmds")"
check "... no longer paused" no "$([ -f "$A2/paused" ] && echo yes || echo no)"
park
# parked on a home network with no usable 5 GHz side: never paused, the hotspot shares its 2.4 GHz channel, and stays
sedi 's/^freq=.*/freq=2437/;s/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2437\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
bootnow > "$WS/mode"; park; : > "$F/fw/wpa.cmds"; out=$(verb ap2 up projection)
has "parked, no 5 GHz side: home Wi-Fi stays, the hotspot on its channel" "parked, so home Wi-Fi stays and the hotspot shares its channel" "$out"
has "... on channel 6" "channel 6 (20 MHz)" "$out"
check "... not paused" "no " "$([ -f "$A2/paused" ] && echo yes || echo no) $(grep -x DISCONNECT "$F/fw/wpa.cmds" || true)"
g0=$(cat "$A2/gen"); wk >/dev/null; wk >/dev/null; wk >/dev/null
check "... three checks later: not restarted (no pause lifted, nothing to follow)" "$g0" "$(cat "$A2/gen")"
# ... then driving away: back to 5 GHz for the drive, once
pk=$(cat "$F/fw/veh.gear.park"); caron; echo 0 > "$F/fw/veh.gear.park"; out=$(wk)
has "driving away from a 2.4 GHz home: the projection hotspot back to 5 GHz" "driving: the projection hotspot back to 5 GHz (it was on channel 6" "$out"
check "... on 36 for the drive" 36 "$(cat "$F/fw/hapd.ch")"
g1=$(cat "$A2/gen"); wk >/dev/null; wk >/dev/null
check "... once: not moved again" "$g1" "$(cat "$A2/gen")"
echo "$pk" > "$F/fw/veh.gear.park"; park; verb ap2 down >/dev/null; rm -f "$A2/paused" "$A2/bandmove"
# a run of failed rebuilds ends at a good one: three apart, each recovered, never the fall back
bootnow > "$WS/mode"; verb ap2 up projection >/dev/null; echo "$(bootnow) 2" > "$A2/failn"
kill "$(cat "$A2/hostapd.pid")" 2>/dev/null; sleep 0.3; rm -f "$A2/heal.t"
has "a rebuild that works after failures" "needs rebuilding" "$(wk)"
check "... the run of failures over (no fall back three recoveries later)" "no no" "$([ -f "$A2/failn" ] && echo yes || echo no) $([ -f "$A2/fallback" ] && echo yes || echo no)"
verb ap2 down >/dev/null
# the owner's own hotspot failing to start doesn't put projection in the fall back
rm -f "$F/fw/plainconf" "$A2/failn"; for i in 1 2 3; do verb ap2 up plain >/dev/null || true; done
check "the owner's own failing 3 times: projection not fallen back" no "$([ -f "$A2/fallback" ] && echo yes || echo no)"
# parked on a radar channel with no other 5 GHz side: paused (it can't be shared), and parking doesn't undo that
sedi 's/^freq=.*/freq=5500/;s/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; echo "chanspec 0xd064 channel 100 width 20 band 5" > "$F/fw/chanspec"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t5500\t-50\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
park; : > "$F/fw/wpa.cmds"; out=$(verb ap2 up projection)
has "parked on a radar channel, no other 5 GHz side: home Wi-Fi paused" "projection: home Wi-Fi paused" "$out"
hasnt "... the hotspot not on the radar channel" "channel 100 (" "$out"
wk >/dev/null; wk >/dev/null
check "... parked checks later: still paused (no restart loop)" yes "$([ -f "$A2/paused" ] && echo yes || echo no)"
wk >/dev/null
check "... wifi.json says paused, not searching" paused "$(sed 's/.*"state": "\([a-z]*\)".*/\1/' "$X/data/hmgapi/public/wifi.json")"
# ... then a drive and a park somewhere else, the projection hotspot still up: not paused there
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"; wk >/dev/null
check "... driving: not searching until parked" yes "$([ -f "$A2/nosearch" ] && echo yes || echo no)"
sedi 's/^freq=.*/freq=2437/;s/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
park; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "... parked at the next stop after a drive: home Wi-Fi joins again (the radar pause was for the last stop)" "RECONNECT no" "$(grep -x RECONNECT "$F/fw/wpa.cmds" | head -1) $([ -f "$A2/paused" ] && echo yes || echo no)"
verb ap2 down >/dev/null
check "... projection over: no longer paused" no "$([ -f "$A2/paused" ] && echo yes || echo no)"
# parked on a radar channel, the network's 2.4 GHz side in the scan: home Wi-Fi there, the hotspot shares it (not paused)
sedi 's/^freq=.*/freq=5500/;s/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; echo "chanspec 0xd064 channel 100 width 20 band 5" > "$F/fw/chanspec"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t5500\t-50\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:02\t2462\t-66\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:03\t2437\t-45\t[WPA2-PSK-CCMP][ESS]\tOther\n' > "$F/fw/scan5"
park; rm -f "$F/fw/freqlist"; : > "$F/fw/wpa.cmds"; out=$(verb ap2 up projection)
has "parked on a radar channel with a 2.4 GHz side: home Wi-Fi moved there" "home Wi-Fi on its 2.4 GHz side (on 2.4 GHz: 2462 MHz" "$out"
hasnt "... not paused" "home Wi-Fi paused" "$out"
check "... limited to channels 1-11 (allowed in every region)" "2412 2417 2422 2427 2432 2437 2442 2447 2452 2457 2462" "$(cat "$F/fw/freqlist")"
check "... the hotspot on home Wi-Fi's 2.4 GHz channel" 11 "$(cat "$F/fw/hapd.ch")"
wk >/dev/null; wk >/dev/null
check "... checks later: not paused, not moved" "no 11" "$([ -f "$A2/paused" ] && echo yes || echo no) $(cat "$F/fw/hapd.ch")"
check "... wifi.json not paused" yes "$(grep -q '"paused"' "$X/data/hmgapi/public/wifi.json" && echo no || echo yes)"
verb ap2 down >/dev/null
check "... projection over: the band limit lifted" '""' "$(cat "$F/fw/freqlist")"
# home Wi-Fi onto a radar channel later (a router's move): the projection hotspot doesn't follow it there
sedi 's/^freq=.*/freq=2437/' "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t5500\t-50\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
verb ap2 up projection >/dev/null; c0=$(cat "$F/fw/hapd.ch")
sedi 's/^freq=.*/freq=5500/' "$F/fw/wpa.status"; echo "chanspec 0xd064 channel 100 width 20 band 5" > "$F/fw/chanspec"; wk >/dev/null
check "home Wi-Fi moved onto a radar channel: the hotspot not on 100" yes "$([ "$(cat "$F/fw/hapd.ch")" != 100 ] && echo yes || echo no)"
check "... home Wi-Fi paused instead (no 2.4 GHz side)" yes "$([ -f "$A2/paused" ] && echo yes || echo no)"
verb ap2 down >/dev/null
sedi 's/^freq=.*/freq=2437/' "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
# a hand-started ap2 up (a channel given) keeps home Wi-Fi where it is
: > "$F/fw/wpa.cmds"; out=$(verb ap2 up 6 20)
hasnt "a hand-started ap2 up: home Wi-Fi left as it is" "projection:" "$out"
check "... no band change, no pause" "" "$(grep -E 'SET_NETWORK|DISCONNECT' "$F/fw/wpa.cmds" || true)"
echo "chanspec 0x1806 channel 6 width 40 band 2.4" > "$F/fw/chanspec"; park
hasnt "2.4 GHz at 40 MHz: the hotspot there stays (always 20 MHz on 2.4 GHz)" "follows" "$(wk)"
check "... its width 20" 20 "$(cat "$A2/width")"
echo "chanspec 0x100b channel 11 width 20 band 2.4" > "$F/fw/chanspec"
has "... (the check runs: a move to channel 11 is followed)" "home Wi-Fi moved to channel 11" "$(wk)"
echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
verb ap2 down >/dev/null
# the client moves: the hotspot follows (a phone on it drops for a moment)
sedi 's/^freq=.*/freq=5745/' "$F/fw/wpa.status"; echo "chanspec 0xd897 channel 149 width 40 band 5" > "$F/fw/chanspec"; bootnow > "$WS/mode"
verb ap2 up projection >/dev/null
sedi 's/^freq=.*/freq=5180/' "$F/fw/wpa.status"; echo "chanspec 0xd826 channel 36 width 40 band 5" > "$F/fw/chanspec"; park; cp "$A2/gen" "$A2/gen.before"
out=$(wk)
has "the client moved to channel 36: the hotspot follows" "home Wi-Fi moved to channel 36: the projection hotspot follows from channel 149 (1 phone(s) drop for a moment)" "$out"
check "... hostapd on 36 now" "channel=36" "$(grep '^channel=' "$F/fw/hostapd.conf.seen")"
check "... published on 36" "36" "$(sed 's/.*"channel": \([0-9]*\).*/\1/' "$PUB2")"
check "... counted as a start (the apps are told of the restart)" "$(($(cat "$A2/gen.before") + 1))" "$(sed 's/.*"gen": \([0-9]*\).*/\1/' "$PUB2")"
hasnt "the next check: nothing moves" "follows" "$(wk)"
check "... the width it was started with kept" 40 "$(cat "$A2/width")"
echo "chanspec 0xe02a channel 36 width 80 band 5" > "$F/fw/chanspec"
has "home Wi-Fi widens to 80 MHz on the same channel: the hotspot follows" "home Wi-Fi went to 80 MHz on channel 36: the projection hotspot follows from 40 MHz (1 phone(s) drop for a moment)" "$(wk)"
check "... hostapd on 36 at 80 MHz now" "channel=36|ieee80211ac=1|vht_oper_chwidth=1|vht_oper_centr_freq_seg0_idx=42" "$(grep -E '^(channel|ieee80211ac|vht_oper_chwidth|vht_oper_centr_freq_seg0_idx)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
check "... its width kept" 80 "$(cat "$A2/width")"
hasnt "... the next check: nothing moves" "follows" "$(wk)"
echo "chanspec 0x1824 channel 36 width 20 band 5" > "$F/fw/chanspec"
has "down to 20 MHz: follows" "home Wi-Fi went to 20 MHz on channel 36: the projection hotspot follows from 80 MHz" "$(wk)"
check "... hostapd at 20 MHz" "channel=36|ht_capab=[SHORT-GI-20]" "$(grep -E '^(channel|ht_capab|ieee80211ac)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
echo "chanspec 0xd826 channel 36 width 40 band 5" > "$F/fw/chanspec"; rm -f "$A2/width"
hasnt "no width kept (an older keeper's start): the channel only" "follows" "$(wk)"
echo "chanspec 0xd826 channel 36 band 5" > "$F/fw/chanspec"; echo 20 > "$A2/width"
hasnt "no width in the chanspec: the channel only" "follows" "$(wk)"
echo "chanspec 0xd826 channel 36 width 40 band 5" > "$F/fw/chanspec"; echo 40 > "$A2/width"
# the Wi-Fi driver reloaded anyway (an ACC change can do it): tether gone, proptx back to 1: rebuilt
pubst() { sed 's/.*"state": \([0-9]*\).*"gen": \([0-9]*\).*/\2 \1/' "$PUB2"; }
g1=$(cat "$A2/gen"); hp=$(cat "$A2/hostapd.pid"); rm -f "$A2/heal.t"
rm -rf "$X/sys/class/net/tether"; echo 1 > "$F/fw/proptx"; : > "$F/fw/a2.log"
out=$(wk)
has "the driver reloaded (tether gone): said" "the hotspot on tether needs rebuilding: tether is gone (the Wi-Fi driver reloaded?)" "$out"
has "... rebuilt" "the hotspot on tether rebuilt: up: tether" "$out"
check "... tether back, with its MAC; proptx 0; a new hostapd" "yes 02:90:4c:91:22:33 0 yes" "$([ -d "$X/sys/class/net/tether" ] && echo yes) $(cat "$X/sys/class/net/tether/address") $(cat "$F/fw/proptx") $([ "$(cat "$A2/hostapd.pid")" != "$hp" ] && kill -0 "$(cat "$A2/hostapd.pid")" && echo yes)"
check "... in order: proptx off, tether added, hostapd, DHCP" "dhd set proptx 0|iface add wlan0 tether|hostapd|dnsmasq" "$(grep -o -E '^(dhd set proptx 0|iface add wlan0 tether|hostapd|dnsmasq)' "$F/fw/a2.log" | paste -sd'|' -)"
check "... the apps told of a new start, on again" "$((g1 + 1)) 13" "$(pubst)"
hasnt "... the next check: nothing more" "rebuild" "$(wk)"
echo 1 > "$F/fw/proptx"
hasnt "proptx back to 1 again within the minute: not again yet (once a minute at most)" "rebuild" "$(wk)"
rm -f "$A2/heal.t"
has "... a minute on: rebuilt" "needs rebuilding: the driver's proptx is back to 1" "$(wk)"
check "... proptx 0 again" 0 "$(cat "$F/fw/proptx")"
kill "$(cat "$A2/hostapd.pid")"; sleep 0.3; rm -f "$A2/heal.t"
has "hostapd gone: rebuilt" "needs rebuilding: hostapd isn't running" "$(wk)"
rm -f "$A2/heal.t"; echo 1 > "$F/fw/proptx"; sleep 30 & holder=$!; mkdir "$A2/lock"; echo $holder > "$A2/lock/pid"   # a live holder
hasnt "another ap2 change running (its lock, a live holder): left to it" "rebuild" "$(wk)"
check "... the keeper's start doesn't take a live holder's lock" "$holder" "$(cat "$A2/lock/pid" 2>/dev/null)"
kill $holder; wait $holder 2>/dev/null || true
has "the holder gone (killed halfway): its lock taken over, rebuilt" "needs rebuilding" "$(rm -f "$A2/heal.t"; wk)"
check "... and let go" no "$([ -d "$A2/lock" ] && echo yes || echo no)"
mkdir "$A2/lock"; rm -f "$A2/heal.t"; echo 1 > "$F/fw/proptx"
has "a lock with no pid (an older keeper's): taken over after a few tries" "already up" "$(verb ap2 up)"
check "... and let go" no "$([ -d "$A2/lock" ] && echo yes || echo no)"
rm -f "$A2/heal.t"; wk >/dev/null
# the keeper's tick while another ap2 change runs: its states stand (no 11 or 14 in the middle of a start)
sleep 30 & holder=$!; mkdir "$A2/lock"; echo $holder > "$A2/lock/pid"
kill "$(cat "$A2/hostapd.pid")"; sleep 0.3; before=$(cat "$PUB2")
wk >/dev/null
check "another ap2 change running: the tick doesn't publish over it" "$before" "$(cat "$PUB2")"
kill $holder; wait $holder 2>/dev/null || true; rm -f "$A2/heal.t"; wk >/dev/null
# a stop wins over a start that's running: the start gives way before hostapd (and before DHCP)
sleep 30 & stopper=$!; echo $stopper > "$A2/downwanted"
check "a stop waiting: a new start isn't begun" "a stop is waiting: not started" "$(verb ap2 up projection)"
rm -rf "$X/sys/class/net/tether"; rm -f "$A2/heal.t"
has "... a rebuild in the middle gives way to it too" "a stop came in: the hotspot on tether stays off" "$(wk)"
check "... nothing left up" "no 11" "$([ -f "$A2/active" ] && echo yes || echo no) $(sed 's/.*"state": \([0-9]*\).*/\1/' "$PUB2")"
kill $stopper; wait $stopper 2>/dev/null || true
check "a stop's flag from a dead stop: no longer in the way" "up" "$(verb ap2 up projection | grep -o '^up' )"
rm -f "$A2/downwanted"
# tether's MAC: never one another interface has (p2p0 has wlan0's locally administered one)
verb ap2 down >/dev/null; rm -rf "$X/sys/class/net/tether" "$X/sys/class/net/p2p0"; mkdir -p "$X/sys/class/net/p2p0"; echo 02:90:4c:91:22:33 > "$X/sys/class/net/p2p0/address"
verb ap2 up projection >/dev/null
check "tether's MAC differs from p2p0's (another byte flipped)" 02:90:4c:11:a2:33 "$(cat "$X/sys/class/net/tether/address")"
verb ap2 down >/dev/null; rm -rf "$X/sys/class/net/p2p0" "$X/sys/class/net/tether"
# the car's client that doesn't come on: said, not started without it
echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; rm -f "$F/fw/client"; : > "$F/fw/client.fail"
has "the client doesn't come on: refused (tether needs it)" "the car's client didn't come on" "$(verb ap2 up projection || true)"
rm -f "$F/fw/client.fail"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"
# hostapd can't reach a config under /data/hmgapi (root-only folders; it drops to the wifi user)
mkdir -p "$WS/ap2"; cp "$X/data/misc/wifi/hmgapi-ap2/hostapd.conf" "$WS/ap2/hostapd.conf.old"; : > "$F/fw/a2.log"
HMGAPI_TEST_ROOT=$X FW=$F/fw "$F/bin/hostapd" "$WS/ap2/hostapd.conf.old" >/dev/null 2>&1 || true
has "hostapd's stand-in: a config under /data/hmgapi is out of the wifi user's reach" "isn't reachable for the wifi user" "$(cat "$F/fw/a2.log")"
rm -f "$WS/ap2/hostapd.conf.old"
verb ap2 up projection >/dev/null
verb ap2 down >/dev/null
# the stock whitelist firewall: tether's rules go in with ap2 up, before hostapd starts, and out with ap2 down
NS=$X/data/hmgapi/state/net.sh NL=$X/data/hmgapi/logs/hmgapi/net.log
cp "$D/state/net.sh" "$NS"; mkdir -p "${NL%/*}"; : > "$NL"
wl=; ipt -S WLIST_IN >/dev/null 2>&1 || { ipt -N WLIST_IN; wl=1; }
mv "$F/bin/hostapd" "$F/bin/hostapd.real"
printf '#!/bin/bash\n[ -s "$FW/4/filter/HMGAPI_A2IN" ] && echo "tether rules before hostapd" >> "$FW/a2.log"\nexec "$FW/../bin/hostapd.real" "$@"\n' > "$F/bin/hostapd"; chmod +x "$F/bin/hostapd"
export HMGAPI_TEST_SH=$UNIT_SH
bootnow > "$WS/mode"; : > "$F/fw/a2.log"
has "stock firewall: ap2 up" "up: tether" "$(verb ap2 up projection)"
check "... tether's rules in before hostapd started" "tether rules before hostapd" "$(grep 'before hostapd' "$F/fw/a2.log")"
check "... all of them" 35 "$(grep -c . "$F/fw/4/filter/HMGAPI_A2IN")"
has "... on its subnet" "-i tether -s $(cat "$A2/subnet").0/24 -p tcp --dport 7000 -j ACCEPT" "$(cat "$F/fw/4/filter/HMGAPI_A2IN")"
check "... jumped to once" 1 "$(grep -c -x -- '-j HMGAPI_A2IN' "$F/fw/4/filter/INPUT")"
has "... the network keeper's pass in its own log" "tether's own (the projection hotspot" "$(cat "$NL")"
nkeep() { HMGAPI_PROCSYS=$X/proc/sys PATH=$F/bin:$PATH $UNIT_SH "$NS" once 2>&1; }
: > "$F/fw/order.log"
check "the keeper's next pass right after: nothing to do" "" "$(nkeep)"
check "... nothing added or taken out" "" "$(grep -E ' (-A|-I|-D|-F|-X) ' "$F/fw/order.log" || true)"
check "... still one jump, every rule once" "1 35" "$(grep -c -x -- '-j HMGAPI_A2IN' "$F/fw/4/filter/INPUT") $(grep -c . "$F/fw/4/filter/HMGAPI_A2IN")"
check "... no lock left" no "$([ -d "$X/data/hmgapi/state/.net.lock" ] && echo yes || echo no)"
verb ap2 down >/dev/null
check "ap2 down: tether's rules out" "no 0" "$([ -f "$F/fw/4/filter/HMGAPI_A2IN" ] && echo yes || echo no) $(grep -c -x -- '-j HMGAPI_A2IN' "$F/fw/4/filter/INPUT")"
check "... and out of IPv4 OUTPUT" 0 "$(grep -c -x -- '-j HMGAPI_A2OUT' "$F/fw/4/filter/OUTPUT" 2>/dev/null)"
: > "$F/fw/order.log"
check "... the next pass: nothing to do" "" "$(nkeep)$(grep -E ' (-A|-I|-D|-F|-X) ' "$F/fw/order.log" || true)"
for v in 4 6; do [ -f "$F/fw/$v/filter/WLIST_IN" ] && mv "$F/fw/$v/filter/WLIST_IN" "$F/fw/$v/WLIST_IN.aside"; done
check "no stock firewall: ap2 up leaves it to the keeper's next pass" "" "$(verb ap2 up projection >/dev/null; [ -f "$F/fw/4/filter/HMGAPI_A2IN" ] && echo in || true)"
verb ap2 down >/dev/null
for v in 4 6; do [ -f "$F/fw/$v/WLIST_IN.aside" ] && mv "$F/fw/$v/WLIST_IN.aside" "$F/fw/$v/filter/WLIST_IN"; done
[ -n "$wl" ] && ipt -X WLIST_IN
mv "$F/bin/hostapd.real" "$F/bin/hostapd"; rm -f "$NS" "$X/data/hmgapi/state/net.applied"; unset HMGAPI_TEST_SH
# driving: home Wi-Fi may stay up; once it's lost, no searching until parked
bootnow > "$WS/mode"; sedi 's/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; caron; : > "$F/fw/wpa.cmds"; : > "$F/fw/apps.log"
out=$(wk)
hasnt "ap2 mode, the car on: home Wi-Fi stays up" "back to the car's Wi-Fi" "$out"
check "... still HMG-API's client" "$(bootnow)" "$(cat "$WS/mode")"
sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"; : > "$F/fw/wpa.cmds"
has "driving, home Wi-Fi lost: no searching until parked" "home Wi-Fi lost with the car on: not searching until the car parks (or Connect now, in P)" "$(wk)"
check "... disconnected once" DISCONNECT "$(grep -x DISCONNECT "$F/fw/wpa.cmds")"
: > "$F/fw/wpa.cmds"; wk >/dev/null
check "... not again at the next check" "" "$(grep -x DISCONNECT "$F/fw/wpa.cmds" || true)"
park; : > "$F/fw/wpa.cmds"
has "parked: searching again" "parked: home Wi-Fi searching again" "$(wk)"
check "... reconnected" RECONNECT "$(grep -x RECONNECT "$F/fw/wpa.cmds" | head -1)"
# in P with the car on (not "parked": the driver hasn't left), home Wi-Fi lost: nosearch, as on the road. Connect now
# is the owner asking for home Wi-Fi there: it counts as parked (seen on a US EV6: it searched, then stopped "while driving")
caron; echo 1 > "$F/fw/veh.gear.park"; sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "in P, the car on, home Wi-Fi lost: not searching" yes "$([ -f "$A2/nosearch" ] && echo yes || echo no)"
has "Connect now in ap2 mode: projection said to stay on" "wireless CarPlay and Android Auto stay on, sharing home Wi-Fi's channel: a phone may drop for a moment, on 2.4 GHz once more when you shift out of P" "$(verb now 5)"
: > "$F/fw/wpa.cmds"
has "... the next check: the car-on marks gone, searching again" "Connect now: home Wi-Fi searching again" "$(wk)"
check "... nosearch gone, reconnected" "no RECONNECT" "$([ -f "$A2/nosearch" ] && echo yes || echo no) $(grep -x RECONNECT "$F/fw/wpa.cmds" | head -1)"
: > "$F/fw/wpa.cmds"; out=$(wk)
hasnt "... still not joined during Connect now: no nosearch (it isn't a drive)" "not searching until the car parks" "$out"
check "... searching, not disconnected" "no " "$([ -f "$A2/nosearch" ] && echo yes || echo no) $(grep -x DISCONNECT "$F/fw/wpa.cmds" || true)"
check "... wifi.json says searching" searching "$(sed 's/.*"state": "\([a-z]*\)".*/\1/' "$X/data/hmgapi/public/wifi.json")"
# ... a projection start then, on a 2.4 GHz home with no 5 GHz side: shared, as parked, not paused as on the road
sedi 's/^freq=.*/freq=2437/;s/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2437\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
verb ap2 down >/dev/null; : > "$F/fw/wpa.cmds"; out=$(verb ap2 up projection)
has "... Connect now, projection on 2.4 GHz: home Wi-Fi stays, the hotspot shares its channel" "parked, so home Wi-Fi stays and the hotspot shares its channel" "$out"
check "... not paused" "no " "$([ -f "$A2/paused" ] && echo yes || echo no) $(grep -x DISCONNECT "$F/fw/wpa.cmds" || true)"
# ... out of P: Connect now over (it counted as parked), then the drive's rules: back to 5 GHz for the drive, once
echo 0 > "$F/fw/veh.gear.park"; out=$(wk)
has "... out of P: Connect now over" "Connect now over: out of P" "$out"
check "... the request gone" no "$([ -f "$X/data/hmgapi/wifi/manual" ] && echo yes || echo no)"
has "... and the hotspot back to 5 GHz for the drive" "driving: the projection hotspot back to 5 GHz (it was on channel 6" "$out$(wk)"
echo 1 > "$F/fw/veh.gear.park"; verb ap2 down >/dev/null; rm -f "$A2/paused" "$A2/bandmove" "$A2/nosearch"; park
# tcc897x: its hostapd has no apple_device_ie (projection-config says ie_via=driver): Apple's element goes on
# through the driver once hostapd is up, never into hostapd's config (it would refuse the whole file)
verb ap2 down >/dev/null; cp "$F/fw/projconf" "$F/fw/projconf.a"
printf 'ssid=Kia_Ab3d\nkey=k\\ey$HOME12\nband=5\nchannel=149\nsource=connectivity\nie=00000200aa\nie_via=driver\n' > "$F/fw/projconf"
: > "$F/fw/a2.log"
out=$(verb ap2 up)
has "tcc897x: up, Apple's element through the driver (said, its size only)" "Apple's element (5 bytes) on tether: beacon ok, probe response ok, association response ok" "$out"
hasnt "... the element itself never in the answer" "00000200aa" "$out"
check "... not in hostapd's config" "" "$(grep '^apple_device_ie=' "$F/fw/hostapd.conf.seen" || true)"
check "... after hostapd, before DHCP" yes "$([ "$(at2 '^hostapd')" -lt "$(at2 'wifi ie add tether')" ] && [ "$(at2 'wifi ie add tether')" -lt "$(at2 '^dnsmasq')" ] && echo yes || echo no)"
: > "$F/fw/a2.log"; verb ap2 down >/dev/null
check "... ap2 down: taken off, off the record" "wifi ie del tether|none" "$(grep -o 'wifi ie del tether' "$F/fw/a2.log")|$(cat "$A2/ie.sent" 2>/dev/null || echo none)"
cp "$F/fw/projconf.a" "$F/fw/projconf"
printf 'tether 00000200aa' > "$A2/ie.sent"   # one left by a start that was cut off
: > "$F/fw/a2.log"; verb ap2 up >/dev/null
check "tcc803x (no ie_via=driver): in hostapd's config as before, none added through the driver" "1|0" "$(grep -c '^apple_device_ie=' "$F/fw/hostapd.conf.seen")|$(grep -c 'wifi ie add' "$F/fw/a2.log")"
check "... one left from before taken off before hostapd starts" yes "$([ -n "$(at2 'wifi ie del tether')" ] && [ "$(at2 'wifi ie del tether')" -lt "$(at2 '^hostapd')" ] && echo yes || echo no)"
verb ap2 down >/dev/null
# the owner's own hotspot (Settings, Enable Hotspot) in ap2 mode: on tether too, with its own name and key
printf 'home\n' > "$X/data/hmgapi/state/wifi.txt"
sedi 's/^wpa_state=.*/wpa_state=COMPLETED/;s/^freq=.*/freq=5745/' "$F/fw/wpa.status"; echo "chanspec 0xd897 channel 149 width 40 band 5" > "$F/fw/chanspec"; bootnow > "$WS/mode"
printf 'ssid=Kia_Hotspot_1\nkey=plain-key-1\nband=5\nchannel=149\nsource=hotspot\nsecurity=wpa2\n' > "$F/fw/plainconf"
: > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"
out=$(verb ap2 up plain)
has "the owner's hotspot in ap2 mode: up on tether" "up (the owner's own hotspot): tether on the car's client's channel, channel 149" "$out"
check "... its own settings read, not the projection ones" "plain-config|" "$(grep -o -E 'plain-config|projection-config' "$F/fw/apps.log" | paste -sd'|' -)|"
check "... its own name and key (WPA2), no Apple element" "ssid=Kia_Hotspot_1|wpa=2|wpa_passphrase=plain-key-1" "$(grep -E '^(ssid|wpa|wpa_passphrase|apple_device_ie)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
check "... published as apMode 1 (the plain hotspot), on" "13 1" "$(sed 's/.*"state": \([0-9]*\).*"apmode": \([0-9]*\).*/\1 \2/' "$PUB2")"
check "... home Wi-Fi left where it is (only projection wants 5 GHz)" "" "$(grep -E 'SET_NETWORK|DISCONNECT' "$F/fw/wpa.cmds" || true)"
sedi 's/^freq=.*/freq=5180/' "$F/fw/wpa.status"; echo "chanspec 0xd826 channel 36 width 40 band 5" > "$F/fw/chanspec"; park
has "home Wi-Fi moves: the owner's hotspot follows" "the projection hotspot follows from channel 149" "$(wk)"
check "... still the owner's own (name, apMode 1)" "ssid=Kia_Hotspot_1 1" "$(grep '^ssid=' "$F/fw/hostapd.conf.seen") $(sed 's/.*"apmode": \([0-9]*\).*/\1/' "$PUB2")"
verb ap2 down >/dev/null
check "... down: off, still said to be apMode 1 (as the stock service's last mode)" "11 1" "$(sed 's/.*"state": \([0-9]*\).*"apmode": \([0-9]*\).*/\1 \2/' "$PUB2")"
# tcc897x, the projection hotspot up with Apple's element through the driver, then the owner's own asked for: the
# element comes off before the owner's hostapd starts, so its network never carries it
cp "$F/fw/projconf" "$F/fw/projconf.a"
printf 'ssid=Kia_Ab3d\nkey=k\\ey$HOME12\nband=5\nchannel=149\nsource=connectivity\nie=00000200aa\nie_via=driver\n' > "$F/fw/projconf"
verb ap2 up >/dev/null; : > "$F/fw/a2.log"
out=$(verb ap2 up plain)
has "tcc897x projection up, then the owner's own: projection gives way" "the projection hotspot gave way to your own" "$out"
check "... Apple's element off before the owner's hostapd starts, not added again, off the record" "yes|0|none" "$([ -n "$(at2 'wifi ie del tether')" ] && [ "$(at2 'wifi ie del tether')" -lt "$(at2 '^hostapd')" ] && echo yes || echo no)|$(grep -c 'wifi ie add' "$F/fw/a2.log")|$(cat "$A2/ie.sent" 2>/dev/null || echo none)"
verb ap2 down >/dev/null; cp "$F/fw/projconf.a" "$F/fw/projconf"
# its settings open (or no key): by default WPA2 with a key HMG-API makes and keeps; open only if chosen
export HW_CP=$CP
printf 'ssid=Kia_Hotspot_1\nkey=\nband=2.4\nchannel=6\nsource=hotspot\nsecurity=open\n' > "$F/fw/plainconf"; rm -f "$WS/mode" "$A2/plain.key"
out=$(verb ap2 up plain)
has "an open hotspot, home Wi-Fi not joined: its own 2.4 GHz channel" "up (the owner's own hotspot): tether on its own channel (home Wi-Fi isn't joined), channel 6 (20 MHz)" "$out"
has "... no key in its settings: HMG-API made one (said, not shown)" "HMG-API made a WPA2 key for it" "$out"
pk=$(cat "$A2/plain.key")
check "... WPA2 with that key" "ssid=Kia_Hotspot_1|wpa=2|wpa_passphrase=$pk" "$(grep -E '^(ssid|wpa|wpa_passphrase)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)"
check "... 16 characters, root-only (600)" "16 600" "${#pk} $(perm "$A2/plain.key")"
hasnt "... never in the keeper's answer" "$pk" "$out"
hasnt "... nor anything public" "$pk" "$(cat "$X/data/hmgapi/public/"* 2>/dev/null)"
verb ap2 down >/dev/null
out=$(verb ap2 up plain)
check "... the same key the next time (kept after a restart), nothing said" "$pk|" "$(grep '^wpa_passphrase=' "$F/fw/hostapd.conf.seen" | cut -d= -f2)|$(echo "$out" | grep 'made a WPA2' || true)"
verb ap2 down >/dev/null
printf 'ssid=Kia_Hotspot_1\nkey=\nband=5\nchannel=149\nsource=hotspot\nsecurity=wpa2\n' > "$F/fw/plainconf"
verb ap2 up plain >/dev/null
check "... WPA2 set but no key: the made key" "$pk" "$(grep '^wpa_passphrase=' "$F/fw/hostapd.conf.seen" | cut -d= -f2)"
verb ap2 down >/dev/null
printf 'ssid=Kia_Hotspot_1\nkey=\nband=2.4\nchannel=6\nsource=hotspot\nsecurity=open\n' > "$F/fw/plainconf"; : > "$AL/hotspot_open"
has "open, as the owner chose (hmgapid allow hotspot_open)" "open, as you chose" "$(verb ap2 up plain)"
check "... no WPA in it" "ssid=Kia_Hotspot_1|" "$(grep -E '^(ssid|wpa|wpa_passphrase)=' "$F/fw/hostapd.conf.seen" | paste -sd'|' -)|"
verb ap2 down >/dev/null; rm -f "$AL/hotspot_open"
printf 'ssid=Kia_Hotspot_1\nkey=plain-key-1\nband=5\nchannel=149\nsource=hotspot\nsecurity=wpa2\n' > "$F/fw/plainconf"
# mobile data: off by default (local only: no upstream, no NAT, no DNS given)
: > "$F/fw/ndc.log"; : > "$F/fw/apps.log"; : > "$F/fw/a2.log"
out=$(verb ap2 up plain)
check "the owner's key used as it is" "plain-key-1" "$(grep '^wpa_passphrase=' "$F/fw/hostapd.conf.seen" | cut -d= -f2)"
hasnt "mobile data off (the default): nothing asked of the car" "hotspot-data" "$(cat "$F/fw/apps.log")"
wk >/dev/null
check "... no NAT, no forwarding" "" "$(grep -E 'nat|ipfwd' "$F/fw/ndc.log" || true)"
hasnt "... no DNS server given to the phones" "dhcp-option=6" "$(grep '^dnsmasq' "$F/fw/a2.log")"
has "... status: local only" "mobile data off: local only" "$(verb ap2 status)"
verb ap2 down >/dev/null
: > "$AL/hotspot_data"; rm -f "$F/fw/props/wifi.hotspot.subscription"
has "mobile data on, no hotspot plan: said, local only" "this car has no hotspot data plan" "$(verb ap2 up plain)"
check "... nothing asked of the car" "" "$(grep hotspot-data "$F/fw/apps.log" || true)"
has "... status says so" "no hotspot plan: local only" "$(verb ap2 status)"
verb ap2 down >/dev/null
echo true > "$F/fw/props/wifi.hotspot.subscription"; : > "$F/fw/ndc.log"; : > "$F/fw/a2.log"
has "mobile data on, a plan: the car's hotspot connection asked for" "asking the car for its hotspot connection" "$(verb ap2 up plain)"
sleep 0.3
has "... once it's up: shared through it" "shares the car's hotspot connection (rmnet1)" "$(wk)"
s2=$(cat "$A2/subnet")
check "... through netd: forwarding, then NAT tether to rmnet1 for the hotspot's subnet" "ipfwd enable|nat enable tether rmnet1 1 $s2.0/24" "$(paste -sd'|' "$F/fw/ndc.log")"
has "... the phones get its DNS servers" "--dhcp-option=6,10.0.0.53,10.0.0.54" "$(grep '^dnsmasq' "$F/fw/a2.log" | sed -n '$p')"
hasnt "the next tick: nothing again" "shares" "$(wk)"
has "... status" "mobile data shared (rmnet1 $s2)" "$(verb ap2 status)"
: > "$F/fw/ndc.log"; hp=$(cat "$A2/data.pid")
verb ap2 down >/dev/null; sleep 0.3
check "ap2 down: NAT and forwarding off, the connection let go" "nat disable tether rmnet1 1 $s2.0/24|ipfwd disable|no" "$(paste -sd'|' "$F/fw/ndc.log")|$(kill -0 "$hp" 2>/dev/null && echo yes || echo no)"
: > "$F/fw/data.fail"; : > "$F/fw/ndc.log"
verb ap2 up plain >/dev/null; sleep 0.3
has "the connection doesn't come up: said plainly, local only" "did not come up in a minute: the hotspot is local only" "$(wk)"
check "... no NAT" "" "$(grep nat "$F/fw/ndc.log" || true)"
verb ap2 down >/dev/null; rm -f "$F/fw/data.fail"; : > "$F/fw/apps.log"
verb ap2 up projection >/dev/null
check "the projection hotspot never shares" "" "$(grep hotspot-data "$F/fw/apps.log" || true)"
verb ap2 down >/dev/null; rm -f "$AL/hotspot_data" "$F/fw/props/wifi.hotspot.subscription" rm -f "$F/fw/plainconf"; : > "$F/fw/a2.log"
has "its settings unreadable: refused" "the hotspot's settings: no usable hotspot" "$(verb ap2 up plain || true)"
check "... no hostapd started" "" "$(grep '^hostapd' "$F/fw/a2.log" || true)"
check "... published failed" 14 "$(sed 's/.*"state": \([0-9]*\).*/\1/' "$PUB2")"
rm -f "$A2/failed" "$A2/apmode"; bootnow > "$WS/mode"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"
verb ap2 up projection >/dev/null
check "a projection start after it: apMode 2 again" 2 "$(sed 's/.*"apmode": \([0-9]*\).*/\1/' "$PUB2")"
verb ap2 down >/dev/null
# ap2 mode: the client is never turned off (that can reload the driver), nor the wlan0 hotspot started
: > "$F/fw/apps.log"; bootnow > "$WS/mode"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"
verb ap2 up projection >/dev/null; : > "$F/fw/apps.log"
has "ap2 mode, the hotspot going down: the client stays on" "ap2 mode: the car's client stays on" "$(verb ap2 down)"
check "... not turned off" "" "$(grep 'client off' "$F/fw/apps.log" || true)"
echo old-boot > "$WS/mode"; : > "$F/fw/apps.log"; echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
has "after a restart with home Wi-Fi on, ap2 mode, the hotspot not up: the client idle, not off" "the client idle" "$(wk)"
check "... no client off, no wlan0 hotspot" "" "$(grep -E 'client off|start [12]' "$F/fw/apps.log" || true)"
hasnt "... the idle client isn't taken for the owner's own" "stock" "$(state)"
echo 2 > "$WS/apowed"; rm -f "$WS/apretry"; : > "$F/fw/apps.log"
hasnt "ap2 mode, the car on, a hotspot owed from before it: not retried (never the wlan0 hotspot)" "try 1" "$(wk)"
check "... no wlan0 hotspot retry or start" "" "$(grep -E 'retry|start [12]' "$F/fw/apps.log" || true)"
rm -f "$WS/apowed"
verb ap2 down >/dev/null; park
# a mod's projection ask in ap2 mode: up on tether (never the stock wlan0 hotspot)
printf 'home\nprojection aa\n' > "$X/data/hmgapi/state/wifi.txt"
sedi 's/^wpa_state=.*/wpa_state=COMPLETED/;s/^freq=.*/freq=5745/' "$F/fw/wpa.status"; echo "chanspec 0xd897 channel 149 width 40 band 5" > "$F/fw/chanspec"; : > "$F/fw/apps.log"
has "a mod asks for the projection AP: up on tether" "projection hotspot on tether: up: tether" "$(wk)"
check "... no stock hotspot or projection start" "" "$(grep -E 'start [12]|ensure-projection' "$F/fw/apps.log" || true)"
verb ap2 down >/dev/null; echo 1 > "$F/fw/proptx"; : > "$F/fw/dhd.fail"   # proptx on, as after a restart or a driver reload
has "... it fails: said, tried again in a minute" "projection hotspot on tether: not up yet, trying again in a minute" "$(wk)"
check "... published: failed (14)" "14" "$(sed 's/.*"state": \([0-9]*\).*/\1/' "$PUB2")"
hasnt "... not again within the minute" "projection hotspot on tether" "$(wk)"
rm -f "$F/fw/dhd.fail"
# a failed start's mark from before a restart (bare uptime, from a longer boot): never holds off the next boot's start
echo 99999 > "$A2/failed.t"; has "a failed start's mark from another boot (an older keeper's bare uptime): tried at once" "up: tether on" "$(wk)"
verb ap2 down >/dev/null; echo "old-boot $(cat "$X/proc/uptime" | cut -d. -f1)" > "$A2/failed.t"
has "... and one stamped with another boot" "up: tether on" "$(wk)"
verb ap2 down >/dev/null; echo home > "$X/data/hmgapi/state/wifi.txt"
# the car's idle client while the hotspot is up: it scans only the hotspot's channel (full scans broke up the
# projection audio); DHCP on tether kept running
rm -f "$WS/mode"; : > "$F/fw/wpa.cmds"; out=$(verb ap2 up projection)
hasnt "ap2 up: DHCP started (no pidfile asked for)" "DHCP didn't start" "$out"
check "... DHCP running" yes "$(kill -0 "$(cat "$A2/dnsmasq.pid")" 2>/dev/null && echo yes || echo no)"
has "... said in its answer" "scans only the hotspot's channel" "$out"
check "... the client idle: its scans on the hotspot's channel only" "SET freq_list $(cat "$F/fw/hapd.freq")" "$(grep '^SET freq_list' "$F/fw/wpa.cmds" | tail -1)"
kill "$(cat "$A2/dnsmasq.pid")"; sleep 0.3; rm -f "$A2/heal.t"; : > "$F/fw/wpa.cmds"; echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"   # (driving: home Wi-Fi not joining)
out=$(wk)
has "DHCP on tether gone, hostapd fine: started again at the next check" "DHCP on tether wasn't running: started again" "$out"
check "... running again" yes "$(kill -0 "$(cat "$A2/dnsmasq.pid")" 2>/dev/null && echo yes || echo no)"
check "... the scan limit set again at the check (a restarted wpa_supplicant forgets it)" yes "$(grep -q -x "SET freq_list $(cat "$F/fw/hapd.freq")" "$F/fw/wpa.cmds" && echo yes || echo no)"
: > "$F/fw/wpa.cmds"; verb ap2 down >/dev/null
check "ap2 down: the client scans every channel again (no list: a list with a channel the region doesn't allow fails every scan)" yes "$(grep -q -x 'SET freq_list ' "$F/fw/wpa.cmds" && echo yes || echo no)"
# a "not searching" mark left by an earlier boot doesn't keep the limit on
echo old-boot > "$A2/nosearch"; bootnow > "$WS/mode"; verb ap2 up projection >/dev/null; : > "$F/fw/wpa.cmds"; park; wk >/dev/null
check "a nosearch mark from an earlier boot: home Wi-Fi wanted, so no scan limit" "" "$(grep '^SET freq_list [0-9]' "$F/fw/wpa.cmds" || true)"
verb ap2 down >/dev/null; rm -f "$A2/nosearch" "$WS/mode"
# lost while driving this boot, then the car switched off without counting as parked (a door still open)
bootnow > "$A2/nosearch"; bootnow > "$WS/mode"; echo delay_mode > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; : > "$F/fw/wpa.cmds"
has "switched off, not yet parked: home Wi-Fi searching again" "parked: home Wi-Fi searching again" "$(wk)"
check "... the mark gone" no "$([ -f "$A2/nosearch" ] && echo yes || echo no)"
rm -f "$WS/mode"; park
check "... no limit kept" no "$([ -f "$A2/scanlimit" ] && echo yes || echo no)"
park
# the owner's Reconnect (wifi projection) in ap2 mode: no hold, home Wi-Fi stays (projection runs beside it)
echo adm > "$F/fw/veh.power"; r=0; out=$(verb projection) || r=$?
check "ap2 mode: projection asked with the car off: held at once, no hold written (home Wi-Fi isn't taken)" "0 held: no" "$r $(set -- $out; echo $1) $([ -f "$HOLD" ] && echo yes || echo no)"
park
# pid files from an earlier boot (or a power cut) hold a number another process may have now: never trusted or killed
sleep 60 & other=$!
verb ap2 down >/dev/null; echo $other > "$A2/hostapd.pid"; echo $other > "$A2/dnsmasq.pid"
out=$(verb ap2 up projection)
hasnt "another program's pid in hostapd.pid: not taken for hostapd (no \"already up\")" "already up" "$out"
check "... that process left alone (dnsmasq.pid had it too)" yes "$(kill -0 $other 2>/dev/null && echo yes || echo no)"
verb ap2 down >/dev/null
mkdir -p "$A2/lock"; echo $other > "$A2/lock/pid"; echo old-boot > "$A2/pids.boot"; wk >/dev/null
check "a new boot: the last one's lock goes, even with a live process behind its pid" no "$([ -d "$A2/lock" ] && echo yes || echo no)"
kill $other 2>/dev/null; wait $other 2>/dev/null || true
# ---- ap2 mode's default is the unit's (state/ap2.default, the engine's: on on tcc803x), then the owner's switch
DEF=$X/data/hmgapi/state/ap2.default; mode2() { if [ -f "$PUB2" ]; then sed 's/.*"mode": "\([a-z]*\)".*/\1/' "$PUB2"; else echo none; fi; }
rm -f "$AL/wifi_ap2" "$AL/no_wifi_ap2"; echo on > "$DEF"; wk >/dev/null
check "default on (tcc803x), no switch: ap2 mode on" on "$(mode2)"
has "... wifi.json says home Wi-Fi is beside the hotspot (it doesn't hold the radio)" '"beside": true' "$(cat "$X/data/hmgapi/public/wifi.json")"
: > "$AL/no_wifi_ap2"; wk >/dev/null
check "... the owner's off switch: off (said once for the hooks)" off "$(mode2)"
hasnt "... wifi.json without beside" 'beside' "$(cat "$X/data/hmgapi/public/wifi.json")"
wk >/dev/null; check "... then no file, so the next boot's hooks don't wait for the keeper" none "$(mode2)"
rm -f "$AL/no_wifi_ap2"; : > "$AL/wifi_ap2"; wk >/dev/null
check "... a leftover on switch: just on" on "$(mode2)"
echo off > "$DEF"; rm -f "$AL/wifi_ap2"; wk >/dev/null
check "default off (other head units), no switch: off" off "$(mode2)"
: > "$AL/wifi_ap2"; wk >/dev/null
check "... the owner's on switch: on" on "$(mode2)"
echo none > "$DEF"; wk >/dev/null
check "no Wi-Fi: off, even with the on switch" off "$(mode2)"
rm -f "$DEF"; wk >/dev/null
check "no default written (an older engine): off unless switched on (here: on)" on "$(mode2)"
rm -f "$AL/wifi_ap2"; wk >/dev/null
check "... switched off: off" off "$(mode2)"
echo on > "$DEF"; wk >/dev/null
check "published ready once Android's Wi-Fi is up (the hooks may ask for a start)" true "$(sed 's/.*"ready": \([a-z]*\).*/\1/' "$PUB2")"
# from the keeper's start, before Android's Wi-Fi is up: said for this boot at once, not ready
bk=$(bootnow); ut=$(cat "$X/proc/uptime"); at_s 20; echo boot-early > "$X/proc/sys/kernel/random/boot_id"; rm -f "$F/fw/wifisvc"; wk >/dev/null
check "a new boot, Android's Wi-Fi not up yet: ap2.json for this boot at once, not ready (the hooks hold the car's own start)" "on boot-early false" "$(sed 's/.*"mode": "\([a-z]*\)", "boot": "\([^"]*\)".*"ready": \([a-z]*\).*/\1 \2 \3/' "$PUB2")"
: > "$F/fw/wifisvc"; at_s 100; echo boot-early > "$A2/hooks"; wk >/dev/null
check "... ready once it's up (and the hooks said they're in)" true "$(sed 's/.*"ready": \([a-z]*\).*/\1/' "$PUB2")"
echo "$ut" > "$X/proc/uptime"; echo "$bk" > "$X/proc/sys/kernel/random/boot_id"; wk >/dev/null
# a word from the hooks that comes after the keeper gave up on them this boot: too late, no tether for this boot
echo boot-late > "$X/proc/sys/kernel/random/boot_id"; echo boot-late > "$A2/nohooks"; echo boot-late > "$A2/hooks"; wk >/dev/null
check "the hooks' word after the keeper gave up on them: ap2 mode stays off this boot" off "$(sed 's/.*"mode": "\([a-z]*\)".*/\1/' "$PUB2")"
echo "$bk" > "$X/proc/sys/kernel/random/boot_id"; rm -f "$A2/nohooks"; bootnow > "$A2/hooks"; wk >/dev/null
# the hooks not heard from this boot (a map without one of their points, the hooks off): waited for, then not ap2
echo boot-nohooks > "$X/proc/sys/kernel/random/boot_id"; printf 'home\nprojection aa\n' > "$X/data/hmgapi/state/wifi.txt"
rm -f "$F/fw/ap"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; rm -f "$F/fw/client" "$WS/mode"; echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"
: > "$F/fw/apps.log"; echo "60.00 0" > "$X/proc/uptime"; wk >/dev/null
check "no word from the hooks yet: neither hotspot started, ap2 said (not ready)" "|on false" "$(grep -E 'ensure-projection|client on' "$F/fw/apps.log" || true)|$(sed 's/.*"mode": "\([a-z]*\)".*"ready": \([a-z]*\).*/\1 \2/' "$PUB2")"
echo "91.00 0" > "$X/proc/uptime"; out=$(wk)
has "... 30 s on: not this boot, said" "HMG-API's Wi-Fi hooks aren't running this boot" "$out"
check "... ap2 mode off for the hooks' sake, the car's own projection hotspot up" "off 2" "$(sed 's/.*"mode": "\([a-z]*\)".*/\1/' "$PUB2") $(cat "$F/fw/ap" 2>/dev/null)"
# home Wi-Fi switched on for the first time long after the boot: the hooks looked for this script then and won't again
echo boot-live > "$X/proc/sys/kernel/random/boot_id"; rm -f "$A2/nohooks" "$A2/hookwait"; echo "20000.00 0" > "$X/proc/uptime"; out=$(wk)
has "the keeper first started long after the boot: the second hotspot with the next restart, said" "the second hotspot starts with the next restart" "$out"
check "... ap2 never said on meanwhile: the car's own hotspot" off "$(sed 's/.*"mode": "\([a-z]*\)".*/\1/' "$PUB2")"
hasnt "... said once" "next restart" "$(wk)"
echo 2 > "$F/fw/ap"; : > "$F/fw/apps.log"; rc=0; out=$(verb ap2 up plain) || rc=$?
has "... the owner's own hotspot asked for (Your hotspot, Start): refused, and why" "1 not started: the second hotspot can't run before the head unit's next restart" "$rc $out"
check "... the car's own hotspot not touched" "2 no" "$(cat "$F/fw/ap") $(yn test -f "$A2/active")"
rm -f "$F/fw/ap"
echo "$bk" > "$X/proc/sys/kernel/random/boot_id"; rm -f "$A2/nohooks" "$A2/hookwait"; printf 'home\n' > "$X/data/hmgapi/state/wifi.txt"; park; wk >/dev/null
# tether doesn't start 3 times in a row: the car's own hotspot for the rest of the boot
echo 1 > "$F/fw/proptx"; : > "$F/fw/dhd.fail"; rm -f "$A2/failn" "$A2/fallback" "$WS/mode" "$F/fw/ap"; printf 'home\nprojection aa\n' > "$X/data/hmgapi/state/wifi.txt"
echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; rm -f "$F/fw/client"; bootnow > "$WS/ap.boot"   # (the client off; the stock start already counted this boot)
verb ap2 up projection >/dev/null || true; verb ap2 up projection >/dev/null || true
hasnt "two failures: not fallen back yet" "fallback" "$(cat "$PUB2")"
out=$(verb ap2 up projection || true)
check "the third: fallen back (ap2.json says so; the hooks stand aside)" fallback "$(mode2)"
has "... said once" "ap2: couldn't start the hotspot on tether, using the car's own hotspot until the next restart" "$out"
check "... the client ap2 turned on is off again (the car's own hotspot can't start next to it)" stopped "$(cat "$F/fw/props/init.svc.wpa_supplicant")"
: > "$F/fw/apps.log"; echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; wk >/dev/null   # (the car on: home Wi-Fi does not take the radio)
check "... the next check starts the car's own projection hotspot on wlan0 (really on)" "2 yes" "$(cat "$F/fw/ap" 2>/dev/null) $(grep -q 'ensure-projection' "$F/fw/apps.log" && echo yes || echo no)"
r=0; out=$(verb ap2 up projection) || r=$?
check "... ap2 up refused for the rest of the boot" "1 yes" "$r $(echo "$out" | grep -q "fell back to the car's own hotspot" && echo yes || echo no)"
ut=$(cat "$X/proc/uptime"); at_s 60; echo boot-next > "$X/proc/sys/kernel/random/boot_id"; rm -f "$F/fw/dhd.fail"; wk >/dev/null
check "a restart: ap2 mode again" on "$(mode2)"
echo "$ut" > "$X/proc/uptime"
echo "$bk" > "$X/proc/sys/kernel/random/boot_id"; rm -f "$A2/failn" "$A2/fallback"; echo 1 > "$F/fw/proptx"; : > "$F/fw/dhd.fail"
verb ap2 up projection >/dev/null || true; verb ap2 up projection >/dev/null || true; rm -f "$F/fw/dhd.fail"; verb ap2 up projection >/dev/null
check "two failures, then a start that works: the count starts again" no "$([ -f "$A2/failn" ] && echo yes || echo no)"
verb ap2 down >/dev/null; rm -f "$DEF"; : > "$AL/wifi_ap2"; wk >/dev/null
bootnow > "$A2/hooks"; rm -f "$A2/fallback" "$A2/failn" "$A2/nohooks"
# something else turns the car's client off while home Wi-Fi has it (ap2 mode): on again
echo home > "$X/data/hmgapi/state/wifi.txt"; bootnow > "$WS/mode"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"; park
has "the client turned off by something else in ap2 mode: on again" "turned off by something else: on again" "$(wk)"
check "... running" running "$(cat "$F/fw/props/init.svc.wpa_supplicant")"
sedi 's/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; echo home > "$X/data/hmgapi/state/wifi.txt"
# no mod asks for projection, the car's own apps did (its own wireless CarPlay or Android Auto): kept up and retried
echo home > "$X/data/hmgapi/state/wifi.txt"; rm -f "$A2/asked" "$A2/failn" "$A2/fallback"; bootnow > "$A2/hooks"
verb ap2 up projection >/dev/null; hp=$(cat "$A2/hostapd.pid"); kill "$hp" 2>/dev/null; sleep 0.3; rm -f "$A2/heal.t"
has "the apps' own projection hotspot gone (hostapd died): rebuilt" "needs rebuilding" "$(wk)"
verb ap2 down >/dev/null
check "... the apps stopped it themselves: not wanted any more" no "$([ -f "$A2/asked" ] && echo yes || echo no)"
hasnt "... and not brought back" "projection hotspot on tether" "$(wk)"
# the owner's own hotspot asked for while projection's is up: projection gives way; HMG-API's key only while it's used
printf 'ssid=MyCar\nkey=ownpassword1\nsecurity=wpa2\nband=2\nchannel=6\n' > "$F/fw/plainconf"; echo made > "$A2/plain.key"
verb ap2 up projection >/dev/null; out=$(verb ap2 up plain)
has "the owner's own while projection's is up: projection gives way" "the projection hotspot gave way to your own" "$out"
check "... the owner's own up (apMode 1)" 1 "$(cat "$A2/apmode")"
check "... it has its own key: the one HMG-API made is gone (Show key)" no "$([ -f "$A2/plain.key" ] && echo yes || echo no)"
verb ap2 down >/dev/null; rm -f "$F/fw/plainconf"
# ap2 mode switched off with tether already down, the stock start already counted this boot: still handed back
printf 'home\nprojection aa\n' > "$X/data/hmgapi/state/wifi.txt"; : > "$AL/wifi_ap2"; bootnow > "$A2/hooks"; rm -f "$WS/mode" "$F/fw/ap"
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; wk >/dev/null; verb ap2 down >/dev/null; bootnow > "$WS/ap.boot"
echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"; : > "$F/fw/apps.log"
rm -f "$AL/wifi_ap2"; wk >/dev/null; wk >/dev/null
check "switched off with tether down: the client off and the car's own projection hotspot up" "yes 2" "$(grep -q 'client off' "$F/fw/apps.log" && echo yes || echo no) $(cat "$F/fw/ap" 2>/dev/null)"
# ... the same with no mod asking (the car's own projection apps had asked): the stock hotspot back too
printf 'home\n' > "$X/data/hmgapi/state/wifi.txt"; : > "$AL/wifi_ap2"; bootnow > "$A2/hooks"; rm -f "$WS/mode" "$F/fw/ap"
wk >/dev/null; verb ap2 up projection >/dev/null; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"
rm -f "$AL/wifi_ap2"; wk >/dev/null; wk >/dev/null
check "switched off, no mod asking, the apps had asked: the car's own projection hotspot back" 2 "$(cat "$F/fw/ap" 2>/dev/null)"
: > "$AL/wifi_ap2"; echo home > "$X/data/hmgapi/state/wifi.txt"; park; wk >/dev/null
# ---- when it starts: right away, or (the owner's option, ap2_after_wifi) with the restart after home Wi-Fi first connects (wifi/joined)
verb ap2 down >/dev/null; sv=$(bootnow) ut=$(cat "$X/proc/uptime") AW=$AL/ap2_after_wifi
boots() { echo "$1" > "$X/proc/sys/kernel/random/boot_id"; }
wst() { sedi "s/^wpa_state=.*/wpa_state=$1/" "$F/fw/wpa.status"; }
fresh2() {   # just installed on a tcc803x unit, no switch touched, the car's own projection hotspot up
    boots "$1"; at_s 5000; rm -rf "$A2"; mkdir -p "$A2"; bootnow > "$A2/hooks"; rm -f "$AW" "$WS/joined" "$PUB2" "$WS/mode" "$WS/manual" "$WS/lease" "$WS/apmode" "$WS/apowed" "$WS/offsince" "$AL/wifi_ap2" "$AL/no_wifi_ap2"
    echo on > "$DEF"; echo home > "$X/data/hmgapi/state/wifi.txt"; echo 2 > "$F/fw/ap"; rm -f "$F/fw/client" "$F/fw/model_disc" "$F/fw/a2.show"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"
    echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; echo 1 > "$F/fw/veh.gear.park"; wst SCANNING; }
newunit() { fresh2 "$1"; : > "$AW"; }   # ... with the option on
reboot2() { boots "$1"; bootnow > "$A2/hooks"; rm -f "$WS/mode" "$WS/lease"; }
fresh2 boot-d1; log=$(wk)$(wk)
check "a new unit, nothing touched: the second hotspot right away, as in beta 1" "on no" "$(mode2) $(cat "$WS/joined")"
hasnt "... nothing said about a restart" "next restart" "$log"; hasnt "... nor in ap2 status" "second hotspot:" "$(verb ap2 status)"
fresh2 boot-d2; echo 3 > "$A2/gen"; echo boot-d1 > "$A2/had"; echo boot-d1 > "$A2/ready"; log=$(wk)
check "updated from beta 1, nothing touched: on, as before" on "$(mode2)"; hasnt "... nothing said" "restart" "$log"
newunit boot-f1; wk >/dev/null; wk >/dev/null
check "the option on, no home Wi-Fi joined yet: not on, the car's own hotspot" "no none 2" "$(cat "$WS/joined") $(mode2) $(ap)"
has "... ap2 status says when" "second hotspot: starts with the restart after home Wi-Fi first connects, as you chose" "$(verb ap2 status)"
out=$(verb ap2 up plain) && r=0 || r=$?; check "... not started before that, the car's own left alone, still a new unit" "1 2 no no" "$r $(ap) $([ -f "$A2/active" ] && echo yes || echo no) $([ -f "$A2/gen" ] && echo yes || echo no)"
out=$(verb now 5); has "... Connect now as without ap2: the car's hotspot goes off meanwhile" "wireless CarPlay and Android Auto are off" "$out"
wk >/dev/null; at_s 5010; wk >/dev/null
check "... a saved network alone, searched for: still not yet" "searching no off none" "$(state) $(cat "$WS/joined") $(ap) $(mode2)"
wst COMPLETED; printf 'default via 10.1.0.1 dev wlan0\n10.1.0.0/16 dev wlan0  proto kernel  scope link  src 10.1.0.156\n' > "$F/fw/a2.show"; at_s 5020; log=$(wk)
check "... joined: remembered, with this boot" "up boot-f1" "$(state) $(cat "$WS/joined")"
has "... said when the second hotspot comes" "starts with the head unit's next restart" "$log"
at_s 5030; log=$(wk); at_s 5040; log=$log$(wk)
check "... nothing moved in this boot: no second hotspot, off for the hooks" "up off no" "$(state) $(mode2) $([ -f "$A2/hostapd.pid" ] && echo yes || echo no)"
hasnt "... said once" "next restart" "$log"
has "... ap2 status too" "second hotspot: starts with the next restart" "$(verb ap2 status)"
verb back >/dev/null; at_s 5050; wk >/dev/null
check "... Back: the car's own hotspot, as it was" "waiting 2" "$(state) $(ap)"
# the next boot: said to the hooks at once, so they hold the car's own start and a phone connects once
boots boot-f2; at_s 20; rm -f "$F/fw/wifisvc" "$F/fw/ap" "$F/fw/client"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; wst SCANNING; wk >/dev/null
check "after the restart: ap2 mode, said to the hooks before Android's Wi-Fi is up" "on boot-f2 false" "$(sed 's/.*"mode": "\([a-z]*\)", "boot": "\([^"]*\)".*"ready": \([a-z]*\).*/\1 \2 \3/' "$PUB2")"
: > "$F/fw/wifisvc"; at_s 100; bootnow > "$A2/hooks"; wk >/dev/null
check "... on" "on true" "$(mode2) $(sed 's/.*"ready": \([a-z]*\).*/\1/' "$PUB2")"
hasnt "... nothing more in ap2 status" "second hotspot:" "$(verb ap2 status)"
: > "$AL/no_wifi_ap2"; wk >/dev/null; check "... the owner turns it off: off" off "$(mode2)"
rm -f "$AL/no_wifi_ap2"
# the option takes effect with a restart, both ways
fresh2 boot-g1; wk >/dev/null; : > "$AW"; wk >/dev/null; wk >/dev/null
check "the option turned on while the second hotspot is on: on until the restart" on "$(mode2)"
reboot2 boot-g2; wk >/dev/null; wk >/dev/null; check "... after it: waits" none "$(mode2)"
rm -f "$AW"; wk >/dev/null; check "... turned off again: still the car's own hotspot in this boot, and the hooks' file kept for the next" "off 2" "$(mode2) $(ap)"
has "... ap2 status says when" "second hotspot: starts with the next restart" "$(verb ap2 status)"
reboot2 boot-g3; wk >/dev/null; check "... after the restart: on, home Wi-Fi never joined" "on no" "$(mode2) $(cat "$WS/joined")"
newunit boot-g4; wk >/dev/null; : > "$A2/start"; wk >/dev/null; check "this boot's choice lost (an empty file: a power cut): the option as it is now" "none boot-g4 wait" "$(mode2) $(cat "$A2/start")"
# the second hotspot's own switch doesn't undo the option
: > "$AL/wifi_ap2"; wk >/dev/null; check "waiting, the owner turns the second hotspot on: still waits" none "$(mode2)"
# the keeper first started long after the boot (home Wi-Fi first switched on), so this boot's Wi-Fi hooks no longer look for it.
# One keeper process, the second hotspot switched on after its second check
sed -e 's/^while :; do$/for _k in 1 2 3 4 5 6; do keep; sh "$STEP" $_k; done; exit 0/' "$D/state/wifi.sh" > "$D/state/wifi.sh.s"
cat > "$T/step" <<S
[ "\$1" != 2 ] || rm -f "$AL/no_wifi_ap2"
echo "\$((5000 + \$1 * 10)).00 0" > "$X/proc/uptime"
echo "check \$1: \$(cat "$PUB2" 2>/dev/null)"
S
steps() { HMGAPI_TEST_ROOT=$X STEP=$T/step PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.s" 2>&1; }
fresh2 boot-l0; rm -f "$A2/hooks"; log=$(steps)
hasnt "a keeper first started long after the boot, nothing touched: never said on in that boot" '"mode": "on"' "$log"
check "... the log says when it comes, once" 1 "$(printf '%s\n' "$log" | grep -c "the second hotspot starts with the next restart")"
fresh2 boot-l1; rm -f "$A2/hooks"; : > "$AL/no_wifi_ap2"; log=$(steps)
hasnt "... switched on later in that boot: never said on" '"mode": "on"' "$log"
check "... the log says when it comes, once" 1 "$(printf '%s\n' "$log" | grep -c "the second hotspot starts with the next restart")"
hasnt "... and not before it's wanted" "next restart" "${log%%check 2:*}"
hasnt "... no wrong reason" "aren't running this boot" "$log"
out=$(verb ap2 up plain) && r=0 || r=$?; check "... your own hotspot on it refused until then, the car's own left alone" "1 2 no" "$r $(ap) $([ -f "$A2/active" ] && echo yes || echo no)"
has "... with the reason" "can't run before the head unit's next restart" "$out"
echo 1 > "$F/fw/ap"; wk >/dev/null; wk >/dev/null; wk >/dev/null
check "... your own from the car's settings instead: the hooks pass it on (off), the keeper leaves it up" "off 1" "$(mode2) $(ap)"
has "... ap2 status says it" "second hotspot: starts with the next restart" "$(verb ap2 status)"
reboot2 boot-l2; wk >/dev/null; check "... after the restart: on" on "$(mode2)"
hasnt "... nothing waits any more" "second hotspot:" "$(verb ap2 status)"
fresh2 boot-l3; rm -f "$A2/hooks"; wk >/dev/null; : > "$AW"; wk >/dev/null
has "started late, then the option on: the connection first, not only a restart" "second hotspot: starts with the restart after home Wi-Fi first connects" "$(verb ap2 status)"
wst COMPLETED; verb now 5 >/dev/null; wk >/dev/null; printf 'default via 10.1.0.1 dev wlan0\n' > "$F/fw/a2.show"; at_s 5020; wk >/dev/null
has "... connected: the restart" "second hotspot: starts with the next restart" "$(verb ap2 status)"
newunit boot-f4; : > "$AL/no_wifi_ap2"; wk >/dev/null; verb now 5 >/dev/null; wk >/dev/null; wst COMPLETED; printf 'default via 10.1.0.1 dev wlan0\n' > "$F/fw/a2.show"; at_s 5020; log=$(wk)
check "the second hotspot turned off by the owner: it stays off after the connection" "up boot-f4 none" "$(state) $(cat "$WS/joined") $(mode2)"
hasnt "... and nothing's announced" "next restart" "$log"
reboot2 boot-f5; wk >/dev/null; check "... and after the restart" none "$(mode2)"
# already in use: the option has nothing to wait for
newunit boot-u1; echo 3 > "$A2/gen"; wk >/dev/null
check "the option on, a second hotspot started here before: right away" on "$(mode2)"
newunit boot-u2; echo boot-u1 > "$A2/ready"; echo boot-u1 > "$A2/hooks"; echo boot-u1 > "$A2/had"; reboot2 boot-u2; wk >/dev/null
check "... on before, but none ever started: waits" none "$(mode2)"
LG=$X/data/hmgapi/logs/hmgapi; mkdir -p "$LG"
newunit boot-u4; echo "12-01 10:00:00 home Wi-Fi searching" > "$LG/wifi.log"; wk >/dev/null; check "... home Wi-Fi never connected: waits" "no none" "$(cat "$WS/joined") $(mode2)"
newunit boot-u5; echo "12-01 10:00:00 home Wi-Fi up: the mods that asked go through it; the car stays on mobile data" > "$LG/wifi.log.1"; wk >/dev/null; wk >/dev/null
check "... home Wi-Fi connected before, by its log: right away" "before on" "$(cat "$WS/joined") $(mode2)"
newunit boot-u6; : > "$WS/joined"; wk >/dev/null
check "... the answer lost (an empty file: a full disk, a power cut): looked at again" "before on" "$(cat "$WS/joined") $(mode2)"
rm -f "$LG/wifi.log" "$LG/wifi.log.1"
# off by default: only where the owner turned it on, and the option counts there too; no Wi-Fi: never
newunit boot-o1; echo off > "$DEF"; wk >/dev/null; check "off by default: off, and nothing waits" "none " "$(mode2) $(verb ap2 status | grep 'second hotspot' || true)"
: > "$AL/wifi_ap2"; wk >/dev/null; check "... turned on: waits" none "$(mode2)"; echo boot-o0 > "$WS/joined"; wk >/dev/null; check "... home Wi-Fi joined in an earlier boot: on" on "$(mode2)"
echo none > "$DEF"; wk >/dev/null; wk >/dev/null; check "no Wi-Fi: never" none "$(mode2)"
# uninstalled: nothing in use for an install after it, whatever is left in the folder
newunit boot-i1; echo boot-i0 > "$WS/joined"; echo 5 > "$A2/gen"; wk >/dev/null; check "in use" on "$(mode2)"
verb down >/dev/null; check "the uninstaller: not yet again" "no no" "$(cat "$WS/joined") $([ -e "$A2/gen" ] && echo yes || echo no)"
reboot2 boot-i2; wk >/dev/null; check "... and after installing again, the option on" "no none" "$(cat "$WS/joined") $(mode2)"
fresh2 "$sv"; echo "$ut" > "$X/proc/uptime"; rm -f "$DEF" "$F/fw/ap"; : > "$AL/wifi_ap2"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; : > "$F/fw/client"; park; wst COMPLETED; bootnow > "$WS/mode"; wk >/dev/null
# ---- ap2 mode, the car on, standing in P ("parked" needs it switched off): Connect now, Back, the minutes, the networks
inp() { echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; echo 1 > "$F/fw/veh.gear.park"; }
wst() { sedi "s/^wpa_state=.*/wpa_state=$1/" "$F/fw/wpa.status"; }
cmds() { grep -x -e RECONNECT -e DISCONNECT "$F/fw/wpa.cmds" | tr '\n' ' '; }
home_on() { [ -f "$WS/mode" ] && echo on || echo off; }
fresh_p() {   # the car on, in P, home Wi-Fi off, the client idle, the projection hotspot up
    inp; rm -f "$WS/mode" "$WS/manual" "$WS/ended" "$WS/hold" "$WS/offsince" "$WS/lease" "$WS/upfail" "$WS/upmiss"
    rm -f "$A2/nosearch" "$A2/paused" "$A2/radarhold" "$A2/bandmove" "$A2/freqlist.orig" "$A2/search.t" "$A2/failed" "$A2/failed.t"
    printf 'bssid=aa:aa\nfreq=5180\nssid=Willows\nid=0\nwpa_state=DISCONNECTED\n' > "$F/fw/wpa.status"; echo "chanspec 0xd826 channel 36 width 40 band 5" > "$F/fw/chanspec"
    printf 'default via 10.1.0.1 dev wlan0\n10.1.0.0/16 dev wlan0  proto kernel  scope link  src 10.1.0.156\n' > "$F/fw/a2.show"
    printf '0|Willows|new-willows-key|WPA-PSK|1\n' > "$F/fw/nets"; : > "$F/fw/client"; echo running > "$F/fw/props/init.svc.wpa_supplicant"
    verb ap2 up projection >/dev/null; : > "$F/fw/wpa.cmds"; : > "$F/fw/args.log"; }
ut=$(cat "$X/proc/uptime"); rm -f "$F/fw/model_disc" "$F/fw/scan5" "$F/fw/freqlist"; at_s 50000; fresh_p
hp=$(cat "$A2/hostapd.pid"); verb now 5 >/dev/null; wk >/dev/null; : > "$F/fw/wpa.cmds"; wst SCANNING
at_s 50010; wk >/dev/null; st1=$(state); at_s 50020; wk >/dev/null; wst ASSOCIATING; at_s 50030; wk >/dev/null; wst SCANNING; at_s 50040; wk >/dev/null
check "Connect now in P with the car on: still searching, checks later" "searching searching on" "$st1 $(state) $(home_on)"
has "... wifi.json says home Wi-Fi is on, though not joined" '"on": true' "$(pub)"
wst COMPLETED; at_s 50050; wk >/dev/null
check "... joined at the fifth check: up" up "$(state)"
check "... the projection hotspot never stopped" "yes yes" "$(yn kill -0 "$hp") $(yn test "$(cat "$A2/hostapd.pid")" = "$hp")"
# driving: joined, it stays, but Connect now is over; lost, it isn't searched for (P again doesn't start it)
echo 0 > "$F/fw/veh.gear.park"; at_s 50060; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "out of P, joined: it stays, Connect now over" "up on no" "$(state) $(home_on) $(yn test -f "$WS/manual")"
wst SCANNING; at_s 50070; log=$(wk)
has "... lost while driving: not searching" "home Wi-Fi lost with the car on: not searching until the car parks" "$log"
check "... the client idle" "DISCONNECT  waiting" "$(cmds) $(state)"
echo 1 > "$F/fw/veh.gear.park"; at_s 50080; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "... P again (a short stop): still not" " waiting" "$(cmds) $(state)"
verb now 5 >/dev/null; at_s 50090; wk >/dev/null
echo 0 > "$F/fw/veh.gear.park"; at_s 50100; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "out of P before it joined: not searching" "DISCONNECT  waiting no" "$(cmds) $(state) $(yn test -f "$WS/manual")"
fresh_p; at_s 50110; verb now 5 >/dev/null; echo 0 > "$F/fw/veh.gear.park"; at_s 50112; log=$(wk)
has "out of P before the keeper saw the request: over too" "Connect now over: out of P" "$log"
echo 1 > "$F/fw/veh.gear.park"; at_s 50120; wk >/dev/null; check "... P again: home Wi-Fi not started for it" "off no" "$(home_on) $(yn test -f "$WS/manual")"
echo - > "$F/fw/veh.gear.park"; echo "$(bootnow) 0" > "$WS/manual"; bootnow > "$WS/mode"; wst SCANNING; at_s 50130; wk >/dev/null
check "a gear that can't be read: not searching, but the request stays" "waiting yes" "$(state) $(yn test -f "$WS/manual")"
echo 1 > "$F/fw/veh.gear.park"; at_s 50140; log=$(wk); has "... read again, in P: searching" "Connect now: home Wi-Fi searching again" "$log"
# as seen on a car: Android Auto on the second hotspot (channel 36), Connect now in P, the network joined on 2.4 GHz only.
# It was joined, then paused at once, and the phone dropped for a hotspot that came back on 36
seen_it() {   # home Wi-Fi joins on channel 1 while the projection hotspot is on 36
    printf 'bssid=aa:aa\nfreq=2412\nssid=Willows\nid=0\nwpa_state=COMPLETED\n' > "$F/fw/wpa.status"; echo "chanspec 0x1001 channel 1 width 20 band 2.4" > "$F/fw/chanspec"; }
off36() { verb ap2 down >/dev/null; rm -f "$F/fw/freqlist" "$F/fw/model_disc"; fresh_p; : > "$F/fw/model_disc"; }
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2412\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
off36; check "the projection hotspot on 36, home Wi-Fi not joined" 36 "$(cat "$F/fw/hapd.ch")"
at_s 50200; verb now 5 >/dev/null; rm -f "$F/fw/model_disc"; wk >/dev/null; : > "$F/fw/model_disc"; seen_it; g0=$(cat "$A2/gen"); at_s 50210; log=$(wk)
has "Connect now in P, joined on 2.4 GHz only: home Wi-Fi stays, the hotspot shares its channel" "so home Wi-Fi stays and the hotspot shares its channel" "$log"
hasnt "... not paused" "home Wi-Fi paused" "$log"
check "... the hotspot on channel 1, after one restart" "1 $((g0 + 1))" "$(cat "$F/fw/hapd.ch") $(cat "$A2/gen")"
at_s 50220; log=$(wk); at_s 50230; log=$log$(wk)
check "... checks later: up, nothing moved again" "up on 1 $((g0 + 1))" "$(state) $(home_on) $(cat "$F/fw/hapd.ch") $(cat "$A2/gen")"
hasnt "... never taken for driving" "driving" "$log"
echo 0 > "$F/fw/veh.gear.park"; at_s 50240; log=$(wk)
has "... out of P: the projection hotspot back to 5 GHz for the drive" "driving: the projection hotspot back to 5 GHz (it was on channel 1" "$log"
check "... on 36" 36 "$(cat "$F/fw/hapd.ch")"
g0=$(cat "$A2/gen"); at_s 50250; wk >/dev/null; at_s 50260; wk >/dev/null
check "... once, home Wi-Fi not searching" "$g0 waiting" "$(cat "$A2/gen") $(state)"
joins() { off36; at_s $1; verb now 5 >/dev/null; rm -f "$F/fw/model_disc"; wk >/dev/null; : > "$F/fw/model_disc"; seen_it; at_s $(($1 + 10)); }
joins 50300; echo - > "$F/fw/veh.gear.park"
has "a gear that can't be read is driving: home Wi-Fi paused" "home Wi-Fi paused" "$(wk)"
# driving, joined on 2.4 GHz with no 5 GHz side: paused, and the hotspot never touched (it's on its own channel already)
joins 50400; echo 0 > "$F/fw/veh.gear.park"; hp=$(cat "$A2/hostapd.pid"); g0=$(cat "$A2/gen"); log=$(wk)
has "out of P as it joins on 2.4 GHz: home Wi-Fi paused" "home Wi-Fi paused" "$log"
check "... the hotspot not restarted, so no phone dropped" "yes yes $g0 36" "$(yn kill -0 "$hp") $(yn test "$(cat "$A2/hostapd.pid")" = "$hp") $(cat "$A2/gen") $(cat "$F/fw/hapd.ch")"
hasnt "... nor said to follow" "follows" "$log"
# its 5 GHz side is on the hotspot's own channel: moved there, nothing to follow
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2412\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\naa:02\t5180\t-60\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
joins 50500; : > "$F/fw/model_cs"; g0=$(cat "$A2/gen"); log=$(wk)
has "in P, joined on 2.4 GHz with a 5 GHz side on 36: home Wi-Fi moved there" "projection: home Wi-Fi moved to 5 GHz for the hotspot" "$log"
check "... the hotspot not restarted" "$g0 36" "$(cat "$A2/gen") $(cat "$F/fw/hapd.ch")"
rm -f "$F/fw/model_cs" "$F/fw/model_disc" "$F/fw/scan5" "$F/fw/freqlist"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
# the hotspot's addresses against the home network's: chosen to stay clear of it, and kept for the boot
cp "$F/fw/a2.addr" "$F/fw/a2.addr.p"; cp "$F/fw/a2.route" "$F/fw/a2.route.p"
homeis() {   # home Wi-Fi joined: gateway, network, its address/prefix
    wst COMPLETED; printf 'default via %s dev wlan0\n%s dev wlan0  proto kernel  scope link  src %s\n' "$1" "$2" "${3%/*}" | tee "$F/fw/a2.show" > "$F/fw/a2.route"
    printf '    inet %s brd 1.2.3.255 scope global wlan0\n' "$3" > "$F/fw/a2.addr"; }
nohome() { : > "$F/fw/a2.addr"; : > "$F/fw/a2.route"; }
subnow() { cat "$A2/subnet"; }
ifis() { sed 's/.*"iface": "\([a-z0-9]*\)".*/\1/' "$PUB2"; }
newboot() {   # the head unit restarts: what the last boot kept is there, the hotspot isn't
    verb ap2 down >/dev/null; nohome; echo "$1" > "$X/proc/sys/kernel/random/boot_id"; bootnow | tee "$A2/hooks" > "$A2/pids.boot"; rm -f "$A2/proptx.was"; echo 1 > "$F/fw/proptx"; fresh_p; }
b0=$(bootnow) at=50600; rm -f "$A2/homenets" "$A2/used"; newboot boot-n1
check "no home network known: not the stock 192.168.0.x, which many routers use" 192.168.77 "$(subnow)"
g0=$(cat "$A2/gen"); at_s 50600; verb now 5 >/dev/null; wk >/dev/null; homeis 192.168.1.1 192.168.0.0/23 192.168.1.50/23; at_s 50610; log=$(wk)
check "a /23 home network on 192.168.0.x: up beside it, the hotspot not touched" "up $g0 192.168.77" "$(state) $(cat "$A2/gen") $(subnow)"
hasnt "... nothing said to move" "hotspot moves" "$log"
check "... 192.168.0.x remembered, and no more than that" 192.168.0 "$(cat "$A2/homenets")"
# a /23 whose second half is the hotspot's: only its real prefix shows it
newboot boot-n2; g0=$(cat "$A2/gen"); hp=$(cat "$A2/hostapd.pid"); at_s 50600; verb now 5 >/dev/null; wk >/dev/null; homeis 192.168.76.1 192.168.76.0/23 192.168.76.50/23; : > "$F/fw/wpa.cmds"; at_s 50610; log=$(wk)
has "a /23 that covers the hotspot's: said in plain words" "home Wi-Fi uses the same addresses as the hotspot (192.168.77.x)" "$log"
has "... what to do" "To move the hotspot now: hmgapid wifi move" "$log"
check "... the hotspot not moved nor restarted" "$g0 192.168.77 yes" "$(cat "$A2/gen") $(subnow) $(yn kill -0 "$hp")"
check "... home Wi-Fi left, nothing routed to it" "yes paused no" "$(yn grep -qx DISCONNECT "$F/fw/wpa.cmds") $(state) $(yn test -f "$WS/lease")"
has "... wifi.json says why" '"clash": true' "$(pub)"
wst DISCONNECTED; : > "$F/fw/wpa.cmds"; at_s 50620; log=$(wk); at_s 50630; log=$log$(wk); echo 0 > "$F/fw/veh.gear.park"; at_s 50640; log=$log$(wk); echo 1 > "$F/fw/veh.gear.park"; at_s 50650; log=$log$(wk)
check "... it stays off, in P and after a drive, said once" "paused  " "$(state) $(cmds) $(echo "$log" | grep 'same addresses' || true)"
out=$(verb now 5) && r=0 || r=$?; has "... Connect now: refused, with what to do" "restart the head unit and both work" "$out"; check "... exit 1" 1 $r
wst COMPLETED; at_s 50660; wk >/dev/null; check "... joined again by itself: off again" "yes paused $g0" "$(yn grep -qx DISCONNECT "$F/fw/wpa.cmds") $(state) $(cat "$A2/gen")"
verb ap2 down >/dev/null; verb ap2 up projection >/dev/null
check "... the hotspot stopped and started in the same boot: the same address" 192.168.77 "$(subnow)"
# the next boot knows
newboot boot-n3; check "after a restart: the hotspot clear of that network from the start" 172.20.77 "$(subnow)"
g0=$(cat "$A2/gen"); at_s 50600; verb now 5 >/dev/null; wk >/dev/null; homeis 192.168.76.1 192.168.76.0/23 192.168.76.50/23; at_s 50610; log=$(wk)
check "... home Wi-Fi joins: up, nothing moved" "up $g0 172.20.77" "$(state) $(cat "$A2/gen") $(subnow)"
hasnt "... wifi.json without the clash" clash "$(pub)"
# a /16 covers two of them; the owner asks for the move
rm -f "$A2/homenets"; newboot boot-n4; check "(a fresh start)" 192.168.77 "$(subnow)"
out=$(verb move) && r=0 || r=$?; check "wifi move with nothing to move: refused" "1 nothing to move: home Wi-Fi and the hotspot don't use the same addresses" "$r $out"
g0=$(cat "$A2/gen"); at_s 50600; verb now 5 >/dev/null; wk >/dev/null; homeis 192.168.0.1 192.168.0.0/16 192.168.4.50/16; at_s 50610; wk >/dev/null
check "a /16 home network: home Wi-Fi waits" "paused $g0 192.168.77" "$(state) $(cat "$A2/gen") $(subnow)"
wst DISCONNECTED; nohome; out=$(verb move); has "the owner asks for the move: what it costs" "may not connect until the head unit restarts" "$out"
: > "$F/fw/wpa.cmds"; at_s 50620; log=$(wk)
check "... the hotspot moves, clear of all of it" "172.20.77 yes" "$(subnow) $(yn test "$(cat "$A2/gen")" != "$g0")"
has "... home Wi-Fi searching again" RECONNECT "$(cmds)"
homeis 192.168.0.1 192.168.0.0/16 192.168.4.50/16; g0=$(cat "$A2/gen"); at_s 50630; wk >/dev/null
check "... and up beside it" "up $g0 172.20.77" "$(state) $(cat "$A2/gen") $(subnow)"
# used, stopped, and home Wi-Fi joined meanwhile on its addresses: the address first
rm -f "$A2/homenets"; newboot boot-n6; at_s 50600; wk >/dev/null; verb ap2 down >/dev/null; bootnow > "$WS/mode"; : > "$F/fw/client"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; homeis 192.168.77.1 192.168.77.0/24 192.168.77.50/24
out=$(verb ap2 up projection); check "the hotspot again after home Wi-Fi joined on its addresses: the same one" 192.168.77 "$(subnow)"
has "... home Wi-Fi gives way, said" "home Wi-Fi uses the same addresses" "$out"
printf '192.168.0\n192.168.77\n172.20.77\n10.247.77\n' > "$A2/homenets"; newboot boot-n7
check "every one met at home: the first that's free now" 192.168.77 "$(subnow)"
# the car's own hotspot ran first in this boot, ap2 mode switched on later: its address is kept
verb ap2 down >/dev/null; rm -f "$A2/homenets" "$A2/used" "$AL/wifi_ap2" "$WS/mode"; printf '    inet 192.168.0.1/24 brd 192.168.0.255 scope global wlan0\n' > "$F/fw/a2.addr"; at_s 50700; wk >/dev/null
nohome; : > "$AL/wifi_ap2"; verb ap2 up projection >/dev/null; check "ap2 mode switched on after the car's own hotspot ran: the same address this boot" 192.168.0 "$(subnow)"
rl=$X/proc/sys/net/ipv4/conf/wlan0; mv "$rl" "$rl.gone"; verb down > "$F/fw/down.out" 2>&1 || true; mv "$rl.gone" "$rl"
hasnt "home Wi-Fi off with wlan0 already gone (a shutdown): no shell error in the log" route_localnet "$(cat "$F/fw/down.out")"
newboot boot-n8; check "... after the restart: clear of the common ones" 192.168.77 "$(subnow)"
# DHCP's stdin: Android's dnsmasq waits on it too, so it must be silent (a named pipe stands in for the unit's /proc/self/fd/0)
verb ap2 down >/dev/null; mkdir -p "$X/proc/self/fd"; mkfifo "$X/proc/self/fd/0"; : > "$F/fw/dns.look"; verb ap2 up projection >/dev/null
n=0; while [ ! -s "$F/fw/dns.stdin" ] && [ $n -lt 80 ]; do sleep 0.1; n=$((n + 1)); done
check "DHCP on tether: nothing to read on its stdin, and no end either (it used a whole CPU core)" silent "$(cat "$F/fw/dns.stdin" 2>/dev/null)"
dp=$(cat "$A2/dnsmasq.pid"); has "... dnsmasq.pid is dnsmasq's own" dnsmasq "$(ps -p "$dp" -o command=)"
g0=$(cat "$A2/gen"); wk >/dev/null; check "... so the next check leaves it alone" "$dp $g0" "$(cat "$A2/dnsmasq.pid") $(cat "$A2/gen")"
verb ap2 down >/dev/null; sleep 0.5; check "... gone with the hotspot" no "$(yn kill -0 "$dp")"
rm -f "$F/fw/dns.look" "$X/proc/self/fd/0"; rmdir "$X/proc/self/fd" "$X/proc/self"
verb ap2 down >/dev/null; rm -f "$A2/homenets" "$A2/used" "$A2/clashed" "$A2/paused"; echo "$b0" > "$X/proc/sys/kernel/random/boot_id"; bootnow > "$A2/hooks"
mv "$F/fw/a2.addr.p" "$F/fw/a2.addr"; mv "$F/fw/a2.route.p" "$F/fw/a2.route"
# Back
verb ap2 down >/dev/null; fresh_p; verb now 0 >/dev/null; wk >/dev/null; wst COMPLETED; at_s 50110; wk >/dev/null
check "Connect now without a limit: up" up "$(state)"
hp=$(cat "$A2/hostapd.pid"); : > "$F/fw/wpa.cmds"; out=$(verb back)
has "Back in ap2 mode, the car on: home Wi-Fi goes off" "home Wi-Fi goes off within a few seconds" "$out"
at_s 50112; log=$(wk)
check "... it does" "DISCONNECT  waiting off" "$(cmds) $(state) $(home_on)"
hasnt "... wifi.json: no longer on" '"on"' "$(pub)"
check "... the projection hotspot kept" "yes yes" "$(yn kill -0 "$hp") $(yn test "$(cat "$A2/hostapd.pid")" = "$hp")"
: > "$F/fw/wpa.cmds"; at_s 50122; wk >/dev/null; at_s 50132; wk >/dev/null
check "... and stays off" " off" "$(cmds) $(home_on)"
fresh_p; verb now 5 >/dev/null; wk >/dev/null; wst SCANNING; verb back >/dev/null; wk >/dev/null
check "Back while it's still searching: off too" "waiting off" "$(state) $(home_on)"
verb now 5 >/dev/null; wk >/dev/null
check "... and Connect now again: on" on "$(home_on)"
park; out=$(verb back); wk >/dev/null
has "Back with the car off: said that it stays on" "the car is off, so home Wi-Fi stays on" "$out"
check "... it does" on "$(home_on)"
# the minutes
fresh_p; at_s 51000; verb now 5 >/dev/null; wk >/dev/null; wst SCANNING; at_s 51290; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "ap2 mode, 4:50 of 5 minutes: still searching" "searching on" "$(state) $(home_on)"
: > "$F/fw/wpa.cmds"; at_s 51301; log=$(wk)
check "... the minutes up: off" "DISCONNECT  waiting off" "$(cmds) $(state) $(home_on)"
has "... and said so" "the minutes are up: home Wi-Fi off" "$log"
fresh_p; at_s 51400; verb now 5 >/dev/null; wk >/dev/null; wst COMPLETED; at_s 51410; wk >/dev/null; park
at_s 51800; wk >/dev/null; at_s 51810; wk >/dev/null
check "the minutes up with the car off by then: it stays (home Wi-Fi's own time)" on "$(home_on)"
# networks, home Wi-Fi searching: straight into the running client
fresh_p; verb now 5 >/dev/null; wk >/dev/null; wst SCANNING; : > "$F/fw/wpa.cmds"; : > "$F/fw/args.log"
rc=0; out=$(HMGAPI_WIFI_PSK=newhome-key-1 verb join NewHome) || rc=$?
check "ap2 mode, home Wi-Fi on, the car on: a network added" "0 saved: NewHome" "$rc $out"
check "... the running client has it, on" "1|NewHome|newhome-key-1|WPA-PSK|1" "$(grep NewHome "$F/fw/nets")"
has "... the file too" 'psk="newhome-key-1"' "$(cat "$NET")"
check "... and it's looked for" "RECONNECT " "$(cmds)"
rc=0; out=$(HMGAPI_WIFI_PSK=newhome-key-2 verb join NewHome) || rc=$?
check "... its key corrected: the same network, tried again at once" "0 1|NewHome|newhome-key-2|WPA-PSK|1 DISABLE_NETWORK 1" "$rc $(grep NewHome "$F/fw/nets") $(grep DISABLE "$F/fw/wpa.cmds")"
check "... once in the file" "1 1" "$(grep -c 'ssid="NewHome"' "$NET") $(grep -c 'psk="newhome-key-2"' "$NET")"
hasnt "... no key in a command line, a log or the answer" "newhome-key" "$(cat "$F/fw/args.log" "$F/fw/wpa.cmds" "$F/fw/apps.log") $out"
rc=0; out=$(verb forget NewHome) || rc=$?
check "... forgotten: gone from the client and the file" "0 forgotten: NewHome 0 0" "$rc $out $(grep -c NewHome "$F/fw/nets" || true) $(grep -c NewHome "$NET" || true)"
check "... never RECONFIGURE or SAVE_CONFIG" "" "$(grep -e RECONFIGURE -e SAVE_CONFIG "$F/fw/wpa.cmds" || true)"
rc=0; out=$(HMGAPI_WIFI_PSK= verb join OpenCafe) || rc=$?
check "... an open network: without a key" "0 1|OpenCafe||NONE|1" "$rc $(grep OpenCafe "$F/fw/nets")"
verb forget OpenCafe >/dev/null
# a new password for the network it's joined to: it leaves and joins again, so a connection after this is with the new one
wst COMPLETED; at_s 51815; wk >/dev/null; keep=$(cat "$NET"); netsk=$(cat "$F/fw/nets"); : > "$F/fw/wpa.cmds"
rc=0; out=$(HMGAPI_WIFI_PSK=willows-key-2 verb join Willows) || rc=$?
check "a new password for the network it's on: said that it reconnects" "0 saved: Willows
reconnecting: the car's Wi-Fi client tries it now, with this password only" "$rc $out"
check "... off, changed, on, and looked for" "DISABLE_NETWORK 0|SET_NETWORK 0 psk (hidden)|ENABLE_NETWORK 0|RECONNECT" "$(grep -x 'DISABLE_NETWORK 0\|SET_NETWORK 0 psk.*\|ENABLE_NETWORK 0\|RECONNECT' "$F/fw/wpa.cmds" | paste -sd'|' -)"
check "... the old connection is over at once" "SCANNING " "$(sed -n 's/^wpa_state=//p' "$F/fw/wpa.status") $(verb current)"
wst COMPLETED; check "... joined again: that's with the new one" "Willows 0|Willows|willows-key-2|WPA-PSK|1" "$(verb current) $(grep '^0|' "$F/fw/nets")"
: > "$F/fw/setnet.fail"; : > "$F/fw/wpa.cmds"; rc=0; out=$(HMGAPI_WIFI_PSK=willows-key-3 verb join Willows) || rc=$?; rm -f "$F/fw/setnet.fail"
check "... the client refuses the change: what a restart is needed for comes first on its line" "0 saved: Willows
after-restart: the car's Wi-Fi client didn't take it while running: it can join after a restart" "$rc $out"
check "... and it joins again as it was" "0|Willows|willows-key-2|WPA-PSK|1 RECONNECT " "$(grep '^0|' "$F/fw/nets") $(cmds)"
printf '%s\n' "$keep" > "$NET"; printf '%s\n' "$netsk" > "$F/fw/nets"
# ... with no Connect now running (joined while parked, the car on since): in P it has half a minute to be back
rm -f "$WS/manual"; wst COMPLETED; at_s 51900; wk >/dev/null; : > "$F/fw/wpa.cmds"
has "a new password for the network it's on, no request, the car on in P: tried" "reconnecting: " "$(HMGAPI_WIFI_PSK=willows-key-4 verb join Willows)"
at_s 51905; wk >/dev/null; at_s 51925; wk >/dev/null
check "... still looked for at the next checks" "searching no 0" "$(state) $(yn test -f "$A2/nosearch") $(grep -cx DISCONNECT "$F/fw/wpa.cmds" || true)"
at_s 51931; wk >/dev/null
check "... not back after half a minute: as when it's lost with the car on" "waiting yes" "$(state) $(yn test -f "$A2/nosearch")"
rm -f "$A2/nosearch"; wst COMPLETED; at_s 51990; wk >/dev/null; echo 0 > "$F/fw/veh.gear.park"; : > "$F/fw/wpa.cmds"
out=$(HMGAPI_WIFI_PSK=willows-key-5 verb join Willows); at_s 51995; wk >/dev/null
hasnt "... while driving: not said to be tried" "reconnecting:" "$out"
check "... it stays connected, the client has the new key for the next time" "up 0 0|Willows|willows-key-5|WPA-PSK|1" "$(state) $(grep -c DISABLE_NETWORK "$F/fw/wpa.cmds" || true) $(grep '^0|' "$F/fw/nets")"
# joined to one network, a new key for another: not said to be tried
echo 1 > "$F/fw/veh.gear.park"; HMGAPI_WIFI_PSK=attic-key-1 verb join Attic >/dev/null; out=$(HMGAPI_WIFI_PSK=attic-key-2 verb join Attic)
check "a new key for a network it isn't on, joined to another: saved, not said to be tried" "saved: Attic|Willows" "$out|$(verb current)"
verb forget Attic >/dev/null; rm -f "$A2/rejoin.t"; echo "$(bootnow) 99999" > "$WS/manual"
printf '%s\n' "$keep" > "$NET"; printf '%s\n' "$netsk" > "$F/fw/nets"
# joined to the network that's forgotten
wst COMPLETED; at_s 51820; wk >/dev/null; keep=$(cat "$NET"); echo "0 " > "$A2/freqlist.orig"; verb forget Willows >/dev/null
check "forget the network it's joined to: left, its band limit forgotten too" "SCANNING 0 no" "$(sed -n 's/^wpa_state=//p' "$F/fw/wpa.status") $(grep -c Willows "$F/fw/nets" || true) $(yn test -f "$A2/freqlist.orig")"
verb saved | while IFS= read -r n; do verb forget "$n" </dev/null >/dev/null; done; hp=$(cat "$A2/hostapd.pid"); : > "$F/fw/wpa.cmds"; wk >/dev/null
check "... the last network forgotten: the request ends as with Back, the projection hotspot kept" "DISCONNECT  waiting off no yes" "$(cmds) $(state) $(home_on) $(yn test -f "$WS/manual") $(yn kill -0 "$hp")"
printf '%s\n' "$keep" > "$NET"
# home Wi-Fi off, the client idle beside the hotspot: known at once, but not joined
fresh_p; wk >/dev/null; : > "$F/fw/wpa.cmds"; HMGAPI_WIFI_PSK=idle-key-123 verb join Idle >/dev/null
check "home Wi-Fi off (client idle): the network known at once, the client left idle" "1|Idle|idle-key-123|WPA-PSK|1 DISCONNECT " "$(grep Idle "$F/fw/nets") $(cmds)"
# a name outside ASCII: the client gives it in hex. Added when there's no other such; never taken for another
HMGAPI_WIFI_PSK=cafe-key-123 verb join 'Café' >/dev/null
check "a name with an accent: added" "2|Café|cafe-key-123|WPA-PSK|1" "$(grep Caf "$F/fw/nets")"
rc=0; out=$(verb forget 'Café') || rc=$?
has "... forgotten: from the file, and said that the running client keeps it until a restart" "after-restart: the car's Wi-Fi client still has it while it runs: gone after a restart" "$out"
check "... no other network touched" "0 Willows Idle Café" "$(grep -c 'Café' "$NET" || true) $(cut -d'|' -f2 "$F/fw/nets" | tr '\n' ' ' | sed 's/ $//')"
# the client refuses it: no half network left, and said
WL=$X/data/hmgapi/logs/hmgapi/wifi.log; mkdir -p "${WL%/*}"; : > "$WL"   # as hmgapid makes it for the keeper
: > "$F/fw/setnet.fail"; out=$(HMGAPI_WIFI_PSK=refused-key-1 verb join Refused || true); rm -f "$F/fw/setnet.fail"
check "the running client refuses a network: said, the answer only what the owner reads" "saved: Refused
after-restart: the car's Wi-Fi client didn't take it while running: it can join after a restart" "$out"
has "... and in the keeper's log" "a network saved, but the running Wi-Fi client didn't take it" "$(cat "$WL")"
rm -f "$WL"; : > "$F/fw/setnet.fail"; out=$(HMGAPI_WIFI_PSK=refused-key-1 verb join Refused || true); rm -f "$F/fw/setnet.fail"
check "... no log there (the keeper never ran): only said" "2 no" "$(echo "$out" | grep -c .) $(yn test -f "$WL")"
check "... nothing half-made left in it" "0 3" "$(grep -c Refused "$F/fw/nets" || true) $(grep -c . "$F/fw/nets")"
verb forget Refused >/dev/null; verb forget Idle >/dev/null
# the client running but not answering: refused, nothing changed
keep=$(cat "$NET"); : > "$F/fw/wpa.silent"; rc=0; out=$(HMGAPI_WIFI_PSK=silent-key-1 verb join Silent) || rc=$?
check "the client isn't answering: refused" "1 not saved: the car's Wi-Fi client isn't answering: try again in a few seconds" "$rc $out"
rc=0; out=$(verb forget Willows) || rc=$?; rm -f "$F/fw/wpa.silent"
check "... forget too, the file as it was" "1 yes" "$rc $(yn test "$(cat "$NET")" = "$keep")"
# ---- ap2 mode, the car on, in P, with the projection hotspot on home Wi-Fi's own 2.4 GHz channel: Back and the end of
# the minutes leave it alone (it was restarted for "driving", still in P)
b0=$(bootnow); cp "$F/fw/a2.addr" "$F/fw/a2.addr.p"; cp "$F/fw/a2.route" "$F/fw/a2.route.p"
printf 'bssid / frequency / signal level / flags / ssid\naa:01\t2412\t-55\t[WPA2-PSK-CCMP][ESS]\tWillows\n' > "$F/fw/scan5"
joins 52000; wk >/dev/null; hp=$(cat "$A2/hostapd.pid"); g0=$(cat "$A2/gen")
check "(the projection hotspot on home Wi-Fi's channel 1, in P)" "1 up" "$(cat "$F/fw/hapd.ch") $(state)"
verb back >/dev/null; at_s 52012; log=$(wk); at_s 52022; log=$log$(wk); at_s 52032; log=$log$(wk)
check "Back in P with the hotspot on 2.4 GHz: home Wi-Fi off, the hotspot not touched" "waiting off 1 $g0 yes" "$(state) $(home_on) $(cat "$F/fw/hapd.ch") $(cat "$A2/gen") $(yn kill -0 "$hp")"
hasnt "... not taken for driving" "driving" "$log"
echo 0 > "$F/fw/veh.gear.park"; at_s 52042; log=$(wk)
has "... out of P: to 5 GHz then" "driving: the projection hotspot back to 5 GHz (it was on channel 1" "$log"
check "... on 36" 36 "$(cat "$F/fw/hapd.ch")"
joins 52100; wk >/dev/null; hp=$(cat "$A2/hostapd.pid"); g0=$(cat "$A2/gen"); at_s 52401; log=$(wk); at_s 52411; log=$log$(wk)
has "the minutes up in P with the hotspot on 2.4 GHz: home Wi-Fi off" "the minutes are up: home Wi-Fi off" "$log"
check "... the hotspot not touched" "off 1 $g0 yes" "$(home_on) $(cat "$F/fw/hapd.ch") $(cat "$A2/gen") $(yn kill -0 "$hp")"
rm -f "$F/fw/model_disc" "$F/fw/scan5" "$F/fw/freqlist"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"
# an address clash lasts as long as the hotspot does
clash() {   # home Wi-Fi asked for in P, on the hotspot's own addresses (192.168.77.x)
    rm -f "$A2/homenets" "$A2/used"; newboot "$1"; at_s 50600; verb now 5 >/dev/null; wk >/dev/null; homeis 192.168.77.1 192.168.77.0/24 192.168.77.50/24; at_s 50610; wk >/dev/null
    : > "$F/fw/model_disc"; wst DISCONNECTED; : > "$F/fw/wpa.cmds"; }
clash boot-c1; check "(home Wi-Fi on the hotspot's addresses: off)" "paused 192.168.77" "$(state) $(subnow)"
rc=0; out=$(verb use Willows) || rc=$?
check "... a network chosen then: refused as Connect now is, the request running or not" "1 your home network uses the same addresses as the car's hotspot" "$rc ${out%%:*}"
verb back >/dev/null; at_s 50620; wk >/dev/null; verb ap2 down >/dev/null; rm -f "$A2/asked"; park; at_s 50700; wk >/dev/null; at_s 50710; wk >/dev/null
check "the hotspot stopped, the car off: home Wi-Fi joins, nothing overlaps any more" "COMPLETED up" "$(sed -n 's/^wpa_state=//p' "$F/fw/wpa.status") $(state)"
hasnt "... wifi.json without the clash" clash "$(pub)"
inp; out=$(verb now 5) && r=0 || r=$?; check "... Connect now not refused" 0 $r
out=$(verb ap2 up projection)
check "... the hotspot started again: on its own addresses, home Wi-Fi gives way first" "192.168.77 DISCONNECTED" "$(subnow) $(sed -n 's/^wpa_state=//p' "$F/fw/wpa.status")"
has "... on a channel of its own" "its own channel" "$out"
clash boot-c2; park; at_s 50620; wk >/dev/null; : > "$F/fw/wpa.cmds"; rm -f "$AL/wifi_ap2"; at_s 50630; log=$(wk); at_s 50640; wk >/dev/null
has "ap2 mode switched off after a clash, the car off" "ap2 mode off: the car's own hotspot again" "$log"
check "... home Wi-Fi joins" "yes up" "$(yn grep -qx RECONNECT "$F/fw/wpa.cmds") $(state)"
: > "$AL/wifi_ap2"
clash boot-c3; verb ap2 down >/dev/null; wst DISCONNECTED; : > "$F/fw/wpa.cmds"; rm -rf "$X/sys/class/net/tether"; : > "$F/fw/iface.refuse.tether"; : > "$F/fw/iface.refuse.wlan1"; for i in 1 2 3; do verb ap2 up projection >/dev/null || true; done; rm -f "$F/fw/iface.refuse".*
check "tether doesn't start after a clash (the car's own hotspot for this boot): home Wi-Fi on again" "yes COMPLETED" "$(yn test -f "$A2/fallback") $(sed -n 's/^wpa_state=//p' "$F/fw/wpa.status")"
check "... proptx back for the car's own hotspot" 1 "$(cat "$F/fw/proptx")"
rm -f "$A2/fallback" "$A2/failn" "$A2/failed" "$A2/failed.t"
# the network on the hotspot's addresses forgotten: nothing is in the way of another one
clash boot-c4; printf '0|Willows|new-willows-key|WPA-PSK|1\n1|Attic|attic-key-1|WPA-PSK|1\n' > "$F/fw/nets"; keep=$(cat "$NET")
verb forget Attic >/dev/null; out=$(verb now 5) && r=0 || r=$?; check "after a clash, another network forgotten: still off" 1 $r
: > "$F/fw/wpa.cmds"; verb forget Willows >/dev/null; printf '%s\n' "$keep" > "$NET"
check "... the one that clashed forgotten: the client looks again" "RECONNECT " "$(cmds)"
at_s 50620; wst SCANNING; nohome; wk >/dev/null; hasnt "... wifi.json without the clash" clash "$(pub)"
out=$(verb now 5) && r=0 || r=$?; check "... Connect now not refused" 0 $r
has "... its addresses still avoided at the next restart" 192.168.77 "$(cat "$A2/homenets")"
# the car's client joined by itself, home Wi-Fi not on: gives way too, and the hotspot stays put in this boot
rm -f "$A2/homenets" "$A2/used" "$F/fw/model_disc"; newboot boot-c5; homeis 192.168.77.1 192.168.77.0/24 192.168.77.50/24; : > "$F/fw/wpa.cmds"; at_s 50600; log=$(wk)
has "joined on the hotspot's addresses with home Wi-Fi off: said for what it is" "home Wi-Fi uses the same addresses as the hotspot" "$log"
check "... left, and remembered" "yes 192.168.77" "$(yn grep -qx DISCONNECT "$F/fw/wpa.cmds") $(cat "$A2/homenets")"
rm -rf "$X/sys/class/net/tether"; rm -f "$A2/heal.t"; at_s 50700; log=$(wk)
has "... tether rebuilt with that address still on wlan0" "the hotspot on tether rebuilt" "$log"
check "... on the same addresses" 192.168.77 "$(subnow)"
# a first setup (the option on) with a router on the hotspot's own addresses: met before the second hotspot ever ran, so that one starts clear of them
verb ap2 down >/dev/null; nohome; newunit boot-c5a; wk >/dev/null; verb now 5 >/dev/null; wk >/dev/null; homeis 192.168.77.1 192.168.77.0/24 192.168.77.50/24; at_s 5020; wk >/dev/null; wk >/dev/null
check "a first setup, the router on 192.168.77.x: joined, the second hotspot not on yet, the addresses remembered" "up boot-c5a off 192.168.77" "$(state) $(cat "$WS/joined") $(mode2) $(cat "$A2/homenets")"
newboot boot-c5b; at_s 50600; verb now 5 >/dev/null; wk >/dev/null; homeis 192.168.77.1 192.168.77.0/24 192.168.77.50/24; at_s 50610; wk >/dev/null
check "... after the restart: the hotspot on tether, on others, home Wi-Fi beside it" "on up tether 172.20.77" "$(mode2) $(state) $(ifis) $(subnow)"
verb ap2 down >/dev/null; rm -rf "$X/sys/class/net/tether"; : > "$F/fw/iface.refuse.tether"; newunit boot-c5c; wk >/dev/null; verb now 5 >/dev/null; wk >/dev/null; homeis 10.1.0.1 10.1.0.0/16 10.1.0.156/16; at_s 5020; wk >/dev/null
newboot boot-c5d; at_s 50600; wk >/dev/null
check "... a driver that refuses tether: on wlan1 after the restart, by itself, and published so" "on wlan1" "$(mode2) $(ifis)"
has "... ap2 status names it, and waits for nothing" "hotspot on wlan1 ENABLED" "$(verb ap2 status)"; hasnt "... (no line about a restart)" "second hotspot:" "$(verb ap2 status)"
# ap2 mode off, in the boot the keeper first started in: by hand it may still be tried, and the driver's proptx goes back after it
verb ap2 down >/dev/null; rm -rf "$X/sys/class/net/wlan1"; rm -f "$F/fw/iface.refuse.tether"; newunit boot-c5e; nohome; echo off > "$DEF"; rm -f "$A2/hooks" "$A2/proptx.was"; echo 1 > "$F/fw/proptx"; bootnow | tee "$A2/nohooks" > "$A2/late"
out=$(verb ap2 up projection); has "ap2 mode off, the keeper started late: ap2 up by hand still runs" "up: tether on" "$out"
check "... stopped: proptx back" "0 1" "$(cat "$F/fw/proptx") $(verb ap2 down >/dev/null; cat "$F/fw/proptx")"
rm -f "$DEF" "$AW" "$A2/homenets" "$A2/used" "$A2/nohooks" "$A2/late" "$A2/start"; bootnow > "$A2/hooks"; : > "$AL/wifi_ap2"
# the car's own hotspot still up on wlan0 (ap2 mode switched on since, no mod asks): Connect now moves it to tether
stockup() {   # its mode
    newboot "$1"; verb ap2 down >/dev/null; rm -f "$A2/homenets" "$A2/used" "$A2/asked" "$F/fw/client"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; echo $2 > "$F/fw/ap"
    printf '    inet 192.168.0.1/24 brd 192.168.0.255 scope global wlan0\n' > "$F/fw/a2.addr"; wst DISCONNECTED; at_s 50600; }
printf 'ssid=Kia_Hotspot_1\nkey=plain-key-1\nband=5\nchannel=149\nsource=hotspot\nsecurity=wpa2\n' > "$F/fw/plainconf"
stockup boot-c6 2; wk >/dev/null; nohome; verb now 5 >/dev/null; : > "$F/fw/wpa.cmds"; log=$(wk)
check "Connect now with the car's own projection hotspot on wlan0: the same on tether, its addresses kept" "off yes 2 192.168.0" "$(ap) $(yn test -f "$A2/active") $(cat "$A2/apmode") $(cat "$A2/subnet" 2>/dev/null)"
check "... home Wi-Fi looked for" "searching yes" "$(state) $(yn grep -qx RECONNECT "$F/fw/wpa.cmds")"
stockup boot-c7 1; wk >/dev/null; nohome; verb now 5 >/dev/null; wk >/dev/null
check "... the owner's own hotspot the same" "off yes 1" "$(ap) $(yn test -f "$A2/active") $(cat "$A2/apmode")"
rm -f "$F/fw/plainconf"
# Connect now with a phone on the hotspot and home Wi-Fi not in range: a search on every channel only now and then
scans() { grep '^SET freq_list' "$F/fw/wpa.cmds" | paste -sd'|' -; }
newboot boot-c8; wst SCANNING; at_s 53000; verb now 30 >/dev/null; : > "$F/fw/wpa.cmds"; log=$(wk)
check "Connect now with a phone on the hotspot: every channel searched first" "SET freq_list 5180|SET freq_list " "$(scans)"; : > "$F/fw/wpa.cmds"
at_s 53010; log=$log$(wk); check "... not found: after 10 s only the hotspot's channel" "SET freq_list 5180" "$(scans)"
for i in 53020 53030 53040 53050; do at_s $i; log=$log$(wk); done; hasnt "... for the rest of the minute" "SET freq_list |" "$(scans)|"
: > "$F/fw/wpa.cmds"; at_s 53060; log=$log$(wk); check "... every channel again a minute on" "SET freq_list " "$(scans)"
at_s 53071; log=$log$(wk); check "... for 10 s" "SET freq_list |SET freq_list 5180" "$(scans)"
check "... said once, still searching" "1 searching 0" "$(echo "$log" | grep -c 'looking for home Wi-Fi for about 10 s') $(state) $(echo "$log" | grep -c 'every channel again' || true)"
: > "$F/fw/wpa.cmds"; at_s 53240; log=$(wk); check "... still so in the fifth minute" "SET freq_list " "$(scans)"
: > "$F/fw/wpa.cmds"; at_s 53300; log=$(wk); at_s 53360; log=$log$(wk); at_s 53430; log=$log$(wk)
hasnt "... after 5 minutes only the hotspot's channel, for the rest of the request" "SET freq_list |" "$(scans)|"
check "... said once, the request still on" "1 searching on" "$(echo "$log" | grep -c 'not found in 5 minutes with a phone on the hotspot') $(state) $(home_on)"
verb now 30 >/dev/null; : > "$F/fw/wpa.cmds"; at_s 53440; wk >/dev/null; check "... Connect now again: starts over" "SET freq_list " "$(scans)"
echo 0 > "$F/fw/phones"; at_s 53460; wk >/dev/null; : > "$F/fw/wpa.cmds"; at_s 53750; wk >/dev/null; hasnt "... after 5 minutes with no phone on it: every channel" "SET freq_list 5180" "$(scans)"
: > "$F/fw/wpa.cmds"; echo 1 > "$F/fw/phones"; at_s 53760; wk >/dev/null; echo 0 > "$F/fw/phones"; at_s 53770; wk >/dev/null
check "... no phone on it any more: every channel, all the time" "SET freq_list 5180|SET freq_list " "$(scans)"
rm -f "$F/fw/phones"; park; : > "$F/fw/wpa.cmds"; at_s 53780; wk >/dev/null; at_s 53790; wk >/dev/null
check "... nor limited with the car off" "" "$(scans)"
# one keeper all along: the network's gateway it keeps in memory goes with Back
sed -e 's/do keep; done; exit 0$/do keep; [ ! -f "$FW\/step.$_k" ] || . "$FW\/step.$_k"; done; exit 0/' "$D/state/wifi.sh.n" > "$D/state/wifi.sh.s"
newboot boot-c9; homeis 10.1.0.1 10.1.0.0/16 10.1.0.156/16; bootnow > "$WS/mode"; echo "$(bootnow) 0" > "$WS/manual"; at_s 50600
echo 'state1=$(cat $PUB); rm -f $W/manual; echo "$(boot) Back" > $W/ended' > "$F/fw/step.1"
echo 'echo "$(boot) 0" > $W/manual; : > $FW/a2.show' > "$F/fw/step.2"   # Connect now again: joined, but no address yet
HMGAPI_TEST_ROOT=$X KEEPS=4 PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.s" > "$F/fw/steps.out" 2>&1; rm -f "$F/fw"/step.*
check "Back, then joined again with no address yet: not up through the last network's gateway" "searching on no" "$(state) $(home_on) $(yn test -f "$WS/lease")"
# an update in the same boot, from a keeper that kept no note of the hotspot's addresses: a phone's lease says them
newboot boot-c10; verb ap2 down >/dev/null; rm -f "$A2/used"; echo "1766900000 02:00:00:00:00:01 192.168.0.17 phone *" > "$A2/leases"; wk >/dev/null; verb ap2 up projection >/dev/null
check "a new keeper in the same boot: the hotspot on the addresses it had" 192.168.0 "$(subnow)"
verb ap2 down >/dev/null; rm -f "$A2/used"; echo "1766900000 02:00:00:00:00:01 192.168.0.17 phone *" > "$A2/leases"; bootnow > "$A2/move"; echo boot-c11 > "$X/proc/sys/kernel/random/boot_id"; wk >/dev/null
check "... a restart since: neither that nor a move asked for before it counts" "no no no" "$(yn test -s "$A2/leases") $(yn test -f "$A2/used") $(yn test -f "$A2/move")"
# the driver won't make "tether", and the keeper's own check finds out: the rest of that check, the clash, the move, a
# rebuild and the stops go by wlan1, and it's published before the network keeper looks (a2fwnow)
pif() { sed 's/.*"state": \([0-9]*\), "iface": "\([a-z0-9]*\)".*/\2 \1/' "$PUB2"; }
noiface() { verb ap2 down >/dev/null; rm -rf "$X/sys/class/net/tether" "$X/sys/class/net/wlan1"; rm -f "$A2/iface" "$A2/homenets" "$A2/used"; : > "$F/fw/a2.log"; }
nwl=; ipt -S WLIST_IN >/dev/null 2>&1 || { ipt -N WLIST_IN; nwl=1; }
newboot boot-i1; noiface; : > "$F/fw/iface.refuse.tether"; bootnow > "$A2/asked"; bootnow > "$WS/mode"
cat > "$X/data/hmgapi/state/net.sh" <<EOF
while read -r l; do l=\${l#*'"iface": "'}; echo "\${l%%'"'*}"; done < "$PUB2" >> "$F/fw/net.if"
EOF
rm -f "$F/fw/net.if"
homeis 10.1.0.1 10.1.0.0/16 10.1.0.156/16; { cat "$F/fw/a2.addr"; echo "    inet 192.168.77.1/24 brd 192.168.77.255 scope global wlan1"; } > "$F/fw/a2.addr.up"; at_s 50600; log=$(wk)
has "tether refused in the keeper's own check: up on wlan1, said with that name" "projection hotspot on wlan1: " "$log"
hasnt "... its own address there isn't taken for a clash" "uses the hotspot's subnet" "$log"
check "... home Wi-Fi up beside it, published as on, on wlan1, on its channel" "up wlan1 13 36" "$(state) $(pif) $(cat "$F/fw/hapd.ch")"
check "... the network keeper's pass read wlan1" wlan1 "$(sed -n 1p "$F/fw/net.if")"
g0=$(cat "$A2/gen"); at_s 50700; log=$(wk); check "... the next check: nothing rebuilt, still on" "$g0 wlan1 13 0" "$(cat "$A2/gen") $(pif) $(echo "$log" | grep -c rebuil || true)"
rm -f "$F/fw/a2.addr.up"; [ -z "$nwl" ] || ipt -X WLIST_IN; rm -f "$X/data/hmgapi/state/net.sh"
homeis 192.168.77.1 192.168.77.0/24 192.168.77.50/24; at_s 50710; log=$(wk); check "home Wi-Fi on wlan1's addresses: gives way, the hotspot not touched" "paused $g0 192.168.77" "$(state) $(cat "$A2/gen") $(subnow)"
wst DISCONNECTED; nohome; : > "$F/fw/dhd.fail"; : > "$F/fw/a2.log"; verb move >/dev/null; at_s 50720; log=$(wk); rm -f "$F/fw/dhd.fail"
has "... the owner's move, on wlan1 too" "the hotspot on wlan1 is back on its new subnet" "$log"
check "... on, elsewhere" "172.20.77 wlan1 13" "$(subnow) $(pif)"
check "... the driver not asked for proptx again (it may refuse): still off" "0 0" "$(cat "$F/fw/proptx") $(grep -c 'dhd set proptx' "$F/fw/a2.log" || true)"
rm -rf "$X/sys/class/net/wlan1"; echo 1 > "$F/fw/proptx"; rm -f "$A2/heal.t"; at_s 50800; log=$(wk)
has "the driver reloaded: rebuilt on wlan1" "the hotspot on wlan1 rebuilt" "$log"; check "... on, with proptx off" "wlan1 13 0" "$(pif) $(cat "$F/fw/proptx")"
verb ap2 down >/dev/null; check "... the stop takes wlan1 down, proptx left off" "iface del wlan1|0" "$(grep '^iface del' "$F/fw/a2.log" | tail -1)|$(cat "$F/fw/proptx")"
# up on tether, and only the rebuild after a driver reload finds it refused
rm -f "$F/fw/iface.refuse.tether"; newboot boot-i2; at_s 50600; wk >/dev/null; : > "$F/fw/iface.refuse.tether"; rm -rf "$X/sys/class/net/tether" "$X/sys/class/net/wlan1"; rm -f "$A2/heal.t"; at_s 50700; log=$(wk)
has "tether refused only at a rebuild: on wlan1 from then" "the hotspot is on wlan1 this boot" "$log"; check "... published so" "wlan1 13" "$(pif)"
g0=$(cat "$A2/gen"); at_s 50800; wk >/dev/null; check "... not rebuilt again" "$g0 wlan1 13" "$(cat "$A2/gen") $(pif)"
# a wlan1 an older keeper left in this boot (the driver may refuse to take it away): used, not in the way
noiface; mkdir -p "$X/sys/class/net/wlan1"; echo 02:90:4c:91:22:33 > "$X/sys/class/net/wlan1/address"; out=$(verb ap2 up projection)
has "tether refused with a wlan1 left from before: on that one" "up: wlan1 on" "$out"; check "... not added a second time" "iface add wlan0 tether" "$(grep '^iface add' "$F/fw/a2.log" | paste -sd'|' -)"
# proptx back for the car's own hotspot at every way out of ap2 mode, also with no hotspot up
rm -f "$F/fw/iface.refuse.tether"; newboot boot-i3; at_s 50600; wk >/dev/null; verb ap2 down >/dev/null; rm -f "$A2/asked"; check "(stopped, still ap2 mode: proptx off)" 0 "$(cat "$F/fw/proptx")"
rm -f "$AL/wifi_ap2"; at_s 50610; wk >/dev/null; check "ap2 mode switched off with no hotspot up: proptx back" 1 "$(cat "$F/fw/proptx")"; : > "$AL/wifi_ap2"
badstart() { newboot "$1"; noiface; rm -f "$A2/asked" "$A2/had" "$A2/proptx.was"; echo 1 > "$F/fw/proptx"; : > "$F/fw/iface.refuse.tether"; : > "$F/fw/iface.refuse.wlan1"; verb ap2 up plain >/dev/null || true; rm -f "$F/fw/iface.refuse".*; }
printf 'ssid=Kia_Hotspot_1\nkey=plain-key-1\nband=5\nchannel=149\nsource=hotspot\nsecurity=wpa2\n' > "$F/fw/plainconf"
badstart boot-i4; check "(a start that failed: proptx off, nothing up)" "0 no no" "$(cat "$F/fw/proptx") $(yn test -f "$A2/active") $(yn test -f "$A2/had")"
verb ap2 down >/dev/null; check "... a stop then, still ap2 mode: left off" 0 "$(cat "$F/fw/proptx")"
rm -f "$AL/wifi_ap2"; at_s 50610; wk >/dev/null; check "... ap2 mode switched off: back" 1 "$(cat "$F/fw/proptx")"; : > "$AL/wifi_ap2"
badstart boot-i5; verb down >/dev/null; check "... the keeper stopping: back" 1 "$(cat "$F/fw/proptx")"
rm -f "$F/fw/plainconf"; verb ap2 hooks >/dev/null
# down and up again right after: the next hostapd starts only once the last one is gone (it holds tether and its control socket)
newboot boot-c13; verb ap2 down >/dev/null; echo 0.5 > "$F/fw/hostapd.slow"; verb ap2 up projection >/dev/null; hp=$(cat "$A2/hostapd.pid"); : > "$F/fw/a2.log"
out=$(verb ap2 down); check "ap2 down: hostapd gone when it's done, not only told to stop" no "$(yn kill -0 "$hp")"
hasnt "... not killed: it stopped by itself" killed "$out"
out=$(verb ap2 up projection) && r=0 || r=$?; check "... ap2 up right after: up" "0 yes" "$r $(yn kill -0 "$(cat "$A2/hostapd.pid" 2>/dev/null)")"
echo 60 > "$F/fw/hostapd.slow"; hp=$(cat "$A2/hostapd.pid")
has "a hostapd that doesn't stop: killed, said" "hostapd didn't stop by itself: killed" "$(verb ap2 down)"
out=$(verb ap2 up projection) && r=0 || r=$?; check "... ap2 up right after: up, no failed start" "0 no no" "$r $(yn kill -0 "$hp") $(yn test -f "$A2/failn")"
hasnt "... no second hostapd beside a running one" "seems to be in use" "$(cat "$F/fw/a2.log")"
hp=$(cat "$A2/hostapd.pid"); rm -rf "$X/sys/class/net/tether"; rm -f "$A2/heal.t"; at_s 50800; log=$(wk)
has "... a rebuild waits the same" "the hotspot on tether rebuilt" "$log"
rm -f "$F/fw/hostapd.slow"; kill -9 "$(cat "$A2/hostapd.pid")"; rm -f "$F/fw/hapd.up"; verb ap2 down >/dev/null
# the keeper stopped while it rebuilds the hotspot (its own lock held)
newboot boot-c12; : > "$F/fw/hostapd.stuck"; rm -rf "$X/sys/class/net/tether"; rm -f "$A2/heal.t"; at_s 50700
HMGAPI_TEST_ROOT=$X PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh" > "$F/fw/term.log" 2>&1 & kp=$!
n=0; while ! grep -q "needs rebuilding" "$F/fw/term.log" && [ $n -lt 300 ]; do sleep 0.1; n=$((n + 1)); done; kill -TERM $kp; wait $kp || true; rm -f "$F/fw/hostapd.stuck"
has "stopped in the middle of a rebuild: the hotspot handed back" "second hotspot down" "$(cat "$F/fw/term.log")"
check "... nothing left to hand back, no lock" "no no" "$(yn test -f "$A2/had") $(yn test -d "$A2/lock")"
verb ap2 down >/dev/null; rm -f "$A2/homenets" "$A2/used" "$A2/clashed" "$A2/paused" "$A2/asked"; echo "$b0" > "$X/proc/sys/kernel/random/boot_id"; bootnow > "$A2/hooks"
mv "$F/fw/a2.addr.p" "$F/fw/a2.addr"; mv "$F/fw/a2.route.p" "$F/fw/a2.route"
verb ap2 down >/dev/null; rm -f "$WS/manual" "$WS/ended" "$A2/nosearch" "$A2/paused" "$F/fw/nets" "$F/fw/a2.show"; : > "$F/fw/model_disc"; wst COMPLETED; sedi 's/^freq=.*/freq=2437/' "$F/fw/wpa.status"; echo "chanspec 0x1006 channel 6 width 20 band 2.4" > "$F/fw/chanspec"; bootnow > "$WS/mode"; echo "$ut" > "$X/proc/uptime"; park; wk >/dev/null
# ap2 mode switched off with the hotspot up: taken down at the next tick (no restart needed), told off
verb ap2 up projection >/dev/null; hp=$(cat "$A2/hostapd.pid")
rm -f "$AL/wifi_ap2"; out=$(wk)
has "ap2 mode switched off, the hotspot up: taken down, the car's own hotspot again" "ap2 mode off: the car's own hotspot again" "$out"
sleep 0.3; check "... hostapd gone, published off and stopped" "no off 11" "$(kill -0 "$hp" 2>/dev/null && echo yes || echo no) $(sed 's/.*"mode": "\([a-z]*\)".*"state": \([0-9]*\).*/\1 \2/' "$PUB2")"
# ap2 mode off: published off (the hooks stand aside)
wk >/dev/null
mv "$X/data/hmgapi/state/wifi.txt.ap2keep" "$X/data/hmgapi/state/wifi.txt"

# ---- searching on request (hmgapid wifi scan): the verb asks and waits, the keeper's next check does it
# asked <verb> [args]: the verb, one check of the keeper once it has asked, its answer in $out, exit code $r, the keeper's log $klog
asked() {
    rm -f "$WS/poke" "$T/asked.rc"
    ( set +e; verb "$@" > "$T/asked.out"; echo $? > "$T/asked.rc" ) & _p=$!
    while [ ! -f "$WS/poke" ] && kill -0 $_p 2>/dev/null; do sleep 0.05; done
    klog=; [ ! -f "$WS/poke" ] || klog=$(wk)
    wait $_p || true
    out=$(cat "$T/asked.out") r=$(cat "$T/asked.rc")
}
left() { ls "$WS/search" "$WS/search.on" "$A2/lock/pid" "$WS/mode" 2>/dev/null | grep -v '^$\|:$' || true; }   # what a search may not leave behind
two="2437	-61	[WPA2-PSK-CCMP][ESS]	Willows
5180	-70	[WPA2-PSK-CCMP][ESS]	Other"
echo home > "$X/data/hmgapi/state/wifi.txt"; rm -f "$F/fw/scan5" "$F/fw/neigh" "$HOLD" "$WS/manual" "$WS/mode" "$WS/seen" "$F/fw/client" "$F/fw/model_disc"
echo on > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; echo 1 > "$F/fw/veh.gear.park"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"
printf 'bssid=aa:aa\nfreq=2437\nssid=Willows\nid=0\nwpa_state=SCANNING\n' > "$F/fw/wpa.status"
# without ap2 mode, the car on, in P, nothing saved, no config file at all: the hotspot off, the client on, and both back
mv "$NET" "$NET.keep"; echo 2 > "$F/fw/ap"; : > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"
asked scan
check "scan, no saved network, no config file, the car on in P: the list" "0 $two" "$r $out"
check "... seen has it too" "$two" "$(verb seen)"
check "... the hotspot off, the client on, off again, the hotspot back in its mode" "stop|client on|client off|start 2" "$(grep -o 'stop\|client on\|client off\|start [12]' "$F/fw/apps.log" | paste -sd'|' -)"
check "... idle for the search, never joined" "DISCONNECT|SCAN|0" "$(grep -x 'DISCONNECT\|SCAN' "$F/fw/wpa.cmds" | paste -sd'|' -)|$(grep -c RECONNECT "$F/fw/wpa.cmds")"
check "... home Wi-Fi as before, nothing left behind" "waiting 2 " "$(state) $(ap) $(left)"
has "... said in the keeper's log" "the search for networks is over: the car's Wi-Fi client off, the hotspot back" "$klog"
hasnt "... no network's name there" "Willows" "$klog"
mv "$NET.keep" "$NET"
echo 1 > "$F/fw/ap"; asked scan
check "scan with the owner's own hotspot up: that one back" "0 1" "$r $(ap)"
# nobody tapped Scan (the app's page opening): the car's own hotspot isn't turned off for it, phone seen or not
for m in 1 2; do
    echo $m > "$F/fw/ap"; : > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"; asked scan quiet
    check "scan quiet, no phone seen, the car's own hotspot up (mode $m): exit 4, no search, the radio not touched" "4 0 $m||" \
        "$r $(grep -c -x SCAN "$F/fw/wpa.cmds" || true) $(ap)|$(grep -E 'stop|client|start' "$F/fw/apps.log" || true)|$(left)"
done
has "... and why" "turns the car's own Wi-Fi off for about half a minute" "$out"
rm -f "$WS/poke"; : > "$F/fw/wpa.cmds"; ( verb scan quiet > "$T/one.out" ) & p1=$!; ( verb scan > "$T/two.out" ) & p2=$!
while [ "$(ls "$WS/search" 2>/dev/null | grep -c '^[0-9]*$')" != 2 ]; do sleep 0.05; done
wk >/dev/null; wait $p1 $p2 || true
check "... with a tapped one at the same time: one search, its list for both" "1 $two $two" "$(grep -c -x SCAN "$F/fw/wpa.cmds") $(cat "$T/one.out") $(cat "$T/two.out")"
# a phone on the hotspot: asked first
echo 2 > "$F/fw/ap"; echo "192.168.0.9 lladdr aa:bb:cc:dd:ee:ff REACHABLE" > "$F/fw/neigh"; : > "$F/fw/apps.log"; asked scan
check "scan with a phone on the hotspot: exit 3" 3 "$r"
has "... and why" "a phone may be using the car's Wi-Fi: a search turns it off for about half a minute" "$out"
check "... the hotspot not touched" "2 " "$(ap) $(grep -E 'stop|client' "$F/fw/apps.log" || true)"
asked scan anyway
check "scan anyway: done, the hotspot back" "0 $two 2" "$r $out $(ap)"
rm -f "$F/fw/neigh"
# projection asked for the radio with the car off
echo adm > "$F/fw/veh.power"; echo "$(bootnow) 99999999 shut" > "$HOLD"; asked scan
check "scan while the radio is held for projection: exit 3" 3 "$r"
asked scan anyway
check "... anyway: done, still held, the hotspot back" "0 $two projection 2" "$r $out $(state) $(ap)"
rm -f "$HOLD"; echo on > "$F/fw/veh.power"
# refused
: > "$F/fw/apps.log"
echo 0 > "$F/fw/veh.gear.park"; asked scan anyway
check "scan out of P, anyway or not: refused" "1 shift to P first: HMG-API doesn't look for networks while driving" "$r $out"
rm "$F/fw/veh.gear.park"; asked scan
check "scan, no gear reading: refused" "1 HMG-API can't read the gear right now, so it doesn't look for networks: try again in a minute" "$r $out"
echo - > "$F/fw/veh.gear.park"; asked scan
check "... \"-\" the same" 1 "$r"
echo 1 > "$F/fw/veh.gear.park"; : > "$X/data/hmgapi/state/wifi.txt"; asked scan
check "scan, home Wi-Fi off: refused" "1 home Wi-Fi is off (HMG-API settings)" "$r $out"
echo home > "$X/data/hmgapi/state/wifi.txt"; rm "$F/fw/wifisvc"; asked scan
check "scan before Android's Wi-Fi is up: refused" "1 the car's Wi-Fi is still starting: try again in half a minute" "$r $out"
: > "$F/fw/wifisvc"
rm "$CLF"; asked scan; : > "$CLF"
check "scan, the car's Wi-Fi client not switched on yet (it needs applying): refused, as Connect now is" "1 home Wi-Fi is on, but the car's Wi-Fi client isn't yet" "$r ${out%%:*}"
mkdir -p "$AL"; : > "$AL/home_wifi"; mv "$X/data/hmgapi/state/wifi.txt" "$X/data/hmgapi/state/wifi.txt.on"; : > "$X/data/hmgapi/state/wifi.txt"; asked scan
mv "$X/data/hmgapi/state/wifi.txt.on" "$X/data/hmgapi/state/wifi.txt"; rm "$AL/home_wifi"
has "scan, home Wi-Fi just switched on: wait a moment, not \"it's off\"" "home Wi-Fi is on, but not set up yet" "$out"
asked scan whatever; check "scan: another word: usage" 2 "$r"
check "... the radio not touched by any of them" "" "$(grep -E 'stop|client' "$F/fw/apps.log" || true)"
# out of P in the middle
: > "$F/fw/scan.drive"; asked scan; rm "$F/fw/scan.drive"
check "out of P during the search: stopped, the hotspot back" "1 2 " "$r $(ap) $(left)"
has "... said" "shift to P first" "$out"
echo 1 > "$F/fw/veh.gear.park"
: > "$F/fw/on.drive"; : > "$F/fw/wpa.cmds"; asked scan; rm "$F/fw/on.drive"; echo 1 > "$F/fw/veh.gear.park"
check "out of P while the client comes on: no search at all, the hotspot back" "1 0 2 " "$r $(grep -c -x SCAN "$F/fw/wpa.cmds") $(ap) $(left)"
# failures: nothing left on or off
: > "$F/fw/client.fail"; asked scan; rm "$F/fw/client.fail"
check "the client doesn't start: said, the hotspot back" "1 the car's Wi-Fi client didn't start: try again, and if it stays like this restart the head unit|2 stopped " "$r $out|$(ap) $(cat "$F/fw/props/init.svc.wpa_supplicant") $(left)"
echo "$two" > "$WS/seen"; : > "$F/fw/scan.fail"; asked scan; rm "$F/fw/scan.fail"
check "no list from the client: failed, the last one kept, the hotspot back" "1 2 $two" "$r $(ap) $(verb seen)"
printf 'bssid / frequency / signal level / flags / ssid\n' > "$F/fw/scan5"; asked scan
check "nothing in range: exit 0, no lines" "0 |" "$r $out|$(verb seen)"
printf 'bssid / frequency / signal level / flags / ssid\naa:aa\t2437\t-61\t[ESS]\t\nbb:bb\t2412\t-50\t[ESS]\t\\x00\\x00\ncc:cc\t2412\t-50\t[ESS]\tEvil\\n5180\ndd:dd\t2462\t-40\t[ESS]\tCafe Guest\n' > "$F/fw/scan5"; asked scan
check "hidden networks and a name with a line break left out" "2462	-40	[ESS]	Cafe Guest" "$out"
rm -f "$F/fw/scan5"; echo 2 > "$F/fw/scan.busy"; asked scan
check "Android's own search running (FAIL-BUSY): after it" "0 $two" "$r $out"
echo 99 > "$F/fw/scan.busy"; asked scan; rm "$F/fw/scan.busy"
check "... it never ends: said, not an old list as if searched, the hotspot back" "1 the car's Wi-Fi is busy with a search of its own: try again in a few seconds|2 " "$r $out|$(ap) $(left)"
hasnt "... nor in the log" "searched for networks" "$klog"
: > "$F/fw/clientoff.fail"; asked scan
check "the client doesn't go off: the list all the same" "0 $two" "$r $out"
check "... still known as the search's, no hotspot start under it" "searching off yes" "$(state) $(ap) $([ -f "$WS/search.on" ] && echo yes || echo no)"
rm "$F/fw/clientoff.fail"; wk >/dev/null
check "... off at the next check, the hotspot back" "waiting 2 stopped " "$(state) $(ap) $(cat "$F/fw/props/init.svc.wpa_supplicant") $(left)"
# cut off in the middle: the keeper killed, a restart
midway() { echo "$(bootnow) hotspot 0" > "$WS/search.on"; bootnow > "$WS/mode"; echo 2 > "$WS/apmode"; rm -f "$F/fw/ap"; : > "$F/fw/client"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; }
midway; echo delay_mode > "$F/fw/veh.power"; echo 0 > "$F/fw/veh.parked"; rm -f "$WS/offsince"; wk >/dev/null
check "the keeper killed during a search, the car off by now: the hotspot back, the client off" "2 stopped " "$(ap) $(cat "$F/fw/props/init.svc.wpa_supplicant") $(left)"
midway; echo on > "$F/fw/veh.power"; bk=$(bootnow); echo boot-scan > "$X/proc/sys/kernel/random/boot_id"; wk >/dev/null
check "a restart during a search: the same" "2 stopped " "$(ap) $(cat "$F/fw/props/init.svc.wpa_supplicant") $(left)"
echo "$bk" > "$X/proc/sys/kernel/random/boot_id"
midway; verb down >/dev/null; wk >/dev/null
check "HMG-API's keeper taken down after that: the hotspot back" "2 stopped " "$(ap) $(cat "$F/fw/props/init.svc.wpa_supplicant") $(left)"
# two at once, and a caller that gave up
rm -f "$WS/poke"; : > "$F/fw/wpa.cmds"; ( verb scan > "$T/one.out" ) & p1=$!; ( verb scan anyway > "$T/two.out" ) & p2=$!
while [ "$(ls "$WS/search" 2>/dev/null | grep -c '^[0-9]*$')" != 2 ]; do sleep 0.05; done
wk >/dev/null; wait $p1 $p2 || true
check "two searches at once: one search, the same list for both" "1 $two $two" "$(grep -c -x SCAN "$F/fw/wpa.cmds") $(cat "$T/one.out") $(cat "$T/two.out")"
check "... nothing left behind" "" "$(left)"
printf '%s 1 \n' "$(bootnow)" > "$WS/search/123"; echo old > "$WS/search/77.out"; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "a request whose time is up: not done, cleared away" "0 " "$(grep -c -x SCAN "$F/fw/wpa.cmds" || true) $(left)"
printf '#!/bin/sh\nexec /bin/sleep 0.01\n' > "$F/bin/sleep"; chmod +x "$F/bin/sleep"
r=0; out=$(verb scan) || r=$?; rm -f "$F/bin/sleep"
check "the keeper doesn't get to it in 18 s: said, not done later" "1 the search takes longer than usual: try again in a few seconds|" "$r $out|$(left)"
# a unit so slow that who asked gave up before the search ended: the next request gets that list, the hotspot left on
late_one() { mkdir -p "$WS/search"; echo "$(bootnow) 99999999 " > "$WS/search/123"; : > "$F/fw/scan.gone"; wk >/dev/null; rm "$F/fw/scan.gone"; : > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"; }
at_s 40000; late_one; echo "192.168.0.9 lladdr aa:bb:cc:dd:ee:ff REACHABLE" > "$F/fw/neigh"
at_s 40050; asked scan
check "a search that ended after its caller gave up: the next request gets its list, a phone on the hotspot or not" "0 $two" "$r $out"
check "... with no second switch or search" "|0" "$(grep -E 'stop|client' "$F/fw/apps.log" || true)|$(grep -c -x SCAN "$F/fw/wpa.cmds" || true)"
rm "$F/fw/neigh"; asked scan
check "... once: the one after it searches again" "0 1" "$r $(grep -c -x SCAN "$F/fw/wpa.cmds")"
late_one; echo "$(bootnow) 99999999 " > "$WS/search/124"; wk >/dev/null
check "... also for one asked for just as it ended" "0 $two|0" "$(cat "$WS/search/124.rc") $(cat "$WS/search/124.out")|$(grep -c -x SCAN "$F/fw/wpa.cmds" || true)"
rm -f "$WS/search/"*; late_one; at_s 40200; asked scan
check "... not after a minute" "0 1" "$r $(grep -c -x SCAN "$F/fw/wpa.cmds")"
late_one; echo 0 > "$F/fw/veh.gear.park"; asked scan; echo 1 > "$F/fw/veh.gear.park"
check "... nor out of P" 1 "$r"
rm -f "$WS/search.late"
asked scan; asked scan
check "a search answered in time: the next one searches again" "0 no" "$r $([ -f "$WS/search.late" ] && echo yes || echo no)"
# joined, or searching already (Connect now): the client is on, nothing switched
echo "$(bootnow) 0" > "$WS/manual"; wk >/dev/null; : > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"
printf 'bssid=aa:aa\nfreq=2437\nssid=Willows\nid=0\nwpa_state=COMPLETED\n' > "$F/fw/wpa.status"
check "current: the network joined" Willows "$(verb current)"
asked scan
asked scan quiet; check "scan quiet while joined: the client is on, so the list" "0 $two" "$r $out"; : > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"; asked scan
check "scan while joined: the list, nothing switched, home Wi-Fi still on" "0 $two|0 0 yes" "$r $out|$(grep -c 'stop\|client\|start' "$F/fw/apps.log") $(grep -c -x DISCONNECT "$F/fw/wpa.cmds") $([ -f "$WS/mode" ] && echo yes || echo no)"
sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"; r=0; out=$(verb current) || r=$?
check "current: not joined: nothing, exit 0" "0 " "$r $out"
sedi 's/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"
verb back >/dev/null; wk >/dev/null
check "back: home Wi-Fi off, the hotspot back" "waiting 2" "$(state) $(ap)"
: > "$F/fw/client"; check "current: the car's own client joined, not home Wi-Fi's: nothing" "" "$(verb current)"; rm -f "$F/fw/client"

# ---- one chosen network (hmgapid wifi use): in the client's memory only, until the request ends
cp "$NET" "$NET.keep"; printf 'ctrl_interface=wlan0\n\nnetwork={\n\tssid="Willows"\n\tkey_mgmt=NONE\n}\nnetwork={\n\tssid="Cascadia"\n\tkey_mgmt=NONE\n}\n' > "$NET"; netwas=$(cat "$NET")
printf '0|Willows||NONE|1\n1|Cascadia||NONE|1\n2|Willows|willows-key|WPA-PSK|0\n' > "$F/fw/nets"   # as the client has them (one saved twice)
sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"
sel() { grep -E '^(SELECT|ENABLE|DISABLE|SET|REMOVE)_NETWORK [0-9a]|RECONFIGURE|SAVE_CONFIG' "$F/fw/wpa.cmds" | paste -sd'|' -; }
asked use Nowhere; check "use: a network that isn't saved: refused" "1 Nowhere isn't saved: add it first" "$r $out"
echo 0 > "$F/fw/veh.gear.park"; asked use Cascadia; check "use out of P: refused" 1 "$r"; echo 1 > "$F/fw/veh.gear.park"
check "... no request left" no "$([ -f "$WS/manual" ] || [ -f "$WS/use" ] && echo yes || echo no)"
: > "$F/fw/wpa.cmds"; at_s 50000; asked use Cascadia
check "use: started, home Wi-Fi on for 30 minutes" "0 connecting to Cascadia|searching off|$(bootnow) 51800" "$r $out|$(state) $(ap)|$(cat "$WS/manual")"
check "... that network and no other, in memory only" "SELECT_NETWORK 1" "$(sel)"
check "... the saved networks as they were" "$netwas" "$(cat "$NET")"
hasnt "... its name not in the keeper's log" Cascadia "$klog"
: > "$F/fw/wpa.cmds"; wk >/dev/null; check "... asked for once, not at every check" "" "$(sel)"
at_s 50100; asked use Willows
check "use another one: the running request's limit kept; one saved twice: both of it" "0 $(bootnow) 51800|SELECT_NETWORK 0|ENABLE_NETWORK 2" "$r $(cat "$WS/manual")|$(sel)"
: > "$F/fw/wpa.cmds"; asked scan
check "scan meanwhile: the choice stands" "0 $two|" "$r $out|$(sel)"
at_s 50200; verb now 10 >/dev/null; wk >/dev/null
check "Connect now after it: any saved network again" "ENABLE_NETWORK all|no" "$(sel)|$([ -f "$WS/use" ] && echo yes || echo no)"
verb now 0 >/dev/null; asked use Cascadia; : > "$F/fw/wpa.cmds"; verb now 0 >/dev/null
check "Connect now with no time limit, twice: the same request to look at" "$(bootnow) 0" "$(cat "$WS/manual")"
wk >/dev/null
check "... any saved network again all the same" "ENABLE_NETWORK all|no" "$(sel)|$([ -f "$WS/use" ] && echo yes || echo no)"
: > "$F/fw/wpa.cmds"; asked use Cascadia
check "... and a network chosen after it counts" "SELECT_NETWORK 1" "$(sel)"
: > "$F/fw/wpa.cmds"; verb now 999 >/dev/null || true; wk >/dev/null
check "a Connect now that's refused: the choice stands" "" "$(sel)"
verb back >/dev/null; wk >/dev/null
# the chosen network forgotten: the request was for that one, so it ends (the others were off in the client for it)
cp "$F/fw/nets" "$F/fw/nets.was"; asked use Cascadia; check "(use: the hotspot off for it)" "searching off" "$(state) $(ap)"
verb forget Willows >/dev/null; wk >/dev/null
check "another network forgotten: the request goes on" "searching off yes" "$(state) $(ap) $([ -f "$WS/use" ] && echo yes || echo no)"
printf '%s\n' "$netwas" > "$NET"; printf '0|Willows||NONE|0\n1|Cascadia||NONE|1\n' > "$F/fw/nets"; : > "$F/fw/wpa.cmds"; verb forget Cascadia >/dev/null; wk >/dev/null
check "the chosen one forgotten: the others usable again, the hotspot back at once" "waiting 2 no no|REMOVE_NETWORK 1|ENABLE_NETWORK all" "$(state) $(ap) $([ -f "$WS/use" ] && echo yes || echo no) $([ -f "$WS/manual" ] && echo yes || echo no)|$(sel)"
printf '%s\n' "$netwas" > "$NET"; mv "$F/fw/nets.was" "$F/fw/nets"
bootnow > "$WS/mode"; : > "$F/fw/client"; echo running > "$F/fw/props/init.svc.wpa_supplicant"; printf '\nnetwork={\n\tssid="Brandnew"\n\tkey_mgmt=NONE\n}\n' >> "$NET"
asked use Brandnew
check "use: saved, but the running client doesn't know it: said, nothing changed" "1 no" "$r $([ -f "$WS/use" ] && echo yes || echo no)"
has "... what to do, its first word fixed" "after-restart: Brandnew is saved, but the car's Wi-Fi client hasn't read it yet: restart the head unit" "$out"
rm -f "$WS/mode"; asked use Willows
check "use with the car's own client on: refused (HMG-API leaves it alone)" 1 "$r"
has "... why" "the car's own Wi-Fi is on" "$out"
rm -f "$F/fw/client"; echo stopped > "$F/fw/props/init.svc.wpa_supplicant"; echo 2 > "$F/fw/ap"; mv "$NET.keep" "$NET"

# ---- the same in ap2 mode
: > "$AL/wifi_ap2"; bootnow > "$A2/hooks"; rm -f "$A2/nohooks" "$A2/fallback" "$A2/failn" "$A2/had" "$A2/asked"; echo 0 > "$F/fw/phones"
rm -f "$F/fw/ap"; wk >/dev/null; : > "$F/fw/apps.log"; asked scan
check "ap2 mode, no hotspot, the client off: on for the search, off again" "0 $two|client on|client off|stopped " "$r $out|$(grep -o 'client on\|client off\|start [12]' "$F/fw/apps.log" | paste -sd'|' -)|$(cat "$F/fw/props/init.svc.wpa_supplicant") $(left)"
: > "$F/fw/clientoff.fail"; asked scan; rm "$F/fw/clientoff.fail"
check "... it doesn't go off: kept in mind" "0 yes" "$r $([ -f "$WS/search.on" ] && echo yes || echo no)"
wk >/dev/null; check "... off at the next check" "stopped " "$(cat "$F/fw/props/init.svc.wpa_supplicant") $(left)"
echo 1 > "$F/fw/ap"; : > "$F/fw/apps.log"; asked scan quiet; check "scan quiet, ap2 mode, but its hotspot isn't up and the client is off: nothing switched" "4 1|" "$r $(ap)|$(grep -E 'stop|client|start' "$F/fw/apps.log" || true)"; rm -f "$F/fw/ap"
verb ap2 up projection >/dev/null; hf=$(cat "$F/fw/hapd.freq"); hp=$(cat "$A2/hostapd.pid"); lim() { grep '^SET freq_list\|^SCAN$' "$F/fw/wpa.cmds" | paste -sd'|' -; }
check "ap2 mode, the hotspot up: the idle client limited to its channel" "$hf" "$(cat "$A2/scanlimit")"
: > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"; asked scan
check "scan: the list" "0 $two" "$r $out"
has "... the limit lifted for that one search, then back" "SET freq_list |SCAN|SET freq_list $hf" "$(lim)"
check "... the hotspot and the client left on, the limit on record, the lock free" "yes running $hf " "$(kill -0 "$hp" && echo yes) $(cat "$F/fw/props/init.svc.wpa_supplicant") $(cat "$A2/scanlimit") $(left)"
check "... nothing switched" "" "$(grep -E 'stop|client|start' "$F/fw/apps.log" || true)"
asked scan quiet; check "... scan quiet beside it: the same list, nothing switched" "0 $two|yes" "$r $out|$(kill -0 "$hp" && echo yes)$(grep -E 'stop|client|start' "$F/fw/apps.log" || true)"
: > "$F/fw/scan.fail"; : > "$F/fw/wpa.cmds"; asked scan; rm "$F/fw/scan.fail"
has "a search that fails: the limit back all the same" "SCAN|SET freq_list $hf" "$r $(lim)"
echo 1 > "$F/fw/phones"; : > "$F/fw/wpa.cmds"; asked scan
check "a phone on the hotspot: exit 3, no search" "3 0" "$r $(grep -c -x SCAN "$F/fw/wpa.cmds")"
has "... why" "a search can interrupt wireless CarPlay or Android Auto for a moment" "$out"
asked scan quiet; check "... scan quiet: the same" "3 0" "$r $(grep -c -x SCAN "$F/fw/wpa.cmds")"
asked scan anyway
check "... anyway: done, the hotspot still up" "0 $two yes" "$r $out $(kill -0 "$hp" && echo yes)"
echo 0 > "$F/fw/phones"
sleep 60 & other=$!; mkdir -p "$A2/lock"; echo $other > "$A2/lock/pid"; : > "$F/fw/wpa.cmds"; asked scan
check "the hotspot being started or stopped: not now, said" "1 the car's hotspot is starting or stopping: try again in a few seconds|0" "$r $out|$(grep -c -x SCAN "$F/fw/wpa.cmds")"
check "... the other's lock left alone" $other "$(cat "$A2/lock/pid")"
kill $other 2>/dev/null; wait $other 2>/dev/null || true; rm -rf "$A2/lock"
# the hooks' word still due (just after a restart)
up=$(cat "$X/proc/uptime"); at_s 60; mv "$A2/hooks" "$A2/hooks.keep"; rm -f "$A2/hookwait"; asked scan; mv "$A2/hooks.keep" "$A2/hooks"; echo "$up" > "$X/proc/uptime"
check "ap2 mode, the hooks not heard from yet: not now" "1 the car's Wi-Fi is still starting: try again in half a minute" "$r $out"
# a chosen network: beside the hotspot, and the others usable again once it's over, the client idle
: > "$F/fw/wpa.cmds"; asked use Willows
check "ap2 mode, use: joined beside the hotspot, that network only" "0 SELECT_NETWORK 0|ENABLE_NETWORK 2 yes" "$r $(sel) $(kill -0 "$hp" && echo yes)"
: > "$F/fw/wpa.cmds"; wk >/dev/null; wk 2 >/dev/null
check "... the car on, in P, not joined yet: still searching at the next checks" "searching 0 no" "$(state) $(grep -c -x DISCONNECT "$F/fw/wpa.cmds" || true) $([ -f "$A2/nosearch" ] && echo yes || echo no)"
# out of P before it joined: the request over, nothing started until the car is in P again
echo 0 > "$F/fw/veh.gear.park"; wk >/dev/null
check "... out of P, not joined: over, not searching" "waiting yes no" "$(state) $([ -f "$A2/nosearch" ] && echo yes || echo no) $([ -f "$WS/manual" ] && echo yes || echo no)"
: > "$F/fw/wpa.cmds"; wk 2 >/dev/null
check "... the other networks not enabled while driving" "" "$(sel)"
echo 1 > "$F/fw/veh.gear.park"; wk >/dev/null
check "... but once in P" "ENABLE_NETWORK all no" "$(sel) $([ -f "$WS/use" ] && echo yes || echo no)"
# chosen in P, out of P before the keeper's next check
sedi 's/^wpa_state=.*/wpa_state=COMPLETED/' "$F/fw/wpa.status"; wk >/dev/null
verb now 0 >/dev/null; verb use Cascadia >/dev/null; bootnow > "$A2/paused"; echo 0 > "$F/fw/veh.gear.park"; : > "$F/fw/wpa.cmds"; wk 2 >/dev/null
check "use, then out of P before the next check: no search, home Wi-Fi still paused for projection" "|0|yes" "$(sel)|$(grep -c '^SET freq_list $' "$F/fw/wpa.cmds" || true)|$([ -f "$A2/paused" ] && echo yes || echo no)"
echo 1 > "$F/fw/veh.gear.park"; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "... in P again: the request ended out of P, the choice with it" "ENABLE_NETWORK all no no" "$(sel) $([ -f "$WS/use" ] && echo yes || echo no) $([ -f "$WS/manual" ] && echo yes || echo no)"
rm "$F/fw/veh.gear.park"; verb use Willows >/dev/null || true; echo 1 > "$F/fw/veh.gear.park"; verb use Willows >/dev/null; rm "$F/fw/veh.gear.park"; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "... no gear reading: not then either" "" "$(sel)"
echo 1 > "$F/fw/veh.gear.park"; sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"
# another choice not acted on yet when the request ends: the first one's others usable again all the same
verb back >/dev/null; rm -f "$WS/mode"; : > "$F/fw/wpa.cmds"; : > "$F/fw/enable.fail"; wk >/dev/null
check "... over, but the client refuses: kept" "ENABLE_NETWORK all yes" "$(sel) $([ -f "$WS/use" ] && echo yes || echo no)"
rm "$F/fw/enable.fail"; : > "$F/fw/wpa.cmds"; wk >/dev/null
check "... over: every saved network usable again, the client idle" "ENABLE_NETWORK all|DISCONNECT" "$(grep -x 'ENABLE_NETWORK all\|DISCONNECT' "$F/fw/wpa.cmds" | paste -sd'|' -)"
# a first setup with the second hotspot already running, as a new owner does it: nothing saved, no config file, the home network
# on another channel than the hotspot's. No name typed (only what the search found), no restart. Then Forget, and another network
# (Forget and joining another one both failed on a US Ioniq 5 before the running client got the changes)
sedi 's/^wpa_state=.*/wpa_state=DISCONNECTED/' "$F/fw/wpa.status"; wk >/dev/null
mv "$NET" "$NET.keep"; cp "$F/fw/nets" "$F/fw/nets.keep"; : > "$F/fw/nets"; rm -f "$WS/seen" "$WS/manual" "$WS/use" "$WS/mode" "$WS/ended" "$WS/lease" "$A2/nosearch" "$A2/paused"
printf 'default via 10.1.0.1 dev wlan0\n10.1.0.0/16 dev wlan0  proto kernel  scope link  src 10.1.0.156\n' > "$F/fw/a2.show"
on_net() {   # the client joined <name> <its id> <MHz> <channel> <width> <band>
    printf 'bssid=aa:aa\nfreq=%s\nssid=%s\nid=%s\nwpa_state=COMPLETED\n' "$3" "$1" "$2" > "$F/fw/wpa.status"; echo "chanspec 0x1000 channel $4 width $5 band $6" > "$F/fw/chanspec"; }
picks() { verb now 30 >/dev/null; asked use "$1"; }   # as the app connects (WifiTry)
echo 0 > "$F/fw/phones"; verb ap2 down >/dev/null; verb ap2 up projection >/dev/null; wk >/dev/null; : > "$F/fw/apps.log"; : > "$F/fw/wpa.cmds"
check "first setup beside the second hotspot: nothing saved, the client limited to the hotspot's channel" " $hf" "$(verb saved) $(cat "$A2/scanlimit")"
asked scan; name=$(echo "$out" | sed -n 1p | cut -f4)
check "... the search still finds the network on another channel" "0 2437 Willows" "$r $(echo "$out" | sed -n 1p | cut -f1) $name"
check "... picked from the list, its password typed: saved" "saved: Willows" "$(HMGAPI_WIFI_PSK=first-key-123 verb join "$name")"
: > "$F/fw/wpa.cmds"; at_s 60000; picks "$name"
check "... connecting: every channel, that network only" "0 connecting to Willows|searching|SELECT_NETWORK 0|yes no" "$r $out|$(state)|$(sel)|$(yn grep -qx 'SET freq_list ' "$F/fw/wpa.cmds") $(yn test -f "$A2/scanlimit")"
on_net Willows 0 2437 6 20 2.4; at_s 60010; wk >/dev/null; at_s 60020; wk >/dev/null
check "... connected, the hotspot up on its channel" "up Willows 6 yes" "$(state) $(verb current) $(cat "$F/fw/hapd.ch") $(yn kill -0 "$(cat "$A2/hostapd.pid")")"
check "... with no restart to wait for, the car's own hotspot never started, the client never off" "no 0" "$(verb ap2 status | grep -q 'next restart' && echo yes || echo no) $(grep -c 'client off\|start [12]' "$F/fw/apps.log")"
: > "$F/fw/wpa.cmds"; check "... forgotten: said" "forgotten: Willows" "$(verb forget Willows)"
at_s 60030; wk >/dev/null
check "... at once: left, out of the file and the client, the request over, the hotspot still up" " 0 0 waiting no yes" "$(verb current) $(grep -c Willows "$NET" || true) $(grep -c Willows "$F/fw/nets" || true) $(state) $(yn test -f "$WS/manual") $(yn kill -0 "$(cat "$A2/hostapd.pid")")"
asked scan; name=$(echo "$out" | sed -n 2p | cut -f4); check "... another network from a new search: saved" "0 saved: Other" "$r $(HMGAPI_WIFI_PSK=other-key-123 verb join "$name")"
: > "$F/fw/wpa.cmds"; at_s 60040; picks "$name"; on_net Other 0 5180 36 40 5; at_s 60050; wk >/dev/null; at_s 60060; wk >/dev/null
check "... connected to that one, with no restart" "up Other 36 yes" "$(state) $(verb current) $(cat "$F/fw/hapd.ch") $(yn kill -0 "$(cat "$A2/hostapd.pid")")"
# from one saved network to another while joined, with a phone on the hotspot
echo 1 > "$F/fw/phones"; HMGAPI_WIFI_PSK=first-key-123 verb join Willows >/dev/null; : > "$F/fw/wpa.cmds"; at_s 60070; picks Willows
check "joined to one, another one picked: that one only" "0 SELECT_NETWORK 1 no" "$r $(sel) $(yn test -f "$WS/lease")"
sedi 's/^wpa_state=.*/wpa_state=SCANNING/' "$F/fw/wpa.status"; at_s 60075; wk >/dev/null; : > "$F/fw/wpa.cmds"; at_s 60090; wk >/dev/null
check "... not found after 10 s with a phone on the hotspot: only its channel for the rest of the minute" "SET freq_list $(cat "$F/fw/hapd.freq")" "$(lim)"
on_net Willows 1 2437 6 20 2.4; at_s 60100; wk >/dev/null; at_s 60110; wk >/dev/null
check "... joined: up on it" "up Willows" "$(state) $(verb current)"
verb back >/dev/null; at_s 60120; wk >/dev/null; at_s 60130; wk >/dev/null
check "... Back: every saved network usable again, the client idle on the hotspot's channel" "1 1 $(cat "$F/fw/hapd.freq")" "$(cut -d'|' -f5 "$F/fw/nets" | tr '\n' ' ')$(cat "$A2/scanlimit")"
check "... no password in a command line, a log or a command" 0 "$(cat "$F/fw/args.log" "$F/fw/wpa.cmds" "$F/fw/apps.log" | grep -c 'first-key\|other-key' || true)"
echo 0 > "$F/fw/phones"; mv "$NET.keep" "$NET"; mv "$F/fw/nets.keep" "$F/fw/nets"; rm -f "$F/fw/a2.show"
# the keeper stopped (TERM) in the middle of a search, its ap2 lock held: let go first, not waited for (2 minutes)
sed 's/^while :; do$/a2lock 0; scl=1; kill -TERM $$; sleep 1; for _k in 1; do/' "$D/state/wifi.sh" > "$D/state/wifi.sh.t"
out=$(HMGAPI_TEST_ROOT=$X PATH=$F/bin:$PATH $UNIT_SH "$D/state/wifi.sh.t" 2>&1 || true); rm -f "$D/state/wifi.sh.t"
has "the keeper stopped in the middle of a search: the hotspot on tether down" "the hotspot on tether down" "$out"
hasnt "... without waiting for its own lock" "another ap2 change is still running" "$out"
check "... the lock gone" "" "$(left)"
verb ap2 down >/dev/null; rm -f "$AL/wifi_ap2" "$F/fw/phones"; wk >/dev/null; wk >/dev/null
check "the script fits hmgapid's look at it (128 KB: wifi_keeper_knows)" yes "$([ "$(wc -c < "$D/state/wifi.sh")" -lt 130000 ] && echo yes || echo no)"
has "... with the line it looks for" '    scan) scan "$2"; exit $? ;;' "$(grep '^    scan)' "$D/state/wifi.sh")"
check "ap2 mode off, said for a check: then no file (the hooks stand aside, the next boot doesn't wait)" gone "$([ -f "$PUB2" ] && cat "$PUB2" || echo gone)"
rm -f "$F/fw/model_disc" "$A2/failed" "$A2/failed.t" "$A2/freqlist.orig" "$A2/paused" "$A2/nosearch" "$PUB2"
rm -f "$F/fw/ping.fail" "$F/fw/scan5" "$F/fw/client" "$F/fw/freqlist" "$F/fw/projconf" "$F/fw/chanspec" "$WS/mode"
mv "$F/bin/hmgapid.base" "$F/bin/hmgapid"; mv "$F/bin/ip.base" "$F/bin/ip"; mv "$F/bin/app_process.base" "$F/bin/app_process"
rm -rf "$D/mods/aa" "$D/settings/allow/home_wifi"
eng publish-state
check "no asks: no keeper" "" "$(grep 'hmgapi wifi ' "$D/state/services.txt" || true)"
check "... its asks file empty" "" "$(cat "$D/state/wifi.txt")"

done=1
[ $fail = 0 ] && echo "all home Wi-Fi checks passed"
exit $fail
