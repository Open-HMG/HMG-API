package hmgapi.app;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * An engine plan or apply's lines, grouped for the owner by their first word (Engine's columns):
 * warnings, mod updates, system files, settings, hook limits, network, notes. Lines the owner
 * doesn't need (same, wrote, ok, md5s, the built-in safety list) are left out. Plain Java, so
 * core/app/plan-test.sh runs it off-car.
 */
final class PlanLines {
    private PlanLines() {}

    /** the groups, in the order they're shown: heading -> lines */
    static Map<String, List<String>> groups(String out) {
        Map<String, List<String>> g = new LinkedHashMap<String, List<String>>();
        for (String h : new String[] { "Warnings", "Mod updates", "System files", "Settings", "Hook limits", "Network", "Notes" }) {
            g.put(h, new ArrayList<String>());
        }
        for (String raw : out.split("\n")) {
            String l = raw.trim();
            if (l.isEmpty()) continue;
            String w = l.split("[ :]", 2)[0], rest = l.substring(w.length()).replaceFirst("^:? +", "");
            rest = rest.replaceAll(" -> [0-9a-f]{32}", "").replaceAll(" [0-9a-f]{32}\\b", "");
            if (raw.startsWith("  ")) {   // a problem's detail ("  why"), under "nothing changed: N problem(s)"
                g.get("Warnings").add(l);
                continue;
            }
            if (w.equals("same") || w.equals("wrote") || w.equals("ok") || w.equals("safety")) continue;
            if (w.equals("warning") || w.equals("warn") || w.equals("held") || w.equals("nothing") && l.startsWith("nothing changed")) {
                g.get("Warnings").add(rest.isEmpty() ? l : l.startsWith("nothing") ? l : rest);
            } else if (w.equals("update") && !rest.startsWith("/")) {
                g.get("Mod updates").add(rest);
            } else if (w.equals("change") || w.equals("update") || w.equals("restore")) {
                g.get("System files").add((w.equals("restore") ? "back to stock: " : "") + rest);
            } else if (w.equals("setting")) {
                g.get("Settings").add(rest);
            } else if (w.equals("hooks") || w.equals("optional")) {
                g.get("Hook limits").add(rest);
            } else if (w.equals("network") || w.equals("wifi")) {
                g.get("Network").add(rest);
            } else if (w.equals("note")) {
                g.get("Notes").add(rest);
            } else {
                g.get("Notes").add(l);
            }
        }
        return g;
    }

    /** test: the groups for a plan read from stdin, one "heading: line" each */
    public static void main(String[] a) throws Exception {
        StringBuilder b = new StringBuilder();
        java.io.BufferedReader r = new java.io.BufferedReader(new java.io.InputStreamReader(System.in, "UTF-8"));
        for (String l; (l = r.readLine()) != null; ) b.append(l).append('\n');
        for (Map.Entry<String, List<String>> e : groups(b.toString()).entrySet()) {
            for (String l : e.getValue()) System.out.println(e.getKey() + ": " + l);
        }
    }
}
