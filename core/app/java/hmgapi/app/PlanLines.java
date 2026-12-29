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
            String lw = w.toLowerCase(java.util.Locale.ROOT);
            if (l.startsWith("hooks are off") || l.startsWith("safe mode is on")) {   // whole-car states, said in full
                g.get("Warnings").add(l);
            } else if (lw.equals("warning") || lw.equals("warn") || lw.equals("held") || lw.equals("problem")
                    || l.startsWith("left out:") || w.equals("nothing") && l.startsWith("nothing changed")) {
                if (l.startsWith("left out:")) rest = l.substring(9).trim();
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

    /**
     * The mods the plan's changes are for: change/update lines name them after the path
     * ("change /x a,b -> md5"), settings in brackets ("setting k = v [a]"), mod updates first
     * ("update kilowatch 1.0.0 -> 1.1.0"). Back-to-stock lines name no mod.
     */
    static java.util.Set<String> changedMods(String out) {
        java.util.Set<String> mods = new java.util.TreeSet<String>();
        if (out == null) return mods;
        for (String l : out.split("\n")) {
            String[] w = l.trim().split(" +");
            if (w.length < 2) continue;
            if ((w[0].equals("change") || w[0].equals("update")) && w[1].startsWith("/")) {
                if (w.length > 2 && !w[2].equals("->")) for (String m : w[2].split(",")) if (!m.isEmpty()) mods.add(m);
            } else if (w[0].equals("update")) {
                mods.add(w[1]);
            } else if (w[0].equals("setting")) {
                java.util.regex.Matcher m = java.util.regex.Pattern.compile("\\[([^\\]]+)\\]").matcher(l);
                if (m.find()) for (String id : m.group(1).split(",")) mods.add(id.trim());
            }
        }
        return mods;
    }

    /** Does an engine plan change /system, a file or a folder's mode (only in P: hmgapi.engine.ParkGate)? */
    static boolean filesChange(String out) {
        for (String l : out.split("\n")) {
            if (l.startsWith("change ") || l.startsWith("update ") || l.startsWith("restore ")) return true;
        }
        return false;
    }

    /** Does an engine plan change anything? */
    static boolean changes(String out) {
        for (String l : out.split("\n")) {
            if (l.startsWith("change ") || l.startsWith("update ") || l.startsWith("restore ")) return true;
            if (l.startsWith("setting ")) return true;
        }
        return false;
    }

    /** hmgapi.engine.UsbPort's words in a plan: SAID, and RESET when it can put the port back */
    static final String USB_PORT = "the USB port is in computer mode", USB_RESET = "engine usb-port reset";

    /** the USB port left in computer mode (it reads no stick and no phone): 0 no, 1 yes, 2 yes and the engine can put it back */
    static int usbPort(String out) {
        if (out != null) for (String l : out.split("\n")) if (l.startsWith("WARNING: " + USB_PORT)) return l.contains(USB_RESET) ? 2 : 1;
        return 0;
    }

    /** test: the groups for a plan read from stdin, one "heading: line" each */
    public static void main(String[] a) throws Exception {
        StringBuilder b = new StringBuilder();
        java.io.BufferedReader r = new java.io.BufferedReader(new java.io.InputStreamReader(System.in, "UTF-8"));
        for (String l; (l = r.readLine()) != null; ) b.append(l).append('\n');
        for (Map.Entry<String, List<String>> e : groups(b.toString()).entrySet()) {
            for (String l : e.getValue()) System.out.println(e.getKey() + ": " + l);
        }
        if (a.length > 0 && a[0].equals("--usb-port")) System.out.println("usb port: " + usbPort(b.toString()));
        if (a.length > 0 && a[0].equals("--changes")) System.out.println("changes: " + changes(b.toString()) + " files: " + filesChange(b.toString()));
        if (a.length > 0 && a[0].equals("--mods")) System.out.println("mods: " + changedMods(b.toString()));
    }
}
