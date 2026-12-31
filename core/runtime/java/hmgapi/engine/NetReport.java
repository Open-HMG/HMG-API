package hmgapi.engine;

import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The Car Report's "network": what a maintainer needs to see why projection or a
 * mod's network asks don't get through on a car (the Ioniq 6's firewall let wireless
 * CarPlay find the car, then dropped it):
 *
 *   firewall_services  init services that load a firewall (an iptables script), their
 *                      state and the stock script (from the car's own image)
 *   iptables           the rules (iptables/ip6tables -S, filter, nat, mangle) and each
 *                      table's counters (-L -n -v -x: "4 counters" is filter's, as before;
 *                      "4 nat counters", "4 mangle counters", "6 mangle counters"), model-level,
 *                      from the stock image. A packet counted out in filter can still be dropped
 *                      later, in mangle or nat POSTROUTING: only those tables' counters show it
 *   interfaces, routes, route_rules, sysctl
 *   drops              the kernel's firewall log lines (NFLOG, LOG), the last 100
 *   hmgapi             HMG-API's own rules in (net.applied), its network keeper's log, and
 *                      the end of the Wi-Fi keeper's log (wifi_log: home Wi-Fi and the second
 *                      hotspot), scrubbed as in the problem log: no network names, no IP addresses.
 *                      Both with seconds since the first line instead of dates and clock times
 *                      (Clock): in a public issue those would say when the car was parked at home
 *
 * Addresses can be personal (a phone's link-local IPv6 comes from its MAC; the modem's
 * address is the car's), so outside the rules: MACs removed, IPv6 interface ids
 * removed, public IPv4 cut to its first two numbers. Commands come from PATH (hmgapid
 * sets the unit's), so a test can stand in for them.
 */
final class NetReport {
    private NetReport() {}

    static Map<String, Object> collect(Engine e) {
        Map<String, Object> n = new LinkedHashMap<String, Object>();
        n.put("firewall_services", services(e));
        Map<String, Object> ipt = new LinkedHashMap<String, Object>();
        for (String v : new String[] { "4", "6" }) {
            for (String t : new String[] { "filter", "nat", "mangle" }) {
                if ("6".equals(v) && "nat".equals(t)) continue;
                // scrubbed like the routes: Android's own chains (netd's st_*, bw_*, natctrl_*) hold
                // the unit's mobile-data address and its carrier's servers, filled in at runtime
                ipt.put(v + " " + t, scrub(run(tool(v), "-t", t, "-S")));
            }
            ipt.put(v + " counters", scrub(run(tool(v), "-L", "-n", "-v", "-x")));
            for (String t : new String[] { "nat", "mangle" }) {
                if ("6".equals(v) && "nat".equals(t)) continue;
                ipt.put(v + " " + t + " counters", scrub(run(tool(v), "-t", t, "-L", "-n", "-v", "-x")));
            }
        }
        n.put("iptables", ipt);
        n.put("interfaces", scrub(run("ip", "-o", "addr", "show")));
        n.put("links", scrub(run("ip", "-o", "link", "show")));
        Map<String, Object> routes = new LinkedHashMap<String, Object>();
        routes.put("4", scrub(run("ip", "-4", "route", "show", "table", "all")));
        routes.put("6", scrub(run("ip", "-6", "route", "show", "table", "all")));
        n.put("routes", routes);
        Map<String, Object> rr = new LinkedHashMap<String, Object>();
        rr.put("4", scrub(run("ip", "-4", "rule", "show")));
        rr.put("6", scrub(run("ip", "-6", "rule", "show")));
        n.put("route_rules", rr);
        Map<String, Object> sc = new LinkedHashMap<String, Object>();
        for (String k : new String[] { "net/ipv4/ip_forward", "net/ipv6/conf/all/forwarding", "net/ipv6/conf/wlan0/disable_ipv6",
                "net/ipv6/conf/wlan0/accept_ra", "net/ipv4/conf/wlan0/rp_filter", "net/ipv4/conf/all/rp_filter" }) {
            try {
                File f = new File(e.root + "/proc/sys/" + k);
                if (f.isFile()) sc.put(k.replace('/', '.'), Engine.read(f).trim());
            } catch (Exception x) {
                // unreadable: left out
            }
        }
        n.put("sysctl", sc);
        List<Object> drops = new ArrayList<Object>();
        String[] kl = run("dmesg").split("\n");
        for (String l : kl) if (l.contains("NFLOG") || (l.contains(" IN=") && l.contains(" OUT="))) drops.add(scrub(l));
        n.put("drops", drops.size() > 100 ? new ArrayList<Object>(drops.subList(drops.size() - 100, drops.size())) : drops);
        Map<String, Object> own = new LinkedHashMap<String, Object>();
        File applied = new File(e.stateDir, "net.applied");
        int rules = 0;
        try {
            if (applied.isFile()) for (String l : Engine.read(applied).split("\n")) if (l.startsWith("ipt ")) rules++;
        } catch (Exception x) {
            // left at 0
        }
        own.put("rules_in", (long) rules);
        own.put("keeper_log", tail(new File(e.data, "logs/hmgapi/net.log"), 40));
        own.put("wifi_log", wifiTail(e, 60));
        n.put("hmgapi", own);
        return n;
    }

    static String tool(String v) {
        return "6".equals(v) ? "ip6tables" : "iptables";
    }

    static String run(String... cmd) {
        try {
            Engine.Run r = Engine.exec(cmd);
            String t = r.text.length() > 64 * 1024 ? r.text.substring(0, 64 * 1024) + "\n[cut at 64 KB]" : r.text;
            return r.code == 0 ? t : t + (t.endsWith("\n") || t.isEmpty() ? "" : "\n") + "[exit " + r.code + "]";
        } catch (Exception x) {
            return "[" + cmd[0] + ": " + x.getMessage() + "]";
        }
    }

    /** init services that run a script calling iptables, or are named like a firewall */
    static List<Object> services(Engine e) {
        List<Object> out = new ArrayList<Object>();
        File[] rcs = new File(e.root + "/").listFiles();
        if (rcs == null) return out;
        java.util.Arrays.sort(rcs);
        for (File rc : rcs) {
            if (!rc.getName().startsWith("init") || !rc.getName().endsWith(".rc") || !rc.isFile()) continue;
            String text;
            try {
                text = Engine.read(rc);
            } catch (Exception x) {
                continue;
            }
            for (String l : text.split("\n")) {
                String[] w = l.trim().split("\\s+");
                if (w.length < 3 || !"service".equals(w[0])) continue;
                String script = w[2].endsWith(".sh") ? w[2] : w[2].endsWith("/sh") && w.length > 3 ? w[3] : null, body = null;
                if (script != null && script.startsWith("/system/")) {
                    try {
                        File f = new File(e.root + script);
                        if (f.isFile() && f.length() < 64 * 1024) body = Engine.read(f);
                    } catch (Exception x) {
                        // unreadable
                    }
                }
                boolean named = w[1].matches("(?i).*(ipt|firewall|netfilter|fw).*");
                if (!named && (body == null || !body.contains("iptables"))) continue;
                Map<String, Object> s = new LinkedHashMap<String, Object>();
                s.put("service", w[1]);
                s.put("rc", rc.getName());
                s.put("command", l.trim().substring(l.trim().indexOf(w[2])));
                s.put("state", e.getprop("init.svc." + w[1]));
                if (body != null) s.put("script", macs(body));
                out.add(s);
            }
        }
        return out;
    }

    static final Pattern MAC_FIELD = Pattern.compile("MAC=\\S*");
    static final Pattern V4 = Pattern.compile("(?<![\\d.])(\\d{1,3})\\.(\\d{1,3})\\.(\\d{1,3})\\.(\\d{1,3})(?![\\d.])");
    static final Pattern V6 = Pattern.compile("(?i)(?<![0-9a-f:])([0-9a-f]{1,4}(?::[0-9a-f]{1,4}){7}|[0-9a-f]{0,4}(?::[0-9a-f]{0,4})*::(?:[0-9a-f]{1,4}(?::[0-9a-f]{1,4})*)?)(?![0-9a-f:])");

    /** MAC addresses out (the stock firewall script: the rest is the stock image's) */
    static String macs(String s) {
        return Report.SECRETS[0].matcher(MAC_FIELD.matcher(s).replaceAll("MAC=[removed]")).replaceAll("[removed]");
    }

    /** MACs, IPv6 interface ids and public IPv4 out (interfaces, routes, logged packets) */
    static String scrub(String s) {
        s = macs(s);
        Matcher m = V6.matcher(s);
        StringBuffer b = new StringBuffer();
        while (m.find()) {
            String a = m.group(1).toLowerCase(), r;
            if (a.equals("::") || a.equals("::1") || a.startsWith("ff")) r = a;   // unspecified, loopback, multicast
            else if (a.startsWith("fe80")) r = "fe80::[removed]";
            else r = a.split(":")[0] + ":[removed]";
            m.appendReplacement(b, Matcher.quoteReplacement(r));
        }
        m.appendTail(b);
        m = V4.matcher(b.toString());
        b = new StringBuffer();
        while (m.find()) {
            int a = Integer.parseInt(m.group(1)), c = Integer.parseInt(m.group(2));
            boolean keep = a == 10 || a == 127 || a == 0 || a >= 224 || (a == 192 && c == 168) || (a == 172 && c >= 16 && c <= 31) || (a == 169 && c == 254);
            m.appendReplacement(b, keep ? m.group() : m.group(1) + "." + m.group(2) + ".x.x");
        }
        m.appendTail(b);
        return b.toString();
    }

    /** a longer gap than this between two lines isn't given: it's how long the car stood */
    static final long GAP_S = 600;

    /**
     * A keeper's log for a public report: "+30 s " (since the first line) for the date and time its
     * say starts each line with. After more than GAP_S, or with the clock set back, only that it was
     * later, and the count starts again. A line with no time of its own stays without one
     */
    static final class Clock {
        private final java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("MM-dd HH:mm:ss ", java.util.Locale.US);
        private long first = -1, last;

        Clock() {
            f.setTimeZone(java.util.TimeZone.getTimeZone("UTC"));   // only differences count: no summer time in them
        }

        String since(String time) {
            if (time.isEmpty()) return "";
            java.util.Date d = f.parse(time, new java.text.ParsePosition(0));
            if (d == null) return "";
            long t = d.getTime() / 1000;
            boolean later = first >= 0 && (t < last || t - last > GAP_S);
            if (first < 0 || later) first = t;
            last = t;
            return (later ? "(later) " : "") + "+" + (t - first) + " s ";
        }
    }

    /** a date and time further on in a keeper's line, where it quotes another of its own: out too */
    static final Pattern LATER_TIME = Pattern.compile("(?<!\\d)(\\d{4}-)?\\d\\d-\\d\\d \\d\\d:\\d\\d:\\d\\d(\\.\\d+)?(?!\\d) ?");

    /** a keeper's line after its own time (time: that, or empty) */
    static String text(String l, String time) {
        return LATER_TIME.matcher(l.substring(time.length())).replaceAll("");
    }

    /** the last n lines of a log, scrubbed like everything else outside the rules */
    static List<Object> tail(File f, int n) {
        List<Object> out = new ArrayList<Object>();
        try {
            if (!f.isFile()) return out;
            String[] ls = Engine.read(f).split("\n");
            Clock c = new Clock();
            for (int i = Math.max(0, ls.length - n); i < ls.length; i++) {
                Matcher m = ProblemLog.WIFI_TIME.matcher(ls[i]);
                String time = m.find() ? m.group() : "";
                out.add(c.since(time) + scrub(text(ls[i], time)));
            }
        } catch (Exception x) {
            // unreadable: empty
        }
        return out;
    }

    /**
     * the last n lines of the Wi-Fi keeper's log (wifi.log, after hmgapid's one older file), scrubbed
     * as the problem log does: the saved and seen networks' names, anything after "ssid=", "psk=" and
     * the like, and every IP address out. The times are Clock's, and how long a suspend took is out too
     */
    static List<Object> wifiTail(Engine e, int n) {
        List<String> ls = new ArrayList<String>();
        for (String name : new String[] { "wifi.log.1", "wifi.log" }) {
            try {
                File f = new File(e.data, "logs/hmgapi/" + name);
                if (f.isFile()) for (String l : Engine.read(f).split("\n")) if (!l.trim().isEmpty()) ls.add(l);
            } catch (Exception x) {
                // unreadable: left out
            }
        }
        List<Object> out = new ArrayList<Object>();
        if (ls.isEmpty()) return out;
        List<String> names = ProblemLog.networkNames(e);
        Clock c = new Clock();
        for (String l : ls.subList(Math.max(0, ls.size() - n), ls.size())) {
            Matcher m = ProblemLog.WIFI_TIME.matcher(l);
            String time = m.find() ? m.group() : "";
            out.add(c.since(time) + ProblemLog.scrubWifi(text(l, time), names).replaceAll("(from a suspend) \\(\\d+ s\\)", "$1"));
        }
        return out;
    }

    static final Pattern CHAIN = Pattern.compile("^Chain (\\S+) ");
    static final Pattern COUNTED = Pattern.compile("^\\s*(\\d+)\\s+\\d+\\s+(DROP|REJECT)\\b");

    /**
     * the packets HMG-API's own chains (HMGAPI_*) dropped or refused, per table and chain with any,
     * from the counters: "4 mangle HMGAPI_HOMECELL 429". Nothing when none was counted
     */
    @SuppressWarnings("unchecked")
    static List<String> ownDrops(Map<String, Object> ipt) {
        List<String> out = new ArrayList<String>();
        for (Map.Entry<String, Object> en : ipt.entrySet()) {
            String k = en.getKey();
            if (!k.endsWith(" counters")) continue;
            String[] w = k.split(" ");
            String table = w.length == 2 ? w[0] + " filter" : w[0] + " " + w[1];
            Map<String, Long> per = new LinkedHashMap<String, Long>();
            String chain = null;
            for (String l : String.valueOf(en.getValue()).split("\n")) {
                Matcher c = CHAIN.matcher(l);
                if (c.find()) { chain = c.group(1); continue; }
                if (chain == null || !chain.startsWith("HMGAPI_")) continue;
                Matcher m = COUNTED.matcher(l);
                if (!m.find()) continue;
                long p = Long.parseLong(m.group(1));
                if (p > 0) per.put(chain, (per.containsKey(chain) ? per.get(chain) : 0L) + p);
            }
            for (Map.Entry<String, Long> c : per.entrySet()) out.add(table + " " + c.getKey() + " " + c.getValue());
        }
        return out;
    }

    /**
     * the tables whose counters couldn't be read ("IPv4 mangle not readable"), or not to their end:
     * "none" about those would rule HMG-API out with nothing to say so
     */
    static List<String> unread(Map<String, Object> ipt) {
        List<String> out = new ArrayList<String>();
        for (Map.Entry<String, Object> en : ipt.entrySet()) {
            String k = en.getKey(), t = String.valueOf(en.getValue());
            if (!k.endsWith(" counters")) continue;
            String[] w = k.split(" ");
            String table = "IPv" + w[0] + " " + (w.length == 2 ? "filter" : w[1]);
            // (a line that starts with it: a tool's own warning can come first)
            if (!("\n" + t).contains("\nChain ") || t.contains("\n[exit ")) out.add(table + " not readable");
            else if (t.contains("\n[cut at ")) out.add(table + " not read to its end");
        }
        return out;
    }

    /** one line for the owner and the issue: the firewall, its policies, HMG-API's rules */
    @SuppressWarnings("unchecked")
    static String summary(Map<String, Object> n) {
        StringBuilder b = new StringBuilder();
        List<Object> svcs = (List<Object>) n.get("firewall_services");
        if (svcs.isEmpty()) b.append("no firewall service found");
        else {
            for (Object o : svcs) {
                Map<String, Object> s = (Map<String, Object>) o;
                b.append(b.length() == 0 ? "firewall " : ", ").append(s.get("service")).append(" (").append(s.get("state")).append(")");
            }
        }
        Map<String, Object> ipt = (Map<String, Object>) n.get("iptables");
        for (String v : new String[] { "4", "6" }) {
            String f = String.valueOf(ipt.get(v + " filter"));
            Matcher m = Pattern.compile("-P INPUT (\\S+)").matcher(f);
            int chains = 0;
            for (String l : f.split("\n")) if (l.startsWith("-N ")) chains++;
            b.append("; IPv").append(v).append(" input ").append(m.find() ? m.group(1) : "?").append(", ").append(chains).append(" chains");
        }
        b.append("; mods' network rules in: ").append(((Map<String, Object>) n.get("hmgapi")).get("rules_in"));
        b.append("; drops logged: ").append(((List<Object>) n.get("drops")).size());
        StringBuilder own = new StringBuilder();
        long all = 0, cell = 0;
        for (String o : ownDrops(ipt)) {
            long p = Long.parseLong(o.substring(o.lastIndexOf(' ') + 1));
            if (o.contains(" HMGAPI_CELL ")) { cell += p; continue; }   // mods kept off mobile data: a healthy car has these
            all += p;
            own.append(own.length() == 0 ? "" : ", ").append("IPv").append(o);
        }
        List<String> un = unread(ipt);
        b.append("; HMG-API's rules dropped or refused: ").append(all > 0 ? String.valueOf(all) : un.isEmpty() ? "none" : "none counted");
        for (String u : un) own.append(own.length() == 0 ? "" : ", ").append(u);
        if (own.length() > 0) b.append(" (").append(own).append(")");
        if (cell > 0) b.append("; mods kept off mobile data: ").append(cell);
        return b.toString();
    }
}
