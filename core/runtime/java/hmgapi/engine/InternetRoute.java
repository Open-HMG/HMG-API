package hmgapi.engine;

import java.io.File;

/** Immutable snapshot for one engine command. A configured route doesn't prove reachability. */
final class InternetRoute {
    final int index; // 0 home Wi-Fi, positive bt-pan ifindex, -1 offline
    final String address, dns, reason;

    private InternetRoute(int index, String address, String dns, String reason) {
        this.index = index;
        this.address = address;
        this.dns = dns;
        this.reason = reason;
    }

    String name() {
        return index < 0 ? "none" : index == 0 ? "home-wifi" : "bluetooth-pan";
    }

    static InternetRoute select(Engine e, boolean manual) {
        if (e.host && Engine.env("HMGAPI_TEST_WEB", null) != null)
            return new InternetRoute(0, null, null, null);
        String why;
        boolean suggestConnect = false;
        try {
            File f = new File(e.data, "public/wifi.json");
            java.util.Map<String, Object> wifi = f.isFile() ? Json.object(Engine.read(f)) : null;
            Object state = wifi == null ? null : wifi.get("state");
            if ("up".equals(state)) {
                String dns = DnsLookup.server(e.root);
                if (dns != null) return new InternetRoute(0, null, dns, null);
                why = "home Wi-Fi has no lease";
            } else if ("apply".equals(state)) why = HomeWifi.APPLY;
            else if ((state == null || "off".equals(state)) && HomeWifi.on(e)) why = HomeWifi.SOON;
            else if ("failed".equals(state)) why = "home Wi-Fi joined, but its routes or DNS couldn't be set up, so HMG-API has no internet through it (tried again at every check)";
            else if (wifi != null && Boolean.TRUE.equals(wifi.get("clash")))
                why = "home Wi-Fi is off: your network uses the same addresses as the car's hotspot. Restart the head unit, then both work";
            else {
                suggestConnect = true;
                why = state == null || "off".equals(state) ? "Home Wi-Fi is off (enable it in Settings)"
                        : "home Wi-Fi isn't connected (" + state + ")";
            }
        } catch (Exception x) {
            why = "home Wi-Fi's state can't be read";
        }
        if (manual) {
            if (panBlocked(e)) {
                why += ". The car's firewall blocks Bluetooth PAN";
            } else {
                InternetRoute pan = pan(e);
                if (pan != null) return pan;
                why += ". Bluetooth PAN is unavailable. Check phone tethering and reconnect in the Bluetooth PAN app";
            }
            if (suggestConnect) why += ". Home Wi-Fi joins while the car is off, or tap Connect to home Wi-Fi in P";
        }
        return new InternetRoute(-1, null, null, why);
    }

    static boolean ipv4(String s) {
        if (s == null || !s.matches("[0-9]{1,3}(\\.[0-9]{1,3}){3}")) return false;
        String[] parts = s.split("\\.");
        for (String part : parts)
            if (Integer.parseInt(part) > 255 || (part.length() > 1 && part.startsWith("0"))) return false;
        int first = Integer.parseInt(parts[0]);
        return first > 0 && first != 127 && first < 224;
    }

    // Stock whitelist rules omit bt-pan even when DHCP succeeds.
    private static boolean panBlocked(Engine e) {
        String service = e.getprop("init.svc.iptrules");
        return service != null && !service.isEmpty();
    }

    private static InternetRoute pan(Engine e) {
        if (!"ok".equals(e.getprop("dhcp.bt-pan.result"))) return null;
        String addr = e.getprop("dhcp.bt-pan.ipaddress"), dns = e.getprop("dhcp.bt-pan.dns1");
        if (!ipv4(addr) || !ipv4(dns)) return null;
        try {
            if (e.host) return parse(addr, dns, Engine.read(new File(e.root, "pan-addr")),
                    Engine.read(new File(e.root, "pan-route")));
            Engine.Run a = Engine.exec("ip", "-o", "-4", "addr", "show", "dev", "bt-pan", "up");
            Engine.Run r = Engine.exec("ip", "-4", "route", "show", "table", "main", "dev", "bt-pan");
            return a.code == 0 && r.code == 0 ? parse(addr, dns, a.text, r.text) : null;
        } catch (Exception x) {
            return null;
        }
    }

    private static InternetRoute parse(String addr, String dns, String addresses, String routes) {
        if (!routes.matches("(?s).*?\\bdefault\\s+via\\s+.*")) return null;
        for (String line : addresses.split("\n")) {
            String[] f = line.trim().split("\\s+");
            if (f.length < 4 || !"bt-pan".equals(f[1]) || !"inet".equals(f[2])
                    || !f[3].startsWith(addr + "/") || !f[0].endsWith(":")) continue;
            int id = Integer.parseInt(f[0].substring(0, f[0].length() - 1));
            if (id > 0) return new InternetRoute(id, addr, dns, null);
        }
        return null;
    }

    /** sockaddr_in stores network bytes in memory on little-endian ARM. */
    int source() {
        if (index <= 0) return 0;
        int value = 0, shift = 0;
        for (String part : address.split("\\.")) {
            value |= Integer.parseInt(part) << shift;
            shift += 8;
        }
        return value;
    }

    boolean current(Engine e) {
        if (index == 0) return dns != null && dns.equals(DnsLookup.server(e.root));
        if (panBlocked(e)) return false;
        InternetRoute now = pan(e);
        return now != null && index == now.index && address.equals(now.address) && dns.equals(now.dns);
    }
}
