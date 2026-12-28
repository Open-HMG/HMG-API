package hmgapi.app;

import java.io.ByteArrayOutputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The one list of networks on Settings > Wi-Fi, from three answers of hmgapid's: wifi scan (or seen),
 * wifi saved and wifi current. The connected network first, then the saved ones in range, the others by
 * strength, the saved ones out of range last; one row per name, with a few words on what it is. Plain
 * Java, so core/app/wifi-test.sh runs it off-car.
 */
final class WifiNets {
    private WifiNets() {}

    /** what a network takes to join: the first two can be joined, the rest can't (why()) */
    static final int PASSWORD = 0, OPEN = 1, COMPANY = 2, WEP = 3, WPA3 = 4, NAME = 5;

    static final class Net {
        final String name;
        int kind = PASSWORD;       // not seen: taken as one with a password
        int dbm;
        boolean seen, saved, connected;
        boolean looked;            // there was a scan to be missing from

        Net(String name) {
            this.name = name;
        }

        boolean usable() {
            return kind <= OPEN;
        }
    }

    /**
     * seen: "<MHz>\t<dBm>\t<flags>\t<name>" lines, a name's strongest one counts (the keeper goes by that one
     * too); a line that doesn't parse is skipped. saved: a name a line. current: the joined network, or empty.
     */
    static List<Net> merge(String seen, String saved, String current) {
        Map<String, Net> all = new LinkedHashMap<String, Net>();
        boolean looked = false;
        for (String l : seen.split("\n")) {
            String[] f = l.split("\t", 4);
            if (f.length < 4) continue;
            int dbm;
            try {
                Integer.parseInt(f[0].trim());
                dbm = Integer.parseInt(f[1].trim());
            } catch (NumberFormatException e) {
                continue;
            }
            String name = name(f[3]);
            if (name.trim().isEmpty()) continue;   // hidden: nothing to show ("My network isn't listed")
            looked = true;
            Net n = get(all, name);
            if (n.seen && n.dbm >= dbm) continue;
            n.seen = true;
            n.dbm = dbm;
            n.kind = kind(f[2], name);
        }
        for (String l : saved.split("\n")) if (!l.trim().isEmpty()) get(all, name(l)).saved = true;
        String cur = name(current);
        if (!cur.trim().isEmpty()) get(all, cur).connected = true;
        List<Net> out = new ArrayList<Net>(all.values());
        for (Net n : out) n.looked = looked;
        // a stable sort: networks of the same rank and strength stay in the order they came
        Collections.sort(out, new Comparator<Net>() {
            @Override
            public int compare(Net x, Net y) {
                int r = rank(x) - rank(y);
                return r != 0 ? r : x.seen && y.seen ? y.dbm - x.dbm : 0;
            }
        });
        return out;
    }

    private static Net get(Map<String, Net> all, String name) {
        Net n = all.get(name);
        if (n == null) all.put(name, n = new Net(name));
        return n;
    }

    private static int rank(Net n) {
        return n.connected ? 0 : n.saved && n.seen ? 1 : n.seen ? 2 : 3;
    }

    /** from a scan line's flags ("[WPA2-PSK-CCMP][ESS]"), as the keeper reads them (wifi.sh join) */
    static int kind(String flags, String name) {
        for (int i = 0; i < name.length(); i++) {
            char c = name.charAt(i);
            if (c == '"' || c == '\\' || c < ' ' || c == '\uFFFD') return NAME;   // the keeper refuses these
        }
        if (flags.contains("PSK")) return PASSWORD;
        if (flags.contains("EAP")) return COMPANY;
        if (flags.contains("WEP")) return WEP;
        if (flags.contains("SAE")) return WPA3;   // no WPA2 beside it: saved as WPA2, it would never join
        return flags.contains("WPA") ? PASSWORD : OPEN;
    }

    /** the words under a network's name */
    static String words(Net n) {
        String no = n.kind == COMPANY ? "Can't be used: company sign-in" : n.kind == WEP ? "Can't be used: WEP security"
                : n.kind == WPA3 ? "Can't be used: WPA3 only" : n.kind == NAME ? "Can't be used: characters in its name" : null;
        if (n.connected) return "Connected";
        if (n.saved) return n.seen ? (no == null ? "Saved" : "Saved. " + no) : n.looked ? "Saved, not in range" : "Saved";
        return no != null ? no : n.kind == OPEN ? "No password" : "Password";
    }

    /** why a network can't be used, and what helps; null when it can */
    static String why(Net n) {
        switch (n.kind) {
            case COMPANY: return "This network asks for a company or school sign-in. HMG-API can only use networks with one password, or none.";
            case WEP: return "This network uses WEP, an old kind of security HMG-API can't use. Set the router to WPA2.";
            case WPA3: return "This network only allows WPA3, which HMG-API can't use. Set the router to WPA2, or WPA2/WPA3.";
            case NAME: return "This network's name has a character HMG-API can't save, such as a quote or a backslash. Rename it on the router.";
            default: return null;
        }
    }

    /** 1 to 4 signal bars */
    static int bars(int dbm) {
        return dbm >= -55 ? 4 : dbm >= -65 ? 3 : dbm >= -75 ? 2 : 1;
    }

    /**
     * A name as people write it: the car's Wi-Fi client prints every byte that isn't plain ASCII as \xNN,
     * so an accent arrives as two of those (UTF-8), and the same name in the saved list as itself.
     */
    static String name(String raw) {
        if (raw.endsWith("\r")) raw = raw.substring(0, raw.length() - 1);
        if (raw.indexOf('\\') < 0) return raw;
        try {
            ByteArrayOutputStream b = new ByteArrayOutputStream();
            for (int i = 0; i < raw.length(); i++) {
                char c = raw.charAt(i);
                char d = c == '\\' && i + 1 < raw.length() ? raw.charAt(i + 1) : 0;
                if (d == 'x' && i + 3 < raw.length() && Character.digit(raw.charAt(i + 2), 16) >= 0 && Character.digit(raw.charAt(i + 3), 16) >= 0) {
                    b.write(Integer.parseInt(raw.substring(i + 2, i + 4), 16));
                    i += 3;
                } else if (d == '\\' || d == '"') {
                    b.write(d);
                    i++;
                } else {
                    int n = Character.charCount(raw.codePointAt(i));   // an emoji is two chars
                    b.write(raw.substring(i, i + n).getBytes("UTF-8"));
                    i += n - 1;
                }
            }
            return b.toString("UTF-8");
        } catch (java.io.IOException e) {
            return raw;
        }
    }

    /** for the test: list <seen> <saved, -: on stdin> <current>: a line per row | why <flags> <name> */
    /** an answer's first line, as it is but for the line break */
    static String line(String out) {
        int n = out.indexOf('\n');
        return n < 0 ? out : out.substring(0, n);
    }

    public static void main(String[] a) throws java.io.IOException {
        java.io.PrintStream out = new java.io.PrintStream(System.out, true, "UTF-8");   // whatever the test's locale
        if ("why".equals(a[0])) {
            Net n = new Net(a[2]);
            n.kind = kind(a[1], a[2]);
            out.println(why(n));
            return;
        }
        String saved = a[2];
        if ("-".equals(saved)) saved = new java.io.BufferedReader(new java.io.InputStreamReader(System.in, "UTF-8")).readLine();
        for (Net n : merge(a[1], saved, a[3])) out.println((n.seen ? bars(n.dbm) : 0) + " " + n.name + ": " + words(n));
    }
}
