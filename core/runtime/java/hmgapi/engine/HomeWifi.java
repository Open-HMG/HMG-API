package hmgapi.engine;

import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Home Wi-Fi, and mods kept off the car's cellular link.
 *
 * Cellular: no mod's traffic goes over the car's cellular link (rmnet), DNS included. Its
 * apps (by uid) and its services (by group: hmgapid runs them in SERVICE_GID or
 * HOME_GID, state/service-gids.txt) are refused there by the
 * network keeper (net.sh, chain HMGAPI_CELL), and their apps' DNS goes through wlan0 in
 * netd, which has no servers unless home Wi-Fi is up. The owner can let one mod use
 * cellular, at their own risk (hmgapi.json overrides.allow_cellular).
 *
 * Home Wi-Fi (the HMG-API app's switch, settings/allow/home_wifi, or hmgapi.json "home_wifi": true;
 * off by default): while the car is parked (car events), the keeper turns the projection hotspot
 * off and the car's own Wi-Fi client on (the stock client feature, android.hardware.wifi, is part of
 * the base state, BaseState, and comes on with the switch where that's off: one file, a restart),
 * which joins the networks in Android's own Wi-Fi config
 * (the HMG-API app adds and forgets them through hmgapid wifi). When the car is on again, the
 * client goes off and the hotspot comes back as it was. A client next to the hotspot (a second
 * interface) didn't hold up on the US EV6's driver (2026-11-18), the stock path does. While
 * joined, Android makes Wi-Fi its default; the keeper puts the car's own default route and DNS
 * back on rmnet0 (HKMC's mobile_hipri stays up for that), so only mods that ask ("wifi":
 * {"home": true}) use it: their traffic is marked (MARK) and routed through table TABLE. Home
 * Wi-Fi is the way HMG-API is meant to check for and fetch updates while parked.
 *
 * The projection AP (mod.json "wifi": {"projection": true}): HMG-API brings up the AP wireless
 * CarPlay and Android Auto join (apMode 2) as soon as Android's Wi-Fi service is there, once each
 * boot, before the phone's Bluetooth reconnects. On some builds the stock apps never start it for
 * Android Auto (MQ4PHEV US 260507, #314: PhoneProjection reads APMode.UNKNOWN and never tries
 * again), and they don't look again when it comes up later. Bringing Wi-Fi up is core's job, not a
 * mod's. It's left alone when it's already up (either mode), while a Wi-Fi client is on (the stock
 * one or home Wi-Fi's: they can't run together), and after it's up once: whatever the car does
 * with it later this boot is the car's. The same keeper as home Wi-Fi, which owns the radio.
 */
final class HomeWifi {
    private HomeWifi() {}

    static final int SERVICE_GID = 2950, HOME_GID = 2951, TABLE = 95, PRIORITY = 900;
    static final String MARK = "0x2951", IFACE = "wlan0";
    static final String SCRIPT_PATH = "/data/hmgapi/state/wifi.sh";

    /** mod.json "wifi": {"projection": true} (the hotspot feature comes with it: Engine.wifiAsk) */
    static boolean asksProjection(Map<String, Object> mj) {
        try {
            return mj != null && Engine.wifiAsk(mj.get("wifi"), "projection");
        } catch (IllegalArgumentException e) {
            // Apply reports the bad declaration against the mod. Ignore it when publishing state.
            return false;
        }
    }

    static List<String> projection(Map<String, Map<String, Object>> json, Set<String> on) {
        List<String> out = new ArrayList<String>();
        for (String id : on) if (asksProjection(json.get(id))) out.add(id);
        return out;
    }

    /** the owner's switch: the HMG-API app (settings/allow/home_wifi), or hmgapi.json "home_wifi" */
    static boolean on(Engine e) {
        return new File(e.data, "settings/allow/home_wifi").isFile() || (e.hmgapi != null && Boolean.TRUE.equals(e.hmgapi.get("home_wifi")));
    }

    @SuppressWarnings("unchecked")
    static List<Object> allowed(Map<String, Object> hmgapi) {
        Object ov = hmgapi == null ? null : hmgapi.get("overrides");
        Object l = ov instanceof Map ? ((Map<String, Object>) ov).get("allow_cellular") : null;
        return l instanceof List ? (List<Object>) l : new ArrayList<Object>();
    }

    /** mod.json "wifi": {"home": true} */
    @SuppressWarnings("unchecked")
    static boolean asks(Map<String, Object> mj) {
        Object w = mj == null ? null : mj.get("wifi");
        return w instanceof Map && Boolean.TRUE.equals(((Map<String, Object>) w).get("home"));
    }

    /** what each enabled mod gets: "home", "block" or "allow" */
    static Map<String, String> modes(Engine e, Map<String, Map<String, Object>> json, Set<String> on) {
        Map<String, String> out = new LinkedHashMap<String, String>();
        List<Object> allow = allowed(e.hmgapi);
        boolean home = on(e);
        for (String id : on) {
            if (allow.contains(id)) out.put(id, "allow");
            else out.put(id, home && asks(json.get(id)) ? "home" : "block");
        }
        return out;
    }

    /**
     * state/mods-net.txt (the network keeper's "mods" lines) and state/service-gids.txt
     * (hmgapid: each mod's services' group); true when the network keeper has to run for it.
     */
    static boolean publish(Engine e, Map<String, Map<String, Object>> json, Set<String> on) throws Exception {
        Map<String, String> modes = modes(e, json, on);
        StringBuilder net = new StringBuilder(), gids = new StringBuilder();
        boolean home = on(e);
        for (Map.Entry<String, String> m : modes.entrySet()) {
            String id = m.getKey(), mode = m.getValue();
            net.append(mode).append(' ').append(id).append('\n');
            gids.append(id).append(' ').append("allow".equals(mode) ? 0 : "home".equals(mode) ? HOME_GID : SERVICE_GID).append('\n');
            if ("allow".equals(mode)) {
                e.out.add("WARNING: " + id + ": may use the car's cellular link (overrides.allow_cellular): at your own risk, as its"
                        + " traffic and DNS lookups then go over the car's mobile data");
            } else if (!home && asks(json.get(id))) {
                e.out.add("note     " + id + ": asks for home Wi-Fi, which is off (HMG-API settings): it has no internet until it's on");
            }
        }
        if (home) net.append("homewifi on\n");
        ModRuntime.writeIfChanged(new File(e.stateDir, "mods-net.txt"), net.toString());
        ModRuntime.writeIfChanged(new File(e.stateDir, "service-gids.txt"), gids.toString());
        return net.length() > 0 || new File(e.stateDir, "mods-net.applied").isFile();
    }

    /**
     * the Wi-Fi keeper's services.txt line, or null when neither home Wi-Fi nor the projection AP is
     * wanted (its script and state/wifi.txt written: "home", "projection <mod>" lines). From boot:
     * the projection AP has to be up before the phone's Bluetooth reconnects.
     */
    static String service(Engine e, Map<String, Map<String, Object>> json, Set<String> on) throws Exception {
        File script = new File(e.stateDir, "wifi.sh");
        List<String> proj = projection(json, on);
        StringBuilder asks = new StringBuilder();
        if (on(e)) asks.append("home\n");
        for (String id : proj) asks.append("projection ").append(id).append('\n');
        ModRuntime.writeIfChanged(new File(e.stateDir, "wifi.txt"), asks.toString());
        if (asks.length() == 0) return null;
        if (!(script.isFile() && Engine.read(script).equals(SCRIPT))) {
            File tmp = new File(e.stateDir, ".wifi.sh.tmp");
            Engine.write(tmp, SCRIPT);
            if (!tmp.renameTo(script)) throw new java.io.IOException("can't write wifi.sh");
        }
        return "hmgapi wifi root boot yes script " + SCRIPT_PATH + " - " + Integer.toHexString(SCRIPT.hashCode());
    }

    /** the plan's lines */
    static List<String> describe(Engine e, Map<String, Map<String, Object>> json, Set<String> on) {
        List<String> out = new ArrayList<String>();
        boolean home = on(e);
        out.add("home Wi-Fi  " + (home ? "on: while the car is off, the hotspot off and the car's Wi-Fi client on the saved networks" : "off"));
        List<String> proj = projection(json, on);
        for (String id : proj) out.add("wifi     the projection AP up from boot, once each boot, unless a Wi-Fi client is on [" + id + "]");
        for (Map.Entry<String, String> m : modes(e, json, on).entrySet()) {
            String mode = m.getValue();
            out.add("network  " + ("home".equals(mode) ? "home Wi-Fi only (no cellular)" : "allow".equals(mode)
                    ? "may use cellular (overrides.allow_cellular, at your own risk)" : "no cellular" + (asks(json.get(m.getKey())) ? " (home Wi-Fi is off)" : ""))
                    + " [" + m.getKey() + "]");
        }
        return out;
    }

    /**
     * HMG-API's home Wi-Fi keeper, run by hmgapid as root (service "hmgapi wifi") once
     * Android is up; mksh and the unit's toolbox only. hmgapid vehicle reads "parked" and "power"
     * (car events), WifiAp switches the hotspot and the car's own client, hmgapid wpa talks to that
     * client's wpa_supplicant.
     */
    static final String SCRIPT = Network.lines(
        "# HMG-API's home Wi-Fi keeper (written by the engine: hmgapi.engine.HomeWifi). hmgapid runs it",
        "# as root (service \"hmgapi wifi\"). While the car is off (30 s, or parked), the hotspot goes off and",
        "# the car's own Wi-Fi client joins the saved networks; when the car is on, the client goes off and",
        "# the hotspot comes back as it was. While joined, the car's own traffic stays on mobile data; only",
        "# the mods that asked (and HMG-API) go through home Wi-Fi. For mods that ask (\"wifi\": {\"projection\": true}),",
        "# it brings the projection AP (apMode 2) up once each boot, as soon as Android's Wi-Fi service is there.",
        "# What's wanted: $ASKS (\"home\", \"projection <mod>\" lines; the engine writes it).",
        "#   sh wifi.sh                 keep (the service)",
        "#   sh wifi.sh down            the client off, the hotspot back as it was (the uninstaller, home Wi-Fi off)",
        "#   sh wifi.sh now [minutes] | back   home Wi-Fi on request (the car in P; 0: until out of P), and back (hmgapid wifi)",
        "#   sh wifi.sh saved | seen | join <network> | forget <network>   for HMG-API's app (hmgapid wifi);",
        "#   sh wifi.sh ap2 up [CH WIDTH] | ap2 down | ap2 status | client5 | client24   root only (testing):",
        "#                              a second hotspot on wlan1 next to the car's client, the client's band",
        "#                              join's key comes in HMGAPI_WIFI_PSK, never on the command line",
        "set -f",
        "X=${HMGAPI_TEST_ROOT:-}   # off-car tests only",
        "W=$X/data/hmgapi/wifi I=" + IFACE + " T=" + TABLE,
        "NET=$X/data/misc/wifi/wpa_supplicant.conf   # Android's own Wi-Fi config: the saved networks",
        "WPA=$X/data/misc/wifi/sockets/$I            # the car's own client's control socket, while it runs",
        "PUB=$X/data/hmgapi/public/wifi.json",
        "ASKS=$X/data/hmgapi/state/wifi.txt",
        "JAR=/system/framework/hmgapi-hook.jar",
        "nl='",
        "'",
        "tab='\t'",
        "say() { echo \"$(date '+%m-%d %H:%M:%S') $*\"; }",
        "wpa() { hmgapid wpa $WPA \"$1\" 2>/dev/null; }",
        "field() { while IFS== read -r k v; do [ \"$k\" = \"$1\" ] && { echo \"$v\"; return; }; done; }",
        "# wifi.json: written when it changes, else every 20 s at most (hmgapi.hook.Wifi takes it as the keeper's",
        "# heartbeat: older than 60 s is stale), not on every tick (2 to 10 s: the flash, for nothing new)",
        "status() {",
        "    pub_new=\"{\\\"state\\\": \\\"$1\\\", \\\"rssi\\\": ${2:-0}, \\\"freq\\\": ${3:-0}}\" pub_now=$(now)",
        "    [ \"$pub_new\" = \"$pub_s\" ] && [ $((pub_now - pub_t)) -lt 20 ] && [ -f $PUB ] && return",
        "    echo \"$pub_new\" > $PUB.tmp && chmod 644 $PUB.tmp && mv $PUB.tmp $PUB && pub_s=$pub_new pub_t=$pub_now",
        "}",
        "reading() { hmgapid vehicle \"$1\" 2>/dev/null | while read -r k v; do [ \"$k\" = \"$1\" ] && echo \"$v\"; done; }",
        "tool() { CLASSPATH=$JAR app_process /system/bin hmgapi.engine.WifiAp \"$@\" 2>&1; }",
        "# the car's Wi-Fi library starts the client only if wpa_supplicant_crc32.conf holds the networks",
        "# file's CRC-32 (WifiAp.crc): after every edit here, and before switching the client on. A failure",
        "# is said (the keeper's log; join's and forget's answer): otherwise home Wi-Fi only stays \"searching\"",
        "crc_fix() {",
        "    [ -f $NET ] || return 0",
        "    r=$(tool crc $NET) && return 0",
        "    say \"the car's Wi-Fi checksum not updated, so its Wi-Fi client may not start: $r\"",
        "    return 1",
        "}",
        "TEMPLATE=$X/system/etc/wifi/wpa_supplicant.conf   # what the car's library starts a new config from",
        "boot() { cat $X/proc/sys/kernel/random/boot_id 2>/dev/null; }",
        "wants() { [ -f $ASKS ] && while read -r w rest; do [ \"$w\" = \"$1\" ] && { echo \"${rest:-$w}\"; }; done < $ASKS; }",
        "wifi_svc() { case $(service check wifi 2>/dev/null) in *\": found\"*) true ;; *) false ;; esac; }",
        "",
        "# ---- the saved networks: Android's own config (the network={...} blocks; the rest is left as it is)",
        "ssid_of() { while IFS= read -r l; do case $l in *ssid=\\\"*) l=${l#*ssid=\\\"}; echo \"${l%\\\"}\"; return ;; esac; done; }",
        "saved() {   # each saved network's name",
        "    b=",
        "    [ -f $NET ] && while IFS= read -r l; do",
        "        case $l in network=*) b= ;; esac",
        "        b=\"$b$l$nl\"",
        "        case $l in \"}\") echo \"$b\" | ssid_of ;; esac",
        "    done < $NET",
        "}",
        "without() {   # the config without the network named $1",
        "    b= in= keep=1",
        "    while IFS= read -r l; do",
        "        case $l in network=*) in=1 b= keep=1 ;; esac",
        "        if [ -z \"$in\" ]; then echo \"$l\"; continue; fi",
        "        case $l in *ssid=\\\"*) [ \"$(echo \"$l\" | ssid_of)\" = \"$1\" ] && keep= ;; esac",
        "        b=\"$b$l$nl\"",
        "        case $l in \"}\") [ -n \"$keep\" ] && echo -n \"$b\"; in= b= ;; esac",
        "    done < $NET",
        "}",
        "safe() {   # a name or key that can't break the config: no quotes, backslashes or line breaks",
        "    case $1 in *\\\"*|*\\\\*|*\"$nl\"*) return 1 ;; esac",
        "    return 0",
        "}",
        "client_mode() { [ -f $W/mode ] && [ \"$(cat $W/mode)\" = \"$(boot)\" ]; }",
        "put_net() {   # $1: the new config's text; Android's owner and mode kept",
        "    umask 077",
        "    echo -n \"$1\" > $NET.hmgapi",
        "    chown wifi:wifi $NET.hmgapi 2>/dev/null; chmod 660 $NET.hmgapi",
        "    mv $NET.hmgapi $NET",
        "    crc_fix",
        "}",
        "join() {",
        "    s=$1 k=$HMGAPI_WIFI_PSK",
        "    [ -n \"$s\" ] && [ ${#s} -le 32 ] && safe \"$s\" || { echo \"that network name can't be used\"; return 2; }",
        "    safe \"$k\" || { echo \"that key can't be used (quotes, backslashes)\"; return 2; }",
        "    if [ -n \"$k\" ] && [ ${#k} -lt 8 -o ${#k} -gt 63 ]; then echo \"a Wi-Fi key is 8 to 63 characters\"; return 2; fi",
        "    client_mode && { echo \"home Wi-Fi is on right now (parked): add networks while the car is on\"; return 1; }",
        "    # the text first, then one put_net: with no config yet, the car's own template (as its library",
        "    # does; no printf on the unit), never a file of ours written before put_net sets its owner",
        "    if [ -f $NET ]; then c=$(without \"$s\")",
        "    elif [ -f $TEMPLATE ]; then c=$(cat $TEMPLATE)",
        "    else c=\"ctrl_interface=wlan0${nl}update_config=1\"; fi",
        "    c=\"$c${nl}network={$nl\tssid=\\\"$s\\\"$nl\"",
        "    if [ -n \"$k\" ]; then c=\"$c\tpsk=\\\"$k\\\"$nl\tkey_mgmt=WPA-PSK$nl\"; else c=\"$c\tkey_mgmt=NONE$nl\"; fi",
        "    c=\"$c\tpriority=1$nl}$nl\"",
        "    put_net \"$c\"",
        "    echo \"saved: $s\"",
        "}",
        "forget() {",
        "    client_mode && { echo \"home Wi-Fi is on right now (parked): forget networks while the car is on\"; return 1; }",
        "    [ -f $NET ] || { echo \"forgotten: $1\"; return 0; }",
        "    put_net \"$(without \"$1\")$nl\"",
        "    echo \"forgotten: $1\"",
        "}",
        "seen() {   # the networks home Wi-Fi saw last time it was on: \"<MHz>\\t<dBm>\\t<flags>\\t<name>\"",
        "    cat $W/seen 2>/dev/null",
        "}",
        "",
        "# ---- while joined: the car's own traffic on mobile data, the mods that asked on home Wi-Fi",
        "# table 95 is never empty: while home Wi-Fi isn't up it holds an unreachable default, so traffic",
        "# marked for home Wi-Fi (the mods that asked, HMG-API's own downloads) fails instead of falling",
        "# through to the main table and the car's mobile data",
        "no_route() { [ -n \"$(ip route show table $T 2>/dev/null)\" ] || ip route add unreachable default table $T 2>/dev/null; }",
        "# HMG-API's update check, once each time home Wi-Fi comes up (Catalog: the catalogue, nothing installed",
        "# unless the owner chose that); off with the owner's switch no_update_check",
        "update_check() {",
        "    [ -z \"$X\" ] || { echo \"update check\" >> $W/update-check.test; cp $PUB $W/update-check.pub; return; }",
        "    [ -f /data/hmgapi/settings/allow/no_update_check ] && return",
        "    (hmgapid engine update-check >/dev/null 2>&1 &)",
        "}",
        "route_up() {",
        "    gw=",
        "    for r in $(ip route show dev $I 2>/dev/null | while read -r a b c rest; do [ \"$a\" = default ] && [ \"$b\" = via ] && echo $c; done); do gw=$r; done",
        "    [ -n \"$gw\" ] || gw=$(cat $W/lease 2>/dev/null | while read -r g rest; do echo $g; done)",
        "    [ -n \"$gw\" ] || return 1",
        "    for _ in 1 2 3 4 5 6 7 8; do ip route del default dev $I 2>/dev/null || break; done   # Android's, in main",
        "    ip route replace default via $gw dev $I table $T",
        "    for r in $(ip route show dev $I 2>/dev/null | while read -r n rest; do case $n in (*/*) echo $n ;; esac; done); do",
        "        ip route replace $r dev $I table $T",
        "    done",
        "    d1=$(getprop dhcp.$I.dns1) d2=$(getprop dhcp.$I.dns2)",
        "    [ -n \"$d1\" ] || d1=$gw",
        "    ndc resolver setdefaultif rmnet0 >/dev/null 2>&1   # the car's own lookups: its carrier's DNS, as before",
        "    ndc resolver setifdns $I '' $d1 $d2 >/dev/null 2>&1",
        "    if [ \"$(cat $W/lease 2>/dev/null)\" != \"$gw $d1\" ]; then",
        "        for r in $(cat $W/dnsroutes 2>/dev/null); do ip route del $r dev $I 2>/dev/null; done",
        "        : > $W/dnsroutes",
        "        for d in $d1 $d2; do   # mods' lookups through wlan0 (netd): via the gateway, unless it is the gateway",
        "            [ \"$d\" = \"$gw\" ] && continue",
        "            ip route replace $d/32 via $gw dev $I metric 1000 && echo $d/32 >> $W/dnsroutes",
        "        done",
        "        iptables -t nat -N HMGAPI_HOMEDNS 2>/dev/null; iptables -t nat -F HMGAPI_HOMEDNS",
        "        for p in udp tcp; do iptables -t nat -A HMGAPI_HOMEDNS -m owner --gid-owner " + HOME_GID + " -p $p --dport 53 -j DNAT --to-destination $d1; done",
        "        echo 0 > $LOCALNET 2>/dev/null   # off before the guard goes: 127/8 from wlan0 is never unguarded",
        "        iptables -F HMGAPI_HOMELO 2>/dev/null   # the guard for the new server: lo_guard builds it",
        "        echo \"$gw $d1\" > $W/lease",
        "        say \"home Wi-Fi up: the mods that asked go through it; the car stays on mobile data\"",
        "        fresh=1   # the update check, once wifi.json says up (the engine reads it to see it's online)",
        "    fi",
        "    # checked on every pass, not only when the lease changes: the stock firewall (iptrules) restarting",
        "    # flushes INPUT and can put its own rules first",
        "    iptables -t nat -C OUTPUT -j HMGAPI_HOMEDNS 2>/dev/null || iptables -t nat -I OUTPUT 1 -j HMGAPI_HOMEDNS",
        "    if lo_guard $d1; then echo 1 > $LOCALNET 2>/dev/null; else echo 0 > $LOCALNET 2>/dev/null; fi",
        "}",
        "# A service's resolver (ANDROID_DNS_MODE=local) has no servers in its process on these units, so it",
        "# asks 127.0.0.1:53: HMGAPI_HOMEDNS's DNAT sends that on to the DNS server with the source still",
        "# 127.0.0.1, which the kernel only routes out of (and back in through) wlan0 with route_localnet.",
        "# Masqueraded (HMGAPI_HOMEOUT: marked), so nothing leaves as 127.0.0.1. route_localnet is on only",
        "# while HMGAPI_HOMELO is first in INPUT: for 127.x on wlan0, only the DNS server's answers (source",
        "# $1, port 53; the DNAT is undone after filter INPUT, so they still carry its address) get past it,",
        "# nothing else a home network sends. $1: the DNS server. Built again when missing or not first.",
        "LOCALNET=$X/proc/sys/net/ipv4/conf/$I/route_localnet",
        "lo_rules() {   # $1 the server, $2 -C (check) or -A (add)",
        "    for p in udp tcp; do iptables $2 HMGAPI_HOMELO -i $I -s $1/32 -d 127.0.0.0/8 -p $p --sport 53 -m state --state ESTABLISHED -j RETURN 2>/dev/null || return 1; done",
        "    iptables $2 HMGAPI_HOMELO -i $I -d 127.0.0.0/8 -j DROP 2>/dev/null",
        "}",
        "lo_first() { [ \"$(iptables -S INPUT 2>/dev/null | while read -r a b rest; do [ \"$a\" = -A ] && { echo \"$rest\"; break; }; done)\" = '-j HMGAPI_HOMELO' ]; }",
        "lo_guard() {",
        "    lo_rules $1 -C && lo_first && return 0",
        "    echo 0 > $LOCALNET 2>/dev/null   # while it's rebuilt",
        "    again=; iptables -S HMGAPI_HOMELO >/dev/null 2>&1 && [ -f $W/lo.$1 ] && again=1",
        "    iptables -N HMGAPI_HOMELO 2>/dev/null; iptables -F HMGAPI_HOMELO",
        "    lo_rules $1 -A",
        "    for _ in 1 2 3 4; do iptables -D INPUT -j HMGAPI_HOMELO 2>/dev/null || break; done",
        "    iptables -I INPUT 1 -j HMGAPI_HOMELO",
        "    if lo_rules $1 -C && lo_first; then",
        "        rm -f $W/lo.*; : > $W/lo.$1",
        "        [ -n \"$again\" ] && say \"home Wi-Fi's 127.x guard put back (moved or removed since: the stock firewall reloaded?)\"",
        "        return 0",
        "    fi",
        "    say \"home Wi-Fi's 127.x guard can't be put in: mods' services' lookups stay off (route_localnet off)\"",
        "    return 1",
        "}",
        "route_down() {",
        "    ip route flush table $T 2>/dev/null",
        "    no_route",
        "    echo 0 > $LOCALNET 2>/dev/null",
        "    for _ in 1 2 3 4; do iptables -D INPUT -j HMGAPI_HOMELO 2>/dev/null || break; done",
        "    iptables -F HMGAPI_HOMELO 2>/dev/null; iptables -X HMGAPI_HOMELO 2>/dev/null; rm -f $W/lo.*",
        "    iptables -t nat -F HMGAPI_HOMEDNS 2>/dev/null",
        "    for r in $(cat $W/dnsroutes 2>/dev/null); do ip route del $r dev $I 2>/dev/null; done",
        "    rm -f $W/dnsroutes $W/lease",
        "}",
        "",
        "# ---- switching",
        "# the hotspot is wanted back: a mod's projection ask, or the car's own wireless CarPlay or Android Auto",
        "# (Wireless 2.1.0 and others flag the feature and don't ask; the car's Wi-Fi service may stop the hotspot first)",
        "ap_wanted() { [ -n \"$(wants projection)\" ] || [ -f $X/system/etc/permissions/com.hkmc.software.connectivity.carplay_wireless.xml ] \\",
        "    || [ -f $X/system/etc/permissions/com.hkmc.software.connectivity.androidauto_wireless.xml ]; }",
        "# a mode a failed start still owes (apowed): the next switch brings it back",
        "owed() { o=$(cat $W/apowed 2>/dev/null); case $o in 1|2) echo $o ;; esac; }",
        "client_on() {",
        "    if a2active; then   # ap2: the client is on already, idle beside the projection hotspot on wlan1",
        "        boot > $W/mode; crc_fix; r=$(wpa RECONNECT)",
        "        say \"home Wi-Fi on: the idle client joins again (the projection hotspot stays on wlan1: $r)\"; return",
        "    fi",
        "    said=$(tool stop); rc=$?",
        "    m=$(echo \"$said\" | while read -r l; do case $l in ([012]) echo $l ;; esac; done) o=$(owed)",
        "    # off only when stop said so, nothing wants the hotspot and nothing is owed; stop failing or saying",
        "    # nothing is 2, so one wrong reading never leaves the hotspot off for good",
        "    if [ $rc = 0 ] && { [ \"$m\" = 1 ] || [ \"$m\" = 2 ]; }; then rm -f $W/apowed",
        "    elif [ $rc = 0 ] && [ \"$m\" = 0 ] && [ -z \"$o\" ] && ! ap_wanted; then :",
        "    else m=${o:-2}; fi",
        "    echo $m > $W/apmode",
        "    boot > $W/mode",
        "    crc_fix",
        "    r=$(tool client on)",
        "    if manual && [ \"$pw\" = on ]; then say \"on request: the hotspot off, the car's Wi-Fi client on ($r)\"",
        "    else say \"the car off: the hotspot off, the car's Wi-Fi client on ($r)\"; fi",
        "}",
        "client_off() {",
        "    route_down",
        "    if a2active; then   # ap2: the client stays on (wlan1 needs the driver), idle; no wlan0 hotspot",
        "        r=$(wpa DISCONNECT); rm -f $W/mode",
        "        say \"$1: home Wi-Fi off, the client idle (the projection hotspot stays on wlan1: $r)\"; return",
        "    fi",
        "    r=$(tool client off)",
        "    m=$(cat $W/apmode 2>/dev/null)",
        "    case $m in 1|2) ;; 0) ap_wanted && m=2 ;; *) o=$(owed); m=${o:-2} ;; esac   # none saved (an older keeper's): as before",
        "    rm -f $W/mode",
        "    if [ \"$m\" = 0 ]; then rm -f $W/apowed; say \"$1: the car's Wi-Fi client off, the hotspot left off, as it was ($r)\"; return; fi",
        "    if a=$(tool start $m); then rm -f $W/apowed; say \"$1: the car's Wi-Fi client off, the hotspot back ($r; $a)\"",
        "    else echo $m > $W/apowed; say \"$1: the car's Wi-Fi client off, the hotspot didn't come back ($r; $a): tried again at the next switch\"; fi",
        "}",
        "# the car's own Wi-Fi client, not switched on by HMG-API (its Wi-Fi settings, Tilepad): left alone",
        "stock_client() { ! client_mode && ! a2active && case $(getprop init.svc.wpa_supplicant)$(getprop init.svc.p2p_supplicant) in *running*) true ;; *) false ;; esac; }",
        "",
        "now() { u=0; [ -r $X/proc/uptime ] && read -r u rest < $X/proc/uptime; u=${u%.*}; echo ${u:-0}; }",
        "# home Wi-Fi's moment: the car off (its screen goes dark with it, and the stock apps end projection",
        "# then) for 30 s, or parked (the car events' rule), whichever comes first; a quick off and on again",
        "# (a stop for a moment) doesn't switch anything",
        "off_long() {",
        "    [ \"$p\" = 1 ] && return 0",
        "    case $pw in on|\"\") rm -f $W/offsince; return 1 ;; esac",
        "    t=$(now) b=$(boot)",
        "    [ -f $W/offsince ] && read -r ob ot < $W/offsince && [ \"$ob\" = \"$b\" ] || { echo \"$b $t\" > $W/offsince; return 1; }",
        "    [ $((t - ot)) -ge 30 ]",
        "}",
        "",
        "# on request (the app's \"Connect now\", later HMG-API's updater): until \"back\", out of P, a restart,",
        "# or the time is up (0 minutes: no time limit)",
        "manual() {",
        "    [ -f $W/manual ] && read -r mb mu < $W/manual || return 1",
        "    [ \"$mb\" = \"$(boot)\" ] && { [ \"$mu\" = 0 ] || [ \"$(now)\" -lt \"$mu\" ] 2>/dev/null; } && return 0",
        "    rm -f $W/manual; return 1",
        "}",
        "now_on() {",
        "    m=${1:-30}",
        "    case $m in [0-9]|[0-9][0-9]|[0-9][0-9][0-9]) ;; *) echo \"minutes: 1 to 240, or 0 for no time limit\"; return 2 ;; esac",
        "    [ \"$m\" -le 240 ] || { echo \"minutes: 1 to 240, or 0 for no time limit\"; return 2; }",
        "    [ -n \"$(saved)\" ] || { echo \"no saved networks: add one first\"; return 1; }",
        "    [ \"$(reading gear.park)\" = 1 ] || { echo \"shift to P first: home Wi-Fi turns the car's Wi-Fi for CarPlay and Android Auto off\"; return 1; }",
        "    while case $m in 0?*) true ;; *) false ;; esac; do m=${m#0}; done   # 030 is 30, not octal",
        "    mkdir -p $W",
        "    if [ \"$m\" = 0 ]; then",
        "        echo \"$(boot) 0\" > $W/manual",
        "        echo \"home Wi-Fi on until you shift out of P (wireless CarPlay and Android Auto are off meanwhile)\"",
        "    else",
        "        echo \"$(boot) $(($(now) + m * 60))\" > $W/manual",
        "        echo \"home Wi-Fi on for $m minutes (wireless CarPlay and Android Auto are off meanwhile); it ends sooner if you shift out of P\"",
        "    fi",
        "}",
        "back() {",
        "    rm -f $W/manual",
        "    echo \"back to the car's Wi-Fi within a few seconds\"",
        "}",
        "",
        "# ---- the projection AP: up once each boot (and after a QuickBoot suspend) for the mods that ask;",
        "# then the car's. A mod attaching a phone asks again itself (hmgapi.hook.Wifi.projectionAp).",
        "nap=10 apn=0",
        "ap_keep() {",
        "    mods=$(wants projection)",
        "    [ -n \"$mods\" ] || return 0",
        "    a2active && return 0   # ap2 up: the projection hotspot is on wlan1, never the stock one",
        "    if a2mode; then   # ap2 mode: the mods' projection ask brings it up there",
        "        t=$(cat $A2/failed.t 2>/dev/null); [ -n \"$t\" ] && [ $(($(now) - t)) -lt 60 ] 2>/dev/null && return 0",
        "        if r=$(a2up projection); then say \"projection hotspot on wlan1: $r (requested by $(echo $mods))\"",
        "        else now > $A2/failed.t; say \"projection hotspot on wlan1: not up yet, trying again in a minute ($r)\"; fi",
        "        return 0",
        "    fi",
        "    [ \"$(cat $W/ap.boot 2>/dev/null)\" = \"$(boot)\" ] && return 0",
        "    nap=2   # until it's up: the phone's Bluetooth reconnects early",
        "    client_mode && return 0   # home Wi-Fi has the radio: it brings the AP back itself",
        "    if r=$(tool ensure-projection); then   # WifiAp checked the AP and client through Android",
        "        boot > $W/ap.boot; nap=10 apn=0; say \"projection AP: $r (requested by $(echo $mods))\"",
        "    else",
        "        [ \"$(cat $W/ap.fail 2>/dev/null)\" = \"$(boot)\" ] || { boot > $W/ap.fail; say \"projection AP: not up yet, trying again ($r)\"; }",
        "        apn=$((apn + 1))",
        "        [ $apn -lt 30 ] || nap=30   # about a minute of tries, then every 30 s (each try is a Dalvik start)",
        "    fi",
        "}",
        "# QuickBoot: the head unit suspends with the car off and resumes as the same boot. /proc/uptime",
        "# counts the suspended time (as elapsedRealtime does), so a sleep that took far longer than asked",
        "# was a suspend: the projection AP gets checked again, as after a boot.",
        "woke() {",
        "    rm -f $W/ap.boot $W/ap.fail; apn=0",
        "    [ -n \"$(wants projection)\" ] && say \"back from a suspend ($1 s): the projection AP checked again\"",
        "}",
        "",
        "keep() {",
        "    mkdir -p $W",
        "    nap=10",
        "    wifi_svc || { nap=2; return; }   # from boot: Android's Wi-Fi service isn't there yet",
        "    a2tick   # ap2 mode: its public state for HMG-API's Wi-Fi hooks, the hotspot following the client",
        "    # HMG-API's client from before a restart (Android remembers \"Wi-Fi on\"): the hotspot back first",
        "    if [ -f $W/mode ] && ! client_mode; then",
        "        boot > $W/mode",
        "        client_off \"after a restart while home Wi-Fi was on\"",
        "    fi",
        "    ap_keep",
        "    [ -n \"$(wants home)\" ] || { status off; return; }",
        "    if stock_client; then status stock; return; fi",
        "    pw=$(reading power) p=$(reading parked)",
        "    if client_mode; then",
        "        a2mode && [ \"$p\" = 1 ] && a2park   # ap2 mode, parked: home Wi-Fi searching again, no longer paused",
        "        if [ \"$pw\" = on ]; then",
        "            rm -f $W/offsince",
        "            if a2mode; then :   # ap2 mode: home Wi-Fi may stay up while driving (the hotspot is on wlan1)",
        "            elif manual; then",
        "                if [ \"$(reading gear.park)\" != 1 ]; then rm -f $W/manual; client_off \"out of P\"; status waiting; return; fi",
        "            else",
        "                client_off \"back to the car's Wi-Fi (the car is on)\"; status waiting; return",
        "            fi",
        "        fi",
        "        st=$(wpa STATUS)",
        "        if [ \"$(echo \"$st\" | field wpa_state)\" = COMPLETED ] && route_up; then",
        "            rssi=$(wpa SIGNAL_POLL | field RSSI)",
        "            status up \"$rssi\" \"$(echo \"$st\" | field freq)\"",
        "            [ -z \"$fresh\" ] || { fresh=; update_check; }",
        "        else",
        "            if a2mode && [ \"$pw\" = on ] && [ \"$p\" != 1 ] && [ \"$(echo \"$st\" | field wpa_state)\" != COMPLETED ]; then   # ap2 mode, driving: lost, so no searching until parked",
        "                [ -f $W/lease ] && route_down",
        "                [ -f $A2/nosearch ] || { wpa DISCONNECT >/dev/null; boot > $A2/nosearch; say \"home Wi-Fi lost while driving: not searching until the car parks\"; }",
        "                status waiting; return",
        "            fi",
        "            [ -f $W/lease ] && { route_down; say \"home Wi-Fi lost\"; }",
        "            status searching",
        "        fi",
        "        # what it sees, for the app's list: once a minute at most (the signal levels change every scan)",
        "        seen_now=$(now)",
        "        [ -f $W/seen ] && [ $((seen_now - seen_t)) -lt 60 ] && [ $((seen_now - seen_t)) -ge 0 ] && return",
        "        sn=$(wpa SCAN_RESULTS | while IFS=$tab read -r b f sig fl name; do",
        // "([0-9]*)": a bare "[0-9]*)" inside $( ) ends the command substitution in bash 3.2 (macOS's sh)
        "            case $f in ([0-9]*) [ -n \"$name\" ] && echo \"$f$tab$sig$tab$fl$tab$name\" ;; esac",
        "        done)",
        "        [ -n \"$sn\" ] && echo \"$sn\" > $W/seen.tmp && mv $W/seen.tmp $W/seen && seen_t=$seen_now",
        "        return",
        "    fi",
        "    if off_long || { manual && [ \"$(reading gear.park)\" = 1 ]; }; then",
        "        if [ -n \"$(saved)\" ]; then client_on; status searching; return; fi",
        "        status nonetworks; return",
        "    fi",
        "    status waiting",
        "}",
        "# home Wi-Fi off, the uninstaller, the service stopped: table 95's unreachable default out too (the",
        "# network keeper's fwmark rule goes with home Wi-Fi; until then, marked traffic is still dropped on rmnet)",
        "# ---- a second hotspot on wlan1 next to the car's own client on wlan0 (root only: sh wifi.sh ap2 ...)",
        "# What the car showed: an extra interface created as a station and switched to AP by hostapd comes up",
        "# (one created directly as an AP doesn't); the AP's handshake fails unless the driver's proptx flow",
        "# control is off; the driver leaves the new interface's MAC all zero; the AP ends up on the client's",
        "# channel whatever hostapd asks; this hostapd drops to the wifi user before it reads its config.",
        "# While it's in use (ap2 mode, this boot only) the projection hotspot is only ever on wlan1: the stock",
        "# wlan0 hotspot isn't started, and the car's client stays on (wlan1 needs the driver), idle when home",
        "# Wi-Fi isn't wanted (disconnected: it neither joins nor scans) and joined again when it is.",
        "A2=$W/ap2 A2I=wlan1 NETD=$X/sys/class/net",
        "zz() { if [ -n \"$X\" ]; then sleep 0.1; else sleep $1; fi; }   # off-car tests barely wait",
        "a2hapd() { hmgapid wpa $A2/ctrl/$A2I \"$1\" 2>/dev/null; }",
        "a2alive() { [ -n \"$1\" ] && kill -0 \"$1\" 2>/dev/null; }",
        "a2active() { [ -f $A2/active ] && [ \"$(cat $A2/active 2>/dev/null)\" = \"$(boot)\" ]; }",
        "a2dhd() { hmgapid wifi dhd get $1 2>/dev/null | while read -r k v; do [ \"$k\" = \"$1\" ] && echo $v; done; }",
        "a2client() { case $(getprop init.svc.wpa_supplicant)$(getprop init.svc.p2p_supplicant) in *running*) true ;; *) false ;; esac; }",
        "a2proptx() {   # proptx back to what it was before ap2 up",
        "    v=$(cat $A2/proptx.was 2>/dev/null)",
        "    [ -n \"$v\" ] && hmgapid wifi dhd set proptx $v >/dev/null 2>&1",
        "    rm -f $A2/proptx.was",
        "}",
        "a2ch() {   # MHz -> channel",
        "    if [ \"$1\" = 2484 ]; then echo 14; elif [ \"$1\" -lt 3000 ] 2>/dev/null; then echo $((($1 - 2407) / 5)); else echo $((($1 - 5000) / 5)); fi",
        "}",
        "# two networks a.b.c.d/n overlap when their first min(n) bits match; per octet (mksh math is 32-bit signed)",
        "a2oct() { b=$(($3 - 8 * $4)); [ $b -le 0 ] && return 0; [ $b -gt 8 ] && b=8; [ $(($1 >> (8 - b))) = $(($2 >> (8 - b))) ]; }",
        "a2ov() {",
        "    o=$IFS; IFS=./; set -- $1 $2; IFS=$o",
        "    m=$5; [ \"${10}\" -lt \"$m\" ] && m=${10}",
        "    a2oct $1 $6 $m 0 && a2oct $2 $7 $m 1 && a2oct $3 $8 $m 2 && a2oct $4 $9 $m 3",
        "}",
        "a2nets() {   # every IPv4 address and route destination on the unit (home lease, eth0, rmnet*, ncm0, ...)",
        "    ip -4 addr 2>/dev/null | while read -r k a rest; do [ \"$k\" = inet ] && echo \"$a\"; done",
        "    ip -4 route 2>/dev/null | while read -r d rest; do case $d in ([0-9]*.*/*) echo \"$d\" ;; ([0-9]*.*) echo \"$d/32\" ;; esac; done",
        "}",
        "a2subnet() {   # the stock 192.168.0.0/24 when nothing overlaps it, else the first free of three others",
        "    nets=$(a2nets)",
        "    for s in 192.168.0 192.168.77 172.20.77 10.247.77; do",
        "        free=1",
        "        for n in $nets; do a2ov \"$s.0/24\" \"$n\" && { free=; break; }; done",
        "        [ -n \"$free\" ] && { echo $s; return 0; }",
        "    done",
        "    return 1",
        "}",
        "# hostapd's config for wlan1, channel $1, width $2: the network wireless CarPlay and Android Auto give the",
        "# phone (WifiAp projection-config), else the car's last hotspot settings, with a warning. Written through a",
        "# here-document, so a name or key goes in exactly as it is ($ and backslashes included)",
        "a2conf() {",
        "    S=$X/data/misc/wifi/hostapd.conf P=$A2/projection",
        "    c=$1 w=$2 ssid= key= keep= ie=",
        "    if [ -f $P ]; then ssid=$(field ssid < $P); key=$(field key < $P); fi",
        "    [ -f $P ] && ie=$(field ie < $P)   # Apple's element, from Android's hotspot settings; else the stock config's",
        "    [ -z \"$ie\" ] && [ -f $S ] && while IFS= read -r l; do case $l in apple_device_ie=*) ie=${l#*=} ;; esac; done < $S",
        "    if [ -n \"$ssid\" ] && [ ${#key} -ge 8 ]; then",
        "        keep=\"ssid=$ssid${nl}wpa=2${nl}wpa_key_mgmt=WPA-PSK${nl}rsn_pairwise=CCMP${nl}wpa_passphrase=$key${nl}max_num_sta=5\"",
        "        [ -n \"$ie\" ] && keep=\"$keep${nl}apple_device_ie=$ie\"",
        "    else",
        "        [ -f $S ] || { echo \"no projection network and no stock hotspot settings ($S): turn the car's hotspot on once first\"; return 1; }",
        "        echo \"warning: the projection network couldn't be read: the car's last hotspot settings instead ($S)\"",
        "        while IFS= read -r l; do",
        "            case $l in interface=*|driver=*|ctrl_interface*|channel=*|hw_mode=*|ht_capab=*|ieee80211n=*|ieee80211ac=*|vht_*) ;; *) keep=\"$keep$l$nl\" ;; esac",
        "        done < $S",
        "    fi",
        "    if [ $c -le 14 ]; then rad=\"hw_mode=g${nl}channel=$c${nl}ieee80211n=1${nl}ht_capab=[SHORT-GI-20]\"",
        "    else",
        "        rad=\"hw_mode=a${nl}channel=$c${nl}ieee80211n=1\"",
        "        if [ \"$w\" = 20 ]; then rad=\"$rad${nl}ht_capab=[SHORT-GI-20]\"",
        "        else",
        "            case $(((c / 4) % 2)) in 1) rad=\"$rad${nl}ht_capab=[HT40+][SHORT-GI-20][SHORT-GI-40]\" ;; *) rad=\"$rad${nl}ht_capab=[HT40-][SHORT-GI-20][SHORT-GI-40]\" ;; esac",
        "            if [ \"$w\" = 80 ]; then",
        "                b=$(((c - 36) / 16 * 16 + 36)); [ $c -ge 149 ] && b=$(((c - 149) / 16 * 16 + 149))",
        "                rad=\"$rad${nl}ieee80211ac=1${nl}vht_oper_chwidth=1${nl}vht_oper_centr_freq_seg0_idx=$((b + 6))\"",
        "            fi",
        "        fi",
        "    fi",
        "    cat > $A2/hostapd.conf <<EOF",
        "interface=$A2I",
        "driver=nl80211",
        "ctrl_interface=$A2/ctrl",
        "$keep",
        "$rad",
        "EOF",
        "    chown root:wifi $A2/hostapd.conf && chmod 640 $A2/hostapd.conf",
        "}",
        "a2mac() {   # a new interface's MAC all zero: wlan0's, with the locally administered bit set",
        "    m=$(cat $NETD/$A2I/address 2>/dev/null)",
        "    [ \"$m\" = 00:00:00:00:00:00 ] || return 0",
        "    mw=$(cat $NETD/wlan0/address 2>/dev/null)",
        "    h=${mw%\"${mw#?}\"}; r=${mw#?}; d=${r%\"${r#?}\"}; t=${r#?}",
        "    case $d in 0) d=2 ;; 1) d=3 ;; 4) d=6 ;; 5) d=7 ;; 8) d=a ;; 9) d=b ;; c) d=e ;; d) d=f ;; esac",
        "    n=$h$d$t",
        "    [ -n \"$mw\" ] && [ \"$n\" != \"$mw\" ] || { echo \"no address for $A2I (wlan0's is missing or already locally administered)\"; return 1; }",
        "    ifconfig $A2I down; ip link set $A2I address $n; ifconfig $A2I up",
        "    [ \"$(cat $NETD/$A2I/address 2>/dev/null)\" = \"$n\" ] || { echo \"$A2I's new address didn't take\"; return 1; }",
        "}",
        "a2up_() {",
        "    a2alive \"$(cat $A2/hostapd.pid 2>/dev/null)\" && { echo \"already up, channel $(a2hapd STATUS | field channel)\"; return 0; }",
        "    # wlan1 needs the driver, which the car's client holds: on (the stock wlan0 hotspot off for it)",
        "    if ! a2client; then tool stop >/dev/null; r=$(tool client on); echo \"the car's client on for wlan1 ($r)\"; fi",
        "    # home Wi-Fi not wanted now: the client idle (disconnected), the hotspot on its own channel",
        "    client_mode || wpa DISCONNECT >/dev/null",
        "    [ -n \"$proj\" ] && client_mode && a2band   # for projection: it wants 5 GHz",
        "    st=$(wpa STATUS); cf=$(echo \"$st\" | field freq)",
        "    if client_mode && [ \"$(echo \"$st\" | field wpa_state)\" = COMPLETED ] && [ -n \"$cf\" ]; then",
        "        c=$(a2ch $cf) w=",
        "        set -- $(hmgapid wifi wl get chanspec wlan0 2>/dev/null)   # chanspec 0x.. channel C width W band B",
        "        [ \"$3\" = channel ] && [ \"$5\" = width ] && c=$4 w=$6",
        "        case $w in 20|40|80) ;; *) [ $c -le 14 ] && w=20 || w=40 ;; esac",
        "        why=\"the car's client's channel\"",
        "    else c=${1:-36} w=${2:-40} why=\"its own channel (home Wi-Fi isn't joined)\"; fi",
        "    pv=$(a2dhd proptx); [ -f $A2/proptx.was ] || echo \"${pv:-1}\" > $A2/proptx.was",
        "    r=$(hmgapid wifi dhd set proptx 0 2>&1)",
        "    [ \"$r\" = \"proptx 0\" ] || { echo \"the driver's proptx isn't off ($r): the hotspot's handshake would fail\"; a2proptx; return 1; }",
        "    if [ ! -d $NETD/$A2I ]; then r=$(hmgapid wifi iface add wlan0 $A2I 2>&1) || { echo \"$A2I not added: $r\"; a2proptx; return 1; }; fi",
        "    a2mac || { a2proptx; return 1; }",
        "    ip addr flush dev $A2I 2>/dev/null",
        "    s=$(a2subnet) || { echo \"no free subnet for the hotspot (192.168.0, 192.168.77, 172.20.77, 10.247.77 all in use)\"; a2proptx; return 1; }",
        "    rm -f $A2/projection; r=$(tool projection-config $A2/projection) || echo \"the projection network: $r\"",
        "    a2conf $c $w || { a2proptx; return 1; }",
        "    mkdir -p $A2/ctrl && chown wifi:wifi $A2/ctrl && chmod 770 $A2/ctrl",
        "    ifconfig $A2I $s.1 netmask 255.255.255.0 up",
        "    hostapd $A2/hostapd.conf > /dev/null 2>&1 &",
        "    echo $! > $A2/hostapd.pid",
        "    n=0",
        "    while [ \"$(a2hapd STATUS | field state)\" != ENABLED ]; do",
        "        n=$((n + 1)); [ $n -le 30 ] || { echo \"hostapd didn't come up (it logs to logcat: -s hostapd)\"; a2down_ >/dev/null; return 1; }",
        "        zz 1",
        "    done",
        "    : > $A2/leases",
        "    dnsmasq --keep-in-foreground --no-resolv --no-poll --port=0 --bind-interfaces --interface=$A2I --except-interface=lo \\",
        "        --dhcp-authoritative --dhcp-range=$s.10,$s.30,1h --dhcp-leasefile=$A2/leases > /dev/null 2>&1 &",
        "    echo $! > $A2/dnsmasq.pid",
        "    echo $s > $A2/subnet",
        "    boot > $A2/active",
        "    echo \"up: $A2I on $why, channel $(a2hapd STATUS | field channel) ($w MHz); client $(wpa STATUS | field wpa_state) ${cf:-?} MHz; subnet $s.0/24\"",
        "}",
        "a2down() { a2lock || return 1; a2down_; a2rc=$?; a2resume; a2pub 11; rmdir $A2/lock 2>/dev/null; return $a2rc; }",
        "a2down_() {",
        "    for p in dnsmasq hostapd; do k=$(cat $A2/$p.pid 2>/dev/null); a2alive \"$k\" && kill $k 2>/dev/null; rm -f $A2/$p.pid; done",
        "    zz 1",
        "    if [ -d $NETD/$A2I ]; then",
        "        ifconfig $A2I down 2>/dev/null; ip addr flush dev $A2I 2>/dev/null",
        "        echo \"$A2I: $(hmgapid wifi iface del $A2I 2>&1)\"",
        "    fi",
        "    a2proptx",
        "    rm -f $A2/subnet $A2/active $A2/projection",
        "    # back as without ap2: the client only for home Wi-Fi",
        "    client_mode || { r=$(tool client off); echo \"the car's client off again ($r)\"; }",
        "    echo \"second hotspot down\"",
        "}",
        "a2mode() { [ -f $X/data/hmgapi/settings/allow/wifi_ap2 ]; }   # ap2 mode on (hmgapid allow wifi_ap2 on)",
        "A2PUB=$X/data/hmgapi/public/ap2.json",
        "a2lock() {   # one ap2 change at a time (the keeper's and the Wi-Fi hooks' requests)",
        "    mkdir -p $A2; n=0",
        "    while ! mkdir $A2/lock 2>/dev/null; do n=$((n + 1)); [ $n -le 40 ] || { echo \"another ap2 change is still running\"; return 1; }; zz 1; done",
        "}",
        "# ap2 up [projection | CH WIDTH]: projection (HMG-API's Wi-Fi hooks, the keeper) wants 5 GHz (a2band)",
        "a2up() {",
        "    proj=; [ \"$1\" = projection ] && { proj=1; shift; }",
        "    a2lock || return 1",
        "    a2alive \"$(cat $A2/hostapd.pid 2>/dev/null)\" || { a2gen; a2pub 12; }   # a start (already up: nothing new to say)",
        "    if a2up_ \"$@\"; then a2rc=0; rm -f $A2/failed $A2/failed.t; a2pub 13; else a2rc=1; boot > $A2/failed; a2pub 14; fi",
        "    rmdir $A2/lock 2>/dev/null; return $a2rc",
        "}",
        "# the hotspot's state as WifiManager says it (11 off, 12 starting, 13 on, 14 failed): what HMG-API's Wi-Fi",
        "# hooks give the projection apps while ap2 mode is on, read from public/ap2.json (written on a change)",
        "a2state() {",
        "    if a2active && [ \"$(a2hapd STATUS | field state)\" = ENABLED ]; then echo 13",
        "    elif [ \"$(cat $A2/failed 2>/dev/null)\" = \"$(boot)\" ]; then echo 14",
        "    else echo 11; fi",
        "}",
        "# gen: the count of hotspot starts, so system_server tells the apps of a restart it didn't see happen",
        "# (hmgapi.hook.Ap2.watch: the stock Wi-Fi service's broadcasts for each change the keeper makes itself)",
        "a2gen() { g=$(cat $A2/gen 2>/dev/null); case $g in ''|*[!0-9]*|??????????*) g=0 ;; esac; echo $((g + 1)) > $A2/gen; }",
        "a2pub() {",
        "    m=off; a2mode && m=on",
        "    c=0; [ \"$1\" = 13 ] && c=$(a2hapd STATUS | field channel)",
        "    g=$(cat $A2/gen 2>/dev/null); case $g in ''|*[!0-9]*) g=0 ;; esac",
        "    j=\"{\\\"mode\\\": \\\"$m\\\", \\\"boot\\\": \\\"$(boot)\\\", \\\"state\\\": $1, \\\"iface\\\": \\\"$A2I\\\", \\\"channel\\\": ${c:-0}, \\\"gen\\\": $g}\"",
        "    [ \"$j\" = \"$(cat $A2PUB 2>/dev/null)\" ] && return 0",
        "    mkdir -p ${A2PUB%/*}; echo \"$j\" > $A2PUB.tmp && chmod 644 $A2PUB.tmp && mv $A2PUB.tmp $A2PUB",
        "}",
        "a2tick() {",
        "    { a2mode || [ -f $A2PUB ]; } || return 0",
        "    a2pub $(a2state)",
        "    a2mode && a2active && client_mode && a2follow",
        "}",
        "# projection wants 5 GHz: home Wi-Fi on 2.4 GHz or a radar (DFS) channel moves to its network's 5 GHz side,",
        "# or is paused so the hotspot takes its own 5 GHz channel; back when projection ends or the car parks",
        "a2band() {",
        "    st=$(wpa STATUS); [ \"$(echo \"$st\" | field wpa_state)\" = COMPLETED ] || return 0",
        "    cf=$(echo \"$st\" | field freq); c=$(a2ch $cf)",
        "    case $cf in 2*) ;; 5*) { [ $c -ge 52 ] && [ $c -le 144 ]; } || return 0 ;; *) return 0 ;; esac",
        "    if r=$(c5); then say \"projection: home Wi-Fi moved to 5 GHz for the hotspot ($r)\"",
        "    else wpa DISCONNECT >/dev/null; boot > $A2/paused; say \"projection: home Wi-Fi paused (no usable 5 GHz side: $r), the hotspot on its own 5 GHz channel\"; fi",
        "}",
        "a2resume() {   # after projection: home Wi-Fi as it was",
        "    [ -f $A2/freqlist.orig ] && c24 >/dev/null",
        "    if [ -f $A2/paused ]; then rm -f $A2/paused; client_mode && wpa RECONNECT >/dev/null; fi",
        "}",
        "a2park() {   # parked: no longer paused for projection, searching again after a drive",
        "    [ -f $A2/nosearch ] || [ -f $A2/paused ] || return 0",
        "    rm -f $A2/nosearch $A2/paused; wpa RECONNECT >/dev/null; say \"parked: home Wi-Fi searching again\"",
        "}",
        "# the client moved (roamed, joined again elsewhere): the hotspot follows, even with a phone on it (one",
        "# short drop), since the chip would move it anyway while its beacons still named the old channel",
        "a2follow() {",
        "    a2alive \"$(cat $A2/hostapd.pid 2>/dev/null)\" || return 0",
        "    [ \"$(wpa STATUS | field wpa_state)\" = COMPLETED ] || return 0",
        "    set -- $(hmgapid wifi wl get chanspec wlan0 2>/dev/null); [ \"$3\" = channel ] || return 0; cc=$4",
        "    ac=$(a2hapd STATUS | field channel); [ -n \"$ac\" ] || return 0",
        "    [ \"$cc\" = \"$ac\" ] && return 0",
        "    ph=$(a2hapd STATUS | field \"num_sta[0]\")",
        "    say \"home Wi-Fi moved to channel $cc: the projection hotspot follows from channel $ac (${ph:-0} phone(s) drop for a moment)\"",
        "    for q in dnsmasq hostapd; do k=$(cat $A2/$q.pid 2>/dev/null); a2alive \"$k\" && kill $k 2>/dev/null; rm -f $A2/$q.pid; done",
        "    zz 1",
        "    r=$(a2up projection) || say \"the projection hotspot didn't come back ($r)\"",
        "}",
        "a2status() {",
        "    st=$(wpa STATUS); hs=$(a2hapd STATUS)",
        "    if [ -n \"$hs\" ]; then ap=\"$(echo \"$hs\" | field state) channel $(echo \"$hs\" | field channel), phones $(echo \"$hs\" | field 'num_sta[0]')\"; else ap=off; fi",
        "    echo \"client $(echo \"$st\" | field wpa_state) $(echo \"$st\" | field freq) MHz | hotspot $ap | subnet $(cat $A2/subnet 2>/dev/null || echo -)\"",
        "}",
        "# the car's client to its network's 5 GHz side, in wpa_supplicant's memory only (the saved config untouched;",
        "# never RECONFIGURE: it drops the control socket on this unit; never SAVE_CONFIG). The network's own",
        "# band limit is kept first, so client24 can put it back",
        "c5() {",
        "    mkdir -p $A2",
        "    st=$(wpa STATUS)",
        "    [ \"$(echo \"$st\" | field wpa_state)\" = COMPLETED ] || { echo \"the car's client isn't joined\"; return 1; }",
        "    ss=$(echo \"$st\" | field ssid) id=$(echo \"$st\" | field id) cf=$(echo \"$st\" | field freq)",
        "    case $cf in 5*) echo \"already on 5 GHz ($cf MHz)\"; return 0 ;; esac",
        "    wpa SCAN >/dev/null; zz 6",
        "    wpa SCAN_RESULTS > $A2/scan",
        "    best= bs=-999",
        "    while IFS=$tab read -r b f sig fl name; do",
        "        [ \"$name\" = \"$ss\" ] || continue",
        "        case $f in (5[0-9][0-9][0-9]) ;; (*) continue ;; esac",
        "        c=$(((f - 5000) / 5)); [ $c -ge 52 ] && [ $c -le 144 ] && continue   # radar (DFS) channels: the hotspot can't share them",
        "        [ \"$sig\" -ge -70 ] 2>/dev/null || continue                            # the car's own 5 GHz transmit is the weak side",
        "        [ \"$sig\" -gt $bs ] && bs=$sig best=$f",
        "    done < $A2/scan",
        "    rm -f $A2/scan",
        "    [ -n \"$best\" ] || { echo \"no 5 GHz side of the network strong enough (at least -70 dBm, not a radar channel)\"; return 1; }",
        "    [ -f $A2/freqlist.orig ] || echo \"$id $(wpa \"GET_NETWORK $id freq_list\")\" > $A2/freqlist.orig   # FAIL: none set",
        "    wpa \"SET_NETWORK $id freq_list $best\" >/dev/null",
        "    wpa DISCONNECT >/dev/null; zz 2; wpa RECONNECT >/dev/null",
        "    n=0; while [ \"$(wpa STATUS | field wpa_state)\" != COMPLETED ]; do n=$((n + 1)); [ $n -le 30 ] || break; zz 1; done",
        "    nf=$(wpa STATUS | field freq)",
        "    gw=$(getprop dhcp.$I.gateway)",
        "    p=$( [ -n \"$gw\" ] && ping -c 5 -i 0.2 -W 1 $gw 2>&1 | grep transmitted)",
        "    ok=; case $nf in 5*) case $p in *\" 0 received\"*) ;; *\" received\"*) ok=1 ;; esac ;; esac",
        "    [ -n \"$ok\" ] && { echo \"on 5 GHz: $nf MHz ($bs dBm); gateway: $p\"; return 0; }",
        "    echo \"5 GHz didn't work ($nf MHz; gateway: ${p:-no answer}): back to both bands\"",
        "    c24 >/dev/null",
        "    return 1",
        "}",
        "c24() {   # the network's own band limit back (none: cleared), then reconnect",
        "    id=$(wpa STATUS | field id) was=",
        "    [ -f $A2/freqlist.orig ] && read -r oid was < $A2/freqlist.orig && id=${id:-$oid}",
        "    [ -n \"$id\" ] || id=$(wpa LIST_NETWORKS | while IFS=$tab read -r i rest; do case $i in ([0-9]*) echo $i; break ;; esac; done)",
        "    [ -n \"$id\" ] || { echo \"no network to reset\"; return 1; }",
        "    case $was in \"\"|FAIL*) r=$(wpa \"SET_NETWORK $id freq_list \\\"\\\"\") ;; *) r=$(wpa \"SET_NETWORK $id freq_list $was\") ;; esac",
        "    if [ \"$r\" != OK ]; then   # an empty list refused: every 2.4 and 5 GHz channel instead",
        "        wpa \"SET_NETWORK $id freq_list 2412 2417 2422 2427 2432 2437 2442 2447 2452 2457 2462 2467 2472 5180 5200 5220 5240 5260 5280 5300 5320 5500 5520 5540 5560 5580 5600 5620 5640 5660 5680 5700 5720 5745 5765 5785 5805 5825\" >/dev/null",
        "    fi",
        "    rm -f $A2/freqlist.orig",
        "    wpa DISCONNECT >/dev/null; zz 2; wpa RECONNECT >/dev/null",
        "    n=0; while [ \"$(wpa STATUS | field wpa_state)\" != COMPLETED ]; do n=$((n + 1)); [ $n -le 30 ] || break; zz 1; done",
        "    echo \"both bands again: $(wpa STATUS | field wpa_state) $(wpa STATUS | field freq) MHz\"",
        "}",
        "down() { client_mode && client_off \"home Wi-Fi off\"; route_down; ip route flush table $T 2>/dev/null; status off; }",
        "umask 077",
        "case $1 in",
        "    down) down; exit 0 ;;",
        "    saved) saved; exit 0 ;;",
        "    seen) seen; exit 0 ;;",
        "    now) now_on \"$2\"; exit $? ;;",
        "    back) back; exit 0 ;;",
        "    join) join \"$2\"; exit $? ;;",
        "    forget) forget \"$2\"; exit $? ;;",
        "    ap2) case $2 in up) a2up \"$3\" \"$4\"; exit $? ;; down) a2down; exit $? ;; status) a2status; exit 0 ;; esac",
        "        echo \"ap2 up [projection | CH WIDTH] | ap2 down | ap2 status\"; exit 2 ;;",
        "    client5) c5; exit $? ;;",
        "    client24) c24; exit $? ;;",
        "esac",
        "trap 'down; say stopped; exit 0' TERM   # never left with the hotspot off when it was on",
        "no_route",
        "rmdir $A2/lock 2>/dev/null   # an ap2 change cut off by a restart or a stopped keeper",
        "tick() { t0=$(now); sleep $nap; d=$(($(now) - t0)); [ $d -le $((nap + 60)) ] || woke $d; }",
        "while :; do",
        "    keep",
        "    tick",
        "done");
}
