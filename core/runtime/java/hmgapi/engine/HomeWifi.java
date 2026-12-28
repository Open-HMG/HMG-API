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
 * CarPlay and Android Auto join (apMode 2) once Android has finished booting (its Wi-Fi service
 * loads and unloads the driver once to check it, which would take an AP down with it) and is 30 s
 * up, once each boot, before the phone's Bluetooth reconnects. On some builds the stock apps never start it for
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
        "# it brings the projection AP (apMode 2) up once each boot, once Android has finished booting (and 30 s up).",
        "# What's wanted: $ASKS (\"home\", \"projection <mod>\" lines; the engine writes it).",
        "#   sh wifi.sh                 keep (the service)",
        "#   sh wifi.sh down            the client off, the hotspot back as it was (the uninstaller, home Wi-Fi off)",
        "#   sh wifi.sh now [minutes] | back   home Wi-Fi on request (the car in P; 0: until out of P), and back (hmgapid wifi)",
        "#   sh wifi.sh saved | seen | join <network> | forget <network>   for HMG-API's app (hmgapid wifi);",
        "#                              join's key comes in HMGAPI_WIFI_PSK, never on the command line, or",
        "#                              HMGAPI_WIFI_PSK_FILE names a file holding it (taken as it is: over adb, a",
        "#                              key in a command line gets re-read by a shell, and a $ in it is lost)",
        "#   sh wifi.sh projection [anyway | off]   the radio back for CarPlay or Android Auto, and held for up to 30 minutes",
        "#                              with the car off (hook.Wifi.takeForProjection)",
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
        "cr='\r'",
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
        "# the car's Wi-Fi service loads and unloads the driver once at boot, to check its module: a hotspot or",
        "# client switched on before that check ends is undone (the driver gone under it, Android still saying",
        "# \"starting\"). The check ends before Android finishes booting; 30 s of uptime is a floor besides",
        "# once a boot: an app install sets sys.boot_completed to 0 for a moment, which mustn't pause the keeper",
        "settled() {",
        "    [ \"$(cat $W/settled 2>/dev/null)\" = \"$(boot)\" ] && return 0",
        "    [ \"$(getprop sys.boot_completed)\" = 1 ] && [ \"$(now)\" -ge 30 ] || return 1",
        "    boot > $W/settled",
        "}",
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
        "# 1: not written (a full or read-only /data), and the config stays as it was. Its text holds the",
        "# networks' keys: never in an answer or a log",
        "put_net() {   # $1: the new config's text; Android's owner and mode kept",
        "    umask 077",
        "    echo -n \"$1\" > $NET.hmgapi 2>/dev/null || { rm -f $NET.hmgapi; return 1; }",
        "    chown wifi:wifi $NET.hmgapi 2>/dev/null; chmod 660 $NET.hmgapi",
        "    mv $NET.hmgapi $NET 2>/dev/null || { rm -f $NET.hmgapi; return 1; }",
        "    crc_fix",
        "    return 0   # crc_fix says its own failure; the network is saved",
        "}",
        "not_written=\"the car's Wi-Fi config couldn't be written (is /data full?), so nothing changed\"",
        "# the flags of the network's strongest line in what home Wi-Fi last saw (seen: <MHz> <dBm> <flags> <name>),",
        "# as HMG-API's app goes by that line too",
        "seen_flags() {",
        "    [ -f $W/seen ] || return 0",
        "    best= bf=",
        "    while IFS=$tab read -r f sig fl name; do",
        "        [ \"$name\" = \"$1\" ] || continue",
        "        if [ -z \"$best\" ] || [ \"$sig\" -gt \"$best\" ] 2>/dev/null; then best=$sig bf=$fl; fi",
        "    done < $W/seen",
        "    echo \"$bf\"",
        "}",
        "secured() { case $(seen_flags \"$1\") in *WPA*|*WEP*|*SAE*|*PSK*|*EAP*) return 0 ;; esac; return 1; }",
        "has_key() {   # the saved network named $1 has a key",
        "    [ -f $NET ] || return 1",
        "    b= in=",
        "    while IFS= read -r l; do",
        "        case $l in network=*) in=1 b= ;; esac",
        "        [ -n \"$in\" ] || continue",
        "        b=\"$b$l$nl\"",
        "        case $l in \"}\") [ \"$(echo \"$b\" | ssid_of)\" = \"$1\" ] && case $b in *psk=*|*wep_key*) return 0 ;; esac; in= ;; esac",
        "    done < $NET",
        "    return 1",
        "}",
        "join() {",
        "    s=$1 k=$HMGAPI_WIFI_PSK",
        "    if [ -n \"$HMGAPI_WIFI_PSK_FILE\" ]; then",
        "        [ -f \"$HMGAPI_WIFI_PSK_FILE\" ] && [ -r \"$HMGAPI_WIFI_PSK_FILE\" ] || { echo \"the key file can't be read\"; return 2; }",
        "        k=; IFS= read -r k < \"$HMGAPI_WIFI_PSK_FILE\"   # no newline at its end is fine",
        "        k=${k%\"$cr\"}   # a file saved with Windows line endings",
        "        [ -n \"$k\" ] || { echo \"the key file is empty (the key goes on its first line)\"; return 2; }",
        "    fi",
        "    [ -n \"$s\" ] && [ ${#s} -le 32 ] && safe \"$s\" || { echo \"that network name can't be used\"; return 2; }",
        "    safe \"$k\" || { echo \"that key can't be used (quotes, backslashes)\"; return 2; }",
        "    if [ -n \"$k\" ] && [ ${#k} -lt 8 -o ${#k} -gt 63 ]; then echo \"a Wi-Fi key is 8 to 63 characters\"; return 2; fi",
        "    # no key for a network that has one would save it as open, and the car would never join it",
        "    fl=$(seen_flags \"$s\")",
        "    case $fl in",
        "        *PSK*|*SAE*) ;;",
        "        *EAP*) echo \"$s uses a company sign-in (WPA Enterprise): home Wi-Fi can't join those\"; return 2 ;;",
        "        *WEP*) echo \"$s uses WEP: home Wi-Fi can't join those\"; return 2 ;;",
        "    esac",
        "    [ -z \"$k\" ] && secured \"$s\" && { echo \"$s has a password (home Wi-Fi saw it secured): give its key\"; return 2; }",
        "    # nor a saved key replaced by none: forgetting the network first still allows an open one",
        "    [ -z \"$k\" ] && has_key \"$s\" && { echo \"$s is saved with a key: give it, or forget the network first to save it open\"; return 2; }",
        "    client_mode && { echo \"home Wi-Fi is on right now (parked): add networks while the car is on\"; return 1; }",
        "    # the text first, then one put_net: with no config yet, the car's own template (as its library",
        "    # does; no printf on the unit), never a file of ours written before put_net sets its owner",
        "    if [ -f $NET ]; then c=$(without \"$s\")",
        "    elif [ -f $TEMPLATE ]; then c=$(cat $TEMPLATE)",
        "    else c=\"ctrl_interface=wlan0${nl}update_config=1\"; fi",
        "    c=\"$c${nl}network={$nl\tssid=\\\"$s\\\"$nl\"",
        "    if [ -n \"$k\" ]; then c=\"$c\tpsk=\\\"$k\\\"$nl\tkey_mgmt=WPA-PSK$nl\"; else c=\"$c\tkey_mgmt=NONE$nl\"; fi",
        "    c=\"$c\tpriority=1$nl}$nl\"",
        "    put_net \"$c\" || { echo \"not saved: $not_written\"; return 1; }",
        "    echo \"saved: $s\"",
        "}",
        "forget() {",
        "    client_mode && { echo \"home Wi-Fi is on right now (parked): forget networks while the car is on\"; return 1; }",
        "    [ -f $NET ] || { echo \"forgotten: $1\"; return 0; }",
        "    put_net \"$(without \"$1\")$nl\" || { echo \"not forgotten: $not_written\"; return 1; }",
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
        "# 0: up. 1: a step failed (why: which one; no addresses or names in it): wifi.json says failed, never",
        "# up (one that was up gets one more check first: keep). 2: no gateway yet (the address still coming).",
        "# The mods' services' DNS redirect and its 127.x guard aren't steps: only those services need them, so",
        "# one refused is said and the rest stays up (dns_redirect, lo_guard)",
        "route_up() {",
        "    gw= why= new=",
        "    for r in $(ip route show dev $I 2>/dev/null | while read -r a b c rest; do [ \"$a\" = default ] && [ \"$b\" = via ] && echo $c; done); do gw=$r; done",
        "    [ -n \"$gw\" ] || gw=$(cat $W/lease 2>/dev/null | while read -r g rest; do echo $g; done)",
        "    # the keeper's own copy, for a lease that couldn't be written (/data full): Android's default route",
        "    # in main is gone after the first pass, so without it home Wi-Fi would read as searching until the",
        "    # next DHCP renewal, even with room again. Cleared where the client is no longer joined",
        "    [ -n \"$gw\" ] || gw=$lgw",
        "    [ -n \"$gw\" ] || return 2",
        "    lgw=$gw",
        "    for _ in 1 2 3 4 5 6 7 8; do ip route del default dev $I 2>/dev/null || break; done   # Android's, in main",
        "    ip route replace default via $gw dev $I table $T 2>/dev/null || { why=\"its default route (table $T) can't be put in\"; return 1; }",
        "    for r in $(ip route show dev $I 2>/dev/null | while read -r n rest; do case $n in (*/*) echo $n ;; esac; done); do",
        "        ip route replace $r dev $I table $T 2>/dev/null || { why=\"its subnet's route (table $T) can't be put in\"; return 1; }",
        "    done",
        "    d1=$(getprop dhcp.$I.dns1) d2=$(getprop dhcp.$I.dns2)",
        "    [ -n \"$d1\" ] || d1=$gw",
        "    ndc resolver setdefaultif rmnet0 >/dev/null 2>&1   # the car's own lookups: its carrier's DNS, as before",
        "    ndc_ok resolver setifdns $I '' $d1 $d2 || { why=\"the mods' DNS servers can't be set (ndc)\"; return 1; }",
        "    if [ \"$(cat $W/lease 2>/dev/null)\" != \"$gw $d1\" ]; then",
        "        for r in $(cat $W/dnsroutes 2>/dev/null); do ip route del $r dev $I 2>/dev/null; done",
        "        # each DNS route recorded as it goes in (route_down takes out what's listed): one that can't be",
        "        # recorded is taken out again at once, never left behind unlisted",
        "        true 2>/dev/null > $W/dnsroutes || { why=\"its state can't be saved in $W\"; return 1; }",
        "        for d in $d1 $d2; do   # mods' lookups through wlan0 (netd): via the gateway, unless it is the gateway",
        "            [ \"$d\" = \"$gw\" ] && continue",
        "            ip route replace $d/32 via $gw dev $I metric 1000 2>/dev/null || { why=\"the route to its DNS server can't be put in\"; return 1; }",
        "            echo $d/32 2>/dev/null >> $W/dnsroutes || { ip route del $d/32 dev $I 2>/dev/null; why=\"its state can't be saved in $W\"; return 1; }",
        "        done",
        "        echo 0 > $LOCALNET 2>/dev/null   # off before the guard goes: 127/8 from wlan0 is never unguarded",
        "        iptables -F HMGAPI_HOMELO 2>/dev/null   # the guard for the new server: lo_guard builds it",
        "        echo \"$gw $d1\" > $W/lease || { why=\"its state can't be saved in $W\"; return 1; }",
        "        new=1",
        "    fi",
        "    # checked on every pass, not only when the lease changes: the stock firewall (iptrules) restarting",
        "    # flushes INPUT and can put its own rules first",
        "    if dns_redirect $d1 && lo_guard $d1; then echo 1 > $LOCALNET 2>/dev/null; else echo 0 > $LOCALNET 2>/dev/null; fi",
        "    if [ -n \"$new\" ]; then   # said once every step above is in",
        "        say \"home Wi-Fi up: the mods that asked go through it; the car stays on mobile data\"",
        "        fresh=1   # the update check, once wifi.json says up (the engine reads it to see it's online)",
        "    fi",
        "    rm -f $W/upfail $W/upmiss",
        "    return 0",
        "}",
        "# home Wi-Fi was up at the last check: its lease written, and not by route_failed",
        "was_up() { [ -f $W/lease ] && read -r lg ld < $W/lease && [ -n \"$ld\" ] && [ \"$ld\" != - ]; }",
        "# HMGAPI_HOMEDNS: the mods' services' lookups (their resolver asks 127.0.0.1:53) sent on to the DNS",
        "# server $1. Built again when a rule is missing (a new server, the stock firewall reloaded). Refused: said",
        "# once, nothing of it left (no old server's redirect), the rest of home Wi-Fi stays up, as for lo_guard",
        "dnat_rules() { for p in udp tcp; do iptables -t nat $2 HMGAPI_HOMEDNS -m owner --gid-owner " + HOME_GID + " -p $p --dport 53 -j DNAT --to-destination $1 2>/dev/null || return 1; done; }",
        "dns_redirect() {",
        "    if ! dnat_rules $1 -C; then",
        "        iptables -t nat -N HMGAPI_HOMEDNS 2>/dev/null",
        "        { iptables -t nat -F HMGAPI_HOMEDNS 2>/dev/null && dnat_rules $1 -A; } || { iptables -t nat -F HMGAPI_HOMEDNS 2>/dev/null; dns_refused; return 1; }",
        "    fi",
        "    iptables -t nat -C OUTPUT -j HMGAPI_HOMEDNS 2>/dev/null || iptables -t nat -I OUTPUT 1 -j HMGAPI_HOMEDNS 2>/dev/null || { dns_refused; return 1; }",
        "    [ -f $W/dnsfail ] && { rm -f $W/dnsfail; say \"home Wi-Fi's DNS redirect for mods' services in now\"; }",
        "    return 0",
        "}",
        "dns_refused() {",
        "    [ -f $W/dnsfail ] && return 0",
        "    true 2>/dev/null > $W/dnsfail",
        "    say \"home Wi-Fi up, but the mods' services' DNS redirect (iptables nat) can't be put in: their lookups stay off (tried again at every check)\"",
        "}",
        "# ndc exits 0 whatever netd answered: its answer's code says (4xx, 5xx: refused)",
        "ndc_ok() {",
        "    r=$(ndc \"$@\" 2>&1) || return 1",
        "    case $r in ([45][0-9][0-9]' '*) return 1 ;; esac",
        "    return 0",
        "}",
        "# a step of route_up failed: nothing half set up stays (table 95 unreachable, the DNS redirect and guard",
        "# out), the gateway kept for the next try (Android's default route in main is gone: the lease is where",
        "# it's read from), said once for each new reason, wifi.json failed",
        "route_failed() {",
        "    route_down",
        "    [ -n \"$gw\" ] && echo \"$gw -\" > $W/lease",
        "    [ \"$(cat $W/upfail 2>/dev/null)\" = \"$why\" ] && return 0",
        "    echo \"$why\" > $W/upfail",
        "    say \"home Wi-Fi joined, but $why: the mods that asked have no internet through it (tried again at every check)\"",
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
        "# netd's DNS servers for wlan0 (the mods' lookups) go too, while it's HMG-API's client: left in, one off the",
        "# subnet (8.8.8.8, say) would be asked over mobile data once its route is gone. Not an empty list (netd",
        "# 4.4.2 takes one, but then each repeat of a lookup waits up to 20 s): the limited broadcast, which the",
        "# kernel refuses to the resolver's sockets (no SO_BROADCAST), so a lookup fails at once and nothing is",
        "# sent. First the car's own lookups back on its carrier's DNS: Android made wlan0 netd's default when",
        "# the client joined, and a route_up refused before its setdefaultif would leave them on wlan0's dead",
        "# servers. Never the car's own client's (stock_client): Android sets those itself",
        "route_down() {",
        "    client_mode && { ndc resolver setdefaultif rmnet0 >/dev/null 2>&1; ndc resolver setifdns $I '' 255.255.255.255 >/dev/null 2>&1; }",
        "    ip route flush table $T 2>/dev/null",
        "    no_route",
        "    echo 0 > $LOCALNET 2>/dev/null",
        "    for _ in 1 2 3 4; do iptables -D INPUT -j HMGAPI_HOMELO 2>/dev/null || break; done",
        "    iptables -F HMGAPI_HOMELO 2>/dev/null; iptables -X HMGAPI_HOMELO 2>/dev/null; rm -f $W/lo.*",
        "    iptables -t nat -F HMGAPI_HOMEDNS 2>/dev/null",
        "    for r in $(cat $W/dnsroutes 2>/dev/null); do ip route del $r dev $I 2>/dev/null; done",
        "    rm -f $W/dnsroutes $W/lease $W/dnsfail $W/upmiss",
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
        "    said=$(tool stop); rc=$?",
        "    m=$(echo \"$said\" | while read -r l; do case $l in ([012]) echo $l ;; esac; done) o=$(owed)",
        "    # off only when stop said so, nothing wants the hotspot and nothing is owed; stop failing or saying",
        "    # nothing is 2, so one wrong reading never leaves the hotspot off for good",
        "    if [ $rc = 0 ] && { [ \"$m\" = 1 ] || [ \"$m\" = 2 ]; }; then rm -f $W/apowed",
        "    elif [ $rc = 0 ] && [ \"$m\" = 0 ] && [ -z \"$o\" ] && ! ap_wanted; then :",
        "    else m=${o:-2}; fi",
        "    echo $m > $W/apmode",
        "    [ ! -f $W/hold ] || return 0   # asked for back already: the next check does that, sooner without the client's start",
        "    crc_fix",
        "    r=$(tool client on)",
        "    if manual && ! car_off; then say \"on request: the hotspot off, the car's Wi-Fi client on ($r)\"",
        "    else say \"the car off: the hotspot off, the car's Wi-Fi client on ($r)\"; fi",
        "}",
        "# what a failed start says comes next: the keeper tries again (down sets its own: nothing does then)",
        "# ('next', not 'again': lo_guard has its own 'again')",
        "next=\": tried again shortly\"",
        "# client off failed this many times in a row: at the third the hotspot is started anyway (on 260903 Android's",
        "# client state can rest at 4, unknown, with no client running, and never read off)",
        "coff=0",
        "client_off() {",
        "    route_down",
        "    rm -f $W/apretry   # a new switch: 10 more tries if its start fails",
        "    # the client didn't go off: still HMG-API's (the mode kept, so it isn't taken for the car's own",
        "    # client), tried again at the next check, and no hotspot start while it runs",
        "    if ! r=$(tool client off) && [ $coff -lt 2 ]; then coff=$((coff + 1)) nap=30; say \"$1: the car's Wi-Fi client didn't go off ($r)$next\"; return 1; fi",
        "    coff=0",
        "    m=$(cat $W/apmode 2>/dev/null)",
        "    case $m in 1|2) ;; 0) ap_wanted && m=2 ;; *) o=$(owed); m=${o:-2} ;; esac   # none saved (an older keeper's): as before",
        "    rm -f $W/mode $W/upfail; lgw=",
        "    if [ \"$m\" = 0 ]; then rm -f $W/apowed; say \"$1: the car's Wi-Fi client off, the hotspot left off, as it was ($r)\"; return; fi",
        "    if a=$(tool start $m); then rm -f $W/apowed; say \"$1: the car's Wi-Fi client off, the hotspot back ($r; $a)\"",
        "    else echo $m > $W/apowed; say \"$1: the car's Wi-Fi client off, the hotspot didn't come back ($r; $a)$next\"; fi",
        "}",
        "# a hotspot a failed start still owes, with the car on: again every 30 s, 10 tries a failure (each switch",
        "# and each suspend starts the count again). One WifiAp call looks first: a hotspot that's on, in either",
        "# mode (something else brought it up, a slow start came up after all, the owner's own hotspot), is",
        "# left as it is and nothing is owed; one stuck at \"starting\" is stopped and started again (after a",
        "# failed start Android can say it's starting with nothing behind it, and only a stop resets that)",
        "ap_retry() {",
        "    o=$(owed); [ -n \"$o\" ] || return 0",
        "    b=$(boot) t=$(now) n=0 lt=",
        "    [ -f $W/apretry ] && read -r rb rn rt < $W/apretry && [ \"$rb\" = \"$b\" ] && n=${rn:-0} lt=$rt",
        "    [ \"$n\" -lt 10 ] 2>/dev/null || return 0",
        "    [ -z \"$lt\" ] || [ $((t - lt)) -ge 30 ] || return 0",
        "    n=$((n + 1)); echo \"$b $n $t\" > $W/apretry",
        "    a=$(tool retry $o); rc=$?",
        "    case $rc in",
        "        0) rm -f $W/apowed $W/apretry; say \"the hotspot back, try $n ($a)\" ;;",
        "        3) rm -f $W/apowed $W/apretry; say \"the hotspot is up again (not started by this retry): left as it is\" ;;",
        "        *) say \"the hotspot still didn't come back, try $n of 10 ($a)\" ;;",
        "    esac",
        "}",
        "# the car's own Wi-Fi client, not switched on by HMG-API (its Wi-Fi settings, Tilepad): left alone",
        "stock_client() { ! client_mode && case $(getprop init.svc.wpa_supplicant)$(getprop init.svc.p2p_supplicant) in *running*) true ;; *) false ;; esac; }",
        "",
        "now() { u=0; [ -r $X/proc/uptime ] && read -r u rest < $X/proc/uptime; u=${u%.*}; echo ${u:-0}; }",
        "# home Wi-Fi's moment: the car off (its screen goes dark with it, and the stock apps end projection",
        "# then) for 30 s, or parked (the car events' rule), whichever comes first; a quick off and on again",
        "# (a stop for a moment) doesn't switch anything. A power status that can't be read (\"-\", or nothing",
        "# from the vehicle service) is never \"off\": the car may be driving, on CarPlay or Android Auto",
        "car_off() { case $pw in logic_on|adm|delay_mode|preparing_off|off) true ;; *) false ;; esac; }   # as Parking.isOff",
        "# adm: the car off, its screen (and projection) still on. Not taken under a phone in use, for 30 minutes at most",
        "off_long() {",
        "    kept=",
        "    car_off || { rm -f $W/offsince; return 1; }",
        "    t=$(now) b=$(boot)",
        "    [ -f $W/offsince ] && read -r ob ot < $W/offsince && [ \"$ob\" = \"$b\" ] || { echo \"$b $t\" > $W/offsince; ot=$t; }",
        "    [ \"$pw\" = adm ] && [ $((t - ot)) -lt 1800 ] && in_use && { kept=1; return 1; }",
        "    [ \"$p\" = 1 ] || [ $((t - ot)) -ge 30 ]",
        "}",
        "# a phone talking to the car over the hotspot right now: its neighbour entry, IPv4 or IPv6, was confirmed",
        "# lately (REACHABLE) or is being checked (DELAY, PROBE). One that left goes STALE or FAILED within about a",
        "# minute. in_use: in the last 20 s, as an entry in use can be STALE for a moment between two packets",
        "live() { [ -n \"$(ip neigh show dev $I 2>/dev/null | while read -r l; do case $l in (*REACHABLE*|*DELAY*|*PROBE*) echo 1; break ;; esac; done)\" ]; }",
        "in_use() {",
        "    if live; then lu=$(now); return 0; fi",
        "    [ -n \"$lu\" ] && [ $(($(now) - lu)) -lt 20 ]",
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
        "    mkdir -p $W; rm -f $W/hold",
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
        "# projection asks for the radio with the car off (the owner tapped Reconnect): $W/hold, \"<boot> <until>",
        "# <doors>\". It only keeps the hotspot up, as the car itself does without home Wi-Fi: nothing here holds the",
        "# head unit awake, and it ends with the car's screen, at 30 minutes, with the car on, after a restart, or",
        "# once a door opened and closed with no phone in use (the driver is gone; not in the first 2 minutes: a",
        "# passenger getting in while the phone joins). doors: ajar (not all closed, or not known, since the tap),",
        "# shut, open (one opened since). Doors that can't be read never end it, nor does an unreadable power status",
        "",
        "# HMG-API's own downloads (engine.lock: \"<command> <pid>\", left there when it's done). The update check",
        "# counts only when it may fetch mods as well (Catalog.updateCheck): cut short, the lists are fetched later",
        "busy() {",
        "    [ -f $X/data/hmgapi/state/engine.lock ] && read -r ec ep < $X/data/hmgapi/state/engine.lock || return 1",
        "    [ \"$ec\" != update-check ] || [ -f $X/data/hmgapi/settings/allow/auto_stage_updates ] || return 1",
        "    case $ec in update-check|update|catalog-install) [ -n \"$ep\" ] && [ -d $X/proc/$ep ] ;; *) return 1 ;; esac",
        "}",
        "# $W/mode goes before the hotspot is back; until wifi.json says so too (up, searching, or joined with",
        "# a step refused: failed), mods can't start it (WifiAp.attachProjection), so it's still \"switching\"",
        "answer() {",
        "    client_mode || case $(cat $PUB 2>/dev/null) in *'\"up\"'*|*'\"searching\"'*|*'\"failed\"'*) ;; *) echo \"held\"; return 0 ;; esac",
        "    echo \"switching from home Wi-Fi\"",
        "}",
        "projection() {",
        "    case $1 in \"\"|anyway) ;; off) rm -f $W/hold; echo \"not held\"; return 0 ;; *) echo \"projection [anyway | off]\"; return 2 ;; esac",
        "    [ -n \"$(wants home)\" ] || { echo \"home Wi-Fi is off\"; return 1; }",
        "    pw=$(reading power)",
        "    case $pw in delay_mode|preparing_off|off) echo \"the car's screen is off\"; return 1 ;; esac",
        "    client_mode && [ \"$1\" != anyway ] && busy && { echo \"busy: HMG-API is downloading\"; return 3; }",
        "    rm -f $W/manual   # also one the keeper hasn't acted on yet",
        "    [ \"$pw\" != on ] || client_mode || { answer; return 0; }   # the car on: nothing takes it now",
        "    mkdir -p $W",
        "    hd=ajar; [ \"$(reading doors.closed)\" = 1 ] && hd=shut",
        "    echo \"$(boot) $(($(now) + 1800)) $hd\" > $W/hold || { echo \"can't save it\"; return 1; }",
        "    answer",
        "}",
        "door() { [ -f $W/hold ] && echo \"$hb $hu $1\" > $W/hold; }   # not when it was let go meanwhile (off, Connect now)",
        "held() {",
        "    [ -f $W/hold ] || return 1",
        "    # empty: being written right now, or a power cut or full disk while it was. That one goes, as claim()",
        "    # goes by the file alone: home Wi-Fi would never come on again",
        "    read -r hb hu hd < $W/hold || { sleep 1; read -r hb hu hd < $W/hold; } || { rm -f $W/hold; return 1; }",
        "    why=",
        "    if [ \"$hb\" != \"$(boot)\" ]; then why=\"a restart\"",
        "    elif ! [ \"$(now)\" -lt \"$hu\" ] 2>/dev/null; then why=\"30 minutes are up\"",
        "    else",
        "        case $pw in on) why=\"the car is on\" ;; delay_mode|preparing_off|off) why=\"the car's screen is off\" ;; esac",
        "        case $hd$(reading doors.closed) in",
        "            ajar1) door shut ;;",
        "            shut0) door open ;;",
        "            open1) [ \"$(now)\" -lt $((hu - 1680)) ] || in_use || why=\"a door opened and closed\" ;;",
        "        esac",
        "    fi",
        "    [ -n \"$why\" ] || return 0",
        "    rm -f $W/hold; say \"the car's Wi-Fi not held for projection any more: $why\"",
        "    return 1",
        "}",
        "# before client_on: the radio is home Wi-Fi's from here on, said before the hotspot goes off, as the switch",
        "# takes a while: asked meanwhile, projection() says \"switching\" and no mod starts the hotspot under it",
        "# (WifiAp.attachProjection). Fails when the owner asked for projection since this check began: projection()",
        "# writes, then looks at $W/mode; this writes $W/mode, then looks. So one of the two always sees the other",
        "claim() {",
        "    boot > $W/mode",
        "    if [ -f $W/hold ] || ! { car_off || [ -f $W/manual ]; }; then rm -f $W/mode; return 1; fi",
        "    status searching",
        "}",
        "",
        "# ---- the projection AP: up once each boot (and after a QuickBoot suspend) for the mods that ask;",
        "# then the car's. A mod attaching a phone asks again itself (hmgapi.hook.Wifi.projectionAp).",
        "nap=10 apn=0",
        "ap_keep() {",
        "    mods=$(wants projection)",
        "    [ -n \"$mods\" ] || return 0",
        "    [ \"$(cat $W/ap.boot 2>/dev/null)\" = \"$(boot)\" ] && return 0",
        "    nap=2   # until it's up: the phone's Bluetooth reconnects early",
        "    client_mode && return 0   # home Wi-Fi has the radio: it brings the AP back itself",
        "    # Android said it's on, but there was no $I (a USB Wi-Fi adapter not plugged in yet, #386): once there is",
        "    [ \"$(cat $W/ap.noif 2>/dev/null)\" = \"$(boot)\" ] && [ ! -e $X/sys/class/net/$I ] && { nap=10; return 0; }",
        "    r=$(tool ensure-projection); rc=$?   # WifiAp checked the AP and client through Android",
        "    if [ $rc = 0 ]; then",
        "        boot > $W/ap.boot; nap=10 apn=0; say \"projection AP: $r (requested by $(echo $mods))\"",
        "    elif [ $rc = 3 ]; then",
        "        boot > $W/ap.noif; nap=10 apn=0; say \"projection AP: $r; looked at again once there is\"",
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
        "    rm -f $W/ap.boot $W/ap.fail $W/ap.noif $W/apretry; apn=0",
        "    setprop sys.hmgapi.ap.restarted 0   # WifiAp.Look: a restart from before the suspend doesn't count either",
        "    [ -n \"$(wants projection)\" ] && say \"back from a suspend ($1 s): the projection AP checked again\"",
        "}",
        "",
        "keep() {",
        "    mkdir -p $W",
        "    nap=10",
        "    wifi_svc || { nap=2; return; }   # from boot: Android's Wi-Fi service isn't there yet",
        "    settled || { nap=2; return; }    # ... or its boot-time driver check isn't over",
        "    # HMG-API's client from before a restart (Android remembers \"Wi-Fi on\"): the hotspot back first",
        "    if [ -f $W/mode ] && ! client_mode; then",
        "        boot > $W/mode",
        "        client_off \"after a restart while home Wi-Fi was on\"",
        "    elif client_mode && [ -z \"$(wants home)\" ]; then   # home Wi-Fi switched off, a client off that failed: again",
        "        client_off \"home Wi-Fi off\"",
        "    fi",
        "    ap_keep",
        "    [ -n \"$(wants home)\" ] || { status off; return; }",
        "    if stock_client; then status stock; return; fi",
        "    pw=$(reading power) p=$(reading parked)",
        "    client_mode || { { [ \"$pw\" = on ] || held; } && ap_retry; }   # an owed hotspot, during a projection hold too",
        "    if held; then",
        "        if client_mode; then echo 2 > $W/apmode; rm -f $W/ap.boot; client_off \"asked for by projection\"; fi",
        "        off_long   # its clock goes on meanwhile",
        "        [ $nap -lt 5 ] || nap=5   # to see a door open and close",
        "        status projection; return",
        "    fi",
        "    if client_mode; then",
        "        [ \"$pw\" = on ] && rm -f $W/offsince",
        "        if car_off; then [ -f $W/offsince ] || echo \"$(boot) $(now)\" > $W/offsince",
        "        elif [ -f $W/offsince ]; then   # it came on with the car off, and the status can't be read just now",
        "            if [ \"$(reading gear.park)\" = 0 ]; then client_off \"out of P\"; status waiting; return; fi",
        "        else   # on, or not readable since before \"Connect now\"",
        "            if manual; then",
        "                if [ \"$(reading gear.park)\" != 1 ]; then rm -f $W/manual; client_off \"out of P\"; status waiting; return; fi",
        "            else",
        "                client_off \"back to the car's Wi-Fi (the car is on)\"; status waiting; return",
        "            fi",
        "        fi",
        "        st=$(wpa STATUS)",
        "        up=2",
        "        [ \"$(echo \"$st\" | field wpa_state)\" = COMPLETED ] && { route_up; up=$?; }",
        "        if [ $up = 0 ]; then",
        "            rssi=$(wpa SIGNAL_POLL | field RSSI)",
        "            status up \"$rssi\" \"$(echo \"$st\" | field freq)\"",
        "            [ -z \"$fresh\" ] || { fresh=; update_check; }",
        "        elif [ $up = 1 ] && was_up && [ ! -f $W/upmiss ] && echo \"$why\" 2>/dev/null > $W/upmiss; then",
        "            # up until now: one refused step (ndc busy for a moment, the address gone in a renewal) doesn't",
        "            # cut it. A second failed check in a row does (and the first, when upmiss can't be written)",
        "            say \"home Wi-Fi: $why, for one check: still up, tried again at the next\"",
        "            # the gateway found now, not the lease's old one (the client may have moved to another",
        "            # network), and no longer up by the lease: the next check builds every step again",
        "            echo \"$gw -\" 2>/dev/null > $W/lease",
        "            status up \"$(wpa SIGNAL_POLL | field RSSI)\" \"$(echo \"$st\" | field freq)\"",
        "        elif [ $up = 1 ]; then",
        "            route_failed",
        "            status failed",
        "        else",
        "            lgw=",
        "            [ -f $W/lease ] && { route_down; rm -f $W/upfail; say \"home Wi-Fi lost\"; }",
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
        "        if [ -n \"$(saved)\" ]; then",
        "            claim || { nap=2; return; }   # asked for just now: seen by the next check",
        "            client_on; status searching; return",
        "        fi",
        "        status nonetworks; return",
        "    fi",
        "    if [ -z \"$kept\" ]; then told=; status waiting; return; fi",
        "    [ -n \"$told\" ] || say \"the car off, but a phone is using the car's Wi-Fi: home Wi-Fi waits, for 30 minutes at most\"",
        "    told=1; status projection",
        "}",
        "# home Wi-Fi off, the uninstaller, the service stopped: table 95's unreachable default out too (the",
        "# network keeper's fwmark rule goes with home Wi-Fi; until then, marked traffic is still dropped on rmnet)",
        "down() { coff=2 next=\": not tried again (HMG-API's Wi-Fi keeper stops here)\"; client_mode && client_off \"home Wi-Fi off\"; route_down; ip route flush table $T 2>/dev/null; status off; }",
        "umask 077",
        "case $1 in",
        "    down) down; exit 0 ;;",
        "    saved) saved; exit 0 ;;",
        "    seen) seen; exit 0 ;;",
        "    now) now_on \"$2\"; exit $? ;;",
        "    back) back; exit 0 ;;",
        "    projection) projection \"$2\"; exit $? ;;",
        "    join) join \"$2\"; exit $? ;;",
        "    forget) forget \"$2\"; exit $? ;;",
        "    *[!0-9a-f]*) echo \"wifi.sh: unknown: $1\"; exit 2 ;;   # never a second keeper. The service's own argument is its hash",
        "esac",
        "trap 'down; say stopped; exit 0' TERM   # never left with the hotspot off when it was on",
        "no_route",
        "tick() {",
        "    t0=$(now)",
        "    if client_mode; then k=0; while sleep 2; k=$((k + 2)); [ $k -lt $nap ] && [ ! -f $W/hold ]; do :; done   # a request is seen within 2 s",
        "    else sleep $nap; fi",
        "    d=$(($(now) - t0)); [ $d -le $((nap + 60)) ] || woke $d",
        "}",
        "while :; do",
        "    keep",
        "    tick",
        "done");
}
