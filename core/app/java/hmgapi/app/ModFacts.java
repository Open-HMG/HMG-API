package hmgapi.app;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * What the last engine plan says about one mod, for its detail on the Mods screen: its lines
 * (Engine names the mods a line is for: "change /path a,b -> md5", "setting k = v [a]"), how
 * many of the hook points its mod.json asks for load here, what it changes in a few words, and a
 * row per point and car command. Plain Java, so core/app/plan-test.sh runs it off-car.
 */
final class ModFacts {
    private ModFacts() {}

    /** the line is for mod id: the id as a whole word among the line's mods (not inside a path) */
    static boolean mine(String line, String id) {
        return Pattern.compile("(^|[\\s,\\[(])" + Pattern.quote(id) + "([\\s,\\])]|$)").matcher(line).find();
    }

    static List<String> lines(String plan, String id) {
        List<String> out = new ArrayList<String>();
        if (plan == null) return out;
        for (String l : plan.split("\n")) if (mine(l, id)) out.add(l);
        return out;
    }

    /** the files the mod changes (planned or already done) */
    static List<String> files(String plan, String id) {
        List<String> out = new ArrayList<String>();
        for (String l : lines(plan, id)) {
            String[] w = l.trim().split(" +");
            if (w.length > 1 && w[1].startsWith("/") && (w[0].equals("change") || w[0].equals("update") || w[0].equals("same"))) {
                out.add(w[1] + (w[0].equals("same") ? "" : "  (with the next apply)"));
            }
        }
        return out;
    }

    /** what it changes, in a few words: "5 files, 1 setting, hotspot" */
    static String summary(String plan, String id, boolean hotspot, boolean network) {
        if (plan == null) return "Not checked yet";
        int files = files(plan, id).size(), settings = 0;
        for (String l : lines(plan, id)) if (l.startsWith("setting ")) settings++;
        List<String> p = new ArrayList<String>();
        if (files > 0) p.add(files + (files == 1 ? " file" : " files"));
        if (settings > 0) p.add(settings + (settings == 1 ? " setting" : " settings"));
        if (hotspot) p.add("hotspot");
        if (network) p.add("network rules");
        if (p.isEmpty()) return "No system files";
        StringBuilder b = new StringBuilder();
        for (String s : p) b.append(b.length() > 0 ? ", " : "").append(s);
        return b.toString();
    }

    /** a point or command's row: name, its id, the kind (Watch, Change, Replace, Command), its state here, a tag, the state's kind */
    static final class Row {
        String name, id, kind, state, tag;
        int level;   // 0 loaded, 1 limited, 2 never runs here, 3 off / not loaded

        @Override
        public String toString() {
            return name + " | " + id + " | " + kind + " | " + state + (tag == null ? "" : " | " + tag);
        }
    }

    /**
     * A point's name for people, from its id: the last part in words; a generic last word (state,
     * show…) gives the part before it; a single other word gets the part before it too, the same
     * word once ("framework.HevService.batteryConditioningSetting": "Battery conditioning setting",
     * "framework.Gear.state": "Gear", "gpm.receiver.destroy": "Receiver destroy",
     * "gpm.navigation_status.status": "Navigation status").
     */
    static String friendly(String point) {
        String[] parts = point.split("[.]");
        String last = words(parts[parts.length - 1]), prev = parts.length > 2 ? words(parts[parts.length - 2]) : "";
        String s;
        if (prev.length() > 0 && last.matches("state|value|get|set|on|changed|run|start|show|update")) s = prev;
        else if (prev.length() > 0 && !last.contains(" ")) s = prev.equals(last) || prev.endsWith(" " + last) ? prev : prev + " " + last;
        else s = last;
        return s.isEmpty() ? point : Character.toUpperCase(s.charAt(0)) + s.substring(1);
    }

    /** "batteryConditioningSetting", "navigation_status", "HevService": lower-case words ("hev") */
    private static String words(String w) {
        w = w.replaceAll("Service$|Manager$", "").replace('_', ' ');
        return w.replaceAll("([a-z0-9])([A-Z])", "$1 $2").toLowerCase(Locale.ROOT).trim();
    }

    static String kind(String mode) {
        return "observe".equals(mode) ? "Watch" : "change".equals(mode) ? "Change" : "replace".equals(mode) ? "Replace" : mode;
    }

    /**
     * A row per hook point the mod asks for (points: id -> observe|change|replace), then per car
     * command, with its state from the plan's hooks lines (HookPlan.report: every why starts
     * "hook point <id> ..."). enabled: the mod is on.
     */
    static List<Row> rows(String plan, String id, Map<String, String> points, List<String> commands, boolean enabled) {
        String refused = null;
        Map<String, String> why = new LinkedHashMap<String, String>();
        List<String> shared = new ArrayList<String>();
        for (String raw : plan == null ? new String[0] : plan.split("\n")) {
            String l = raw.replaceAll("^hooks +", "hooks ");
            if (l.startsWith("hooks " + id + " won't load: ")) refused = l.substring(("hooks " + id + " won't load: ").length());
            else if (l.startsWith("hooks " + id + ": hook point ")) {
                String rest = l.substring(("hooks " + id + ": hook point ").length());
                int sp = rest.indexOf(' ');
                if (sp > 0) why.put(rest.substring(0, sp), rest.substring(sp + 1));
            } else if (l.startsWith("hooks ") && l.endsWith(" share it") && mine(l.substring(l.indexOf(':') + 1), id)) {
                shared.add(l.substring(6, l.indexOf(':')));
            }
        }
        List<Row> out = new ArrayList<Row>();
        for (Map.Entry<String, String> p : points.entrySet()) {
            Row r = new Row();
            r.id = p.getKey();
            r.name = friendly(p.getKey());
            r.kind = kind(p.getValue());
            String w = why.get(p.getKey());
            if (!enabled) {
                r.state = "Off";
                r.level = 3;
            } else if (refused != null) {
                r.state = "Not loaded";
                r.level = 3;
            } else if (w != null && w.startsWith("allows observe hooks only")) {
                r.state = "Limited to watch";
                r.level = 1;
            } else if (w != null && w.startsWith("allows observe and change")) {
                r.state = "Limited to change";
                r.level = 1;
            } else if (w != null && w.startsWith("never runs here")) {
                r.state = "Never runs here";
                r.level = 2;
            } else {
                r.state = "Loaded";
                r.level = 0;
            }
            if (shared.contains(p.getKey())) r.tag = "Shared";
            out.add(r);
        }
        for (String c : commands) {
            Row r = new Row();
            r.id = "command " + c;
            r.name = friendly(c);
            r.kind = "Command";
            r.state = enabled ? "Asks once" : "Off";
            r.level = enabled ? 0 : 3;
            out.add(r);
        }
        return out;
    }

    /** "12 of 14 here" (hook points that load), or null when the mod asks for none */
    static String hookCount(List<Row> rows) {
        int all = 0, on = 0;
        for (Row r : rows) {
            if (r.kind.equals("Command")) continue;
            all++;
            if (r.level == 0) on++;
        }
        return all == 0 ? null : on + " of " + all + " here";
    }

    /** test: plan on stdin; args: id, then point=mode... and command:<name>... */
    public static void main(String[] a) throws Exception {
        StringBuilder b = new StringBuilder();
        java.io.BufferedReader in = new java.io.BufferedReader(new java.io.InputStreamReader(System.in, "UTF-8"));
        for (String l; (l = in.readLine()) != null; ) b.append(l).append('\n');
        Map<String, String> pts = new LinkedHashMap<String, String>();
        List<String> cmds = new ArrayList<String>();
        for (int i = 1; i < a.length; i++) {
            if (a[i].startsWith("command:")) cmds.add(a[i].substring(8));
            else pts.put(a[i].split("=")[0], a[i].split("=")[1]);
        }
        String plan = b.toString();
        List<Row> rows = rows(plan, a[0], pts, cmds, true);
        System.out.println("hooks: " + hookCount(rows));
        System.out.println("changes: " + summary(plan, a[0], true, false));
        for (String f : files(plan, a[0])) System.out.println("file: " + f);
        for (Row r : rows) System.out.println("row: " + r);
    }
}
