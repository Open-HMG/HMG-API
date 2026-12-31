package hmgapi.engine;

import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * engine setting: every setting, HMG-API's own ("hmgapi") and each mod's, by key. hmgapid
 * runs it (hmgapid setting ...): the owner (adb, the HMG-API app) for any id, a mod's own app
 * for its own mod only.
 *
 *   setting list [<id>] [--json]       each setting: its value now, default, scope, applies, app or command only
 *   setting get <id> <key>             the value now (a per-profile setting: the current profile's)
 *   setting set <id> <key> <value>     on|off, a number, a choice's value, text, or JSON (list, object)
 *   setting reset <id> <key>           back to the default
 *
 * A per-profile setting is saved for the current driver profile, and refused while the car
 * hasn't said which one it is (a new install, before the head unit has started with HMG-API).
 * On a car with no driver profiles (Profiles.NO_PROFILES) it's saved for everyone.
 * After a change it says when the change takes effect: now, after Apply changes, or after a restart.
 */
final class SettingCommand {
    private SettingCommand() {}

    static final String USAGE = "usage: setting list [<id>] [--json] | get <id> <key> | set <id> <key> <value> | reset <id> <key>";

    static int run(Engine e, String[] args) throws Exception {
        String verb = args.length > 1 ? args[1] : "";
        if ("list".equals(verb)) {
            boolean json = args.length > 2 && "--json".equals(args[args.length - 1]);
            int n = args.length - (json ? 1 : 0);
            if (n > 3) return usage(e);
            List<String> ids = new ArrayList<String>();
            if (n == 3) ids.add(args[2]);
            else {
                ids.add(CoreSettings.ID);
                File[] ds = new File(e.data, "mods").listFiles();
                if (ds != null) {
                    java.util.Arrays.sort(ds);
                    for (File d : ds) if (new File(d, "settings.json").isFile()) ids.add(d.getName());
                }
            }
            List<Object> all = new ArrayList<Object>();
            for (String id : ids) {
                Target t = target(e, id);
                if (t == null) return 1;
                if (json) all.add(t.json(e));
                else t.print(e);
            }
            if (json) e.out.add(Json.write(n == 3 ? all.get(0) : all));
            return 0;
        }
        if (("get".equals(verb) || "reset".equals(verb)) && args.length != 4) return usage(e);
        if ("set".equals(verb) && args.length != 5) return usage(e);
        if (!"get".equals(verb) && !"set".equals(verb) && !"reset".equals(verb)) return usage(e);
        Target t = target(e, args[2]);
        if (t == null) return 1;
        Settings.Spec s = t.schema.get(args[3]);
        if (s == null) {
            e.out.add(args[2] + " has no setting " + args[3] + " (setting list " + args[2] + ")");
            return 1;
        }
        if ("get".equals(verb)) {
            e.out.add(show(s, t.value(e, s)));
            return 0;
        }
        Object v = null;
        if ("set".equals(verb)) {
            try {
                v = Settings.parse(s, args[4]);
            } catch (IllegalArgumentException x) {
                e.out.add(x.getMessage());
                return 2;
            }
        }
        int p = Profiles.current(e.data);
        if (s.perProfile() && p == Profiles.UNKNOWN) {
            e.out.add(s.key + " is kept per driver profile, and the car hasn't said which profile it's on yet; "
                    + "try again once the head unit has started with HMG-API");
            return 1;
        }
        t.save(e, s, v, p);
        // which setting, never its value (EngineLog)
        EngineLog.i("setting " + t.id + " " + s.key + ("set".equals(verb) ? " changed" : " back to its default")
                + (s.perProfile() && p != Profiles.NO_PROFILES ? " (for " + Profiles.name(p) + ")" : ""));
        quietPublish(e);
        e.out.add(t.id + " " + s.key + " = " + show(s, t.value(e, s))
                + (s.perProfile() ? p == Profiles.NO_PROFILES ? " (for everyone: the car has no driver profiles)" : " (for " + Profiles.name(p) + ")" : "")
                + "; " + when(s));
        return 0;
    }

    /** tells the running apps; keeps only the profile lines of publish's output (a move to per profile) */
    static void quietPublish(Engine e) throws Exception {
        int n = e.out.size();
        LiveState.publish(e);
        for (int i = e.out.size() - 1; i >= n; i--) if (!e.out.get(i).startsWith("profile: ")) e.out.remove(i);
    }

    static int usage(Engine e) {
        e.out.add(USAGE);
        return 2;
    }

    static String when(Settings.Spec s) {
        if ("live".equals(s.applies)) return "takes effect now";
        if ("apply".equals(s.applies)) return "takes effect after Apply changes (hmgapid engine apply)";
        return "takes effect after Apply changes and a restart (hmgapid engine apply, then hmgapid reboot)";
    }

    static String show(Settings.Spec s, Object v) {
        if ("toggle".equals(s.type)) return Boolean.TRUE.equals(v) ? "on" : "off";
        if (v == null) return "(not set)";
        if (v instanceof String) return (String) v;
        StringBuilder b = new StringBuilder();
        compact(b, v);
        return b.toString();
    }

    /** JSON on one line */
    @SuppressWarnings("unchecked")
    static void compact(StringBuilder b, Object v) {
        if (v instanceof Map) {
            b.append('{');
            boolean first = true;
            for (Map.Entry<String, Object> x : ((Map<String, Object>) v).entrySet()) {
                b.append(first ? "" : ", ").append(Json.write(x.getKey())).append(": ");
                compact(b, x.getValue());
                first = false;
            }
            b.append('}');
        } else if (v instanceof List) {
            b.append('[');
            boolean first = true;
            for (Object x : (List<Object>) v) {
                b.append(first ? "" : ", ");
                compact(b, x);
                first = false;
            }
            b.append(']');
        } else {
            b.append(Json.write(v));
        }
    }

    static Target target(Engine e, String id) {
        if (CoreSettings.ID.equals(id)) return new Target(id, null, core());
        if (!id.matches("[a-z0-9][a-z0-9-]{0,63}") || !new File(e.data, "mods/" + id + "/mod.json").isFile()) {
            e.out.add("no mod " + id + " installed (setting list: every id)");
            return null;
        }
        File dir = new File(e.data, "mods/" + id);
        Settings.Schema sc = Settings.of(dir);
        for (String x : sc.problems) e.out.add("problem: " + x);
        return new Target(id, dir, sc);
    }

    static Settings.Schema core() {
        Settings.Schema s = new Settings.Schema();
        s.version = Settings.SCHEMA;
        s.list.addAll(CoreSettings.LIST);
        return s;
    }

    /** One id's settings and where their values are. */
    static final class Target {
        final String id;
        final File dir;   // null: HMG-API's own
        final Settings.Schema schema;
        Map<String, Object> owner;

        Target(String id, File dir, Settings.Schema schema) {
            this.id = id;
            this.dir = dir;
            this.schema = schema;
        }

        Object value(Engine e, Settings.Spec s) {
            if (dir == null) return CoreSettings.value(e, s);
            if (owner == null) owner = Profiles.owner(e.data, dir, id, Profiles.current(e.data));
            return owner.containsKey(s.key) ? owner.get(s.key) : s.def;
        }

        /** v null: back to the default */
        void save(Engine e, Settings.Spec s, Object v, int p) throws Exception {
            owner = null;
            if (dir == null) {
                CoreSettings.set(e, s, v);
                return;
            }
            File f = s.perProfile() && Profiles.real(p) ? Profiles.file(e.data, p, id) : new File(e.data, "settings/" + id + ".json");
            Map<String, Object> m = f.isFile() ? Json.object(Engine.read(f)) : new LinkedHashMap<String, Object>();
            if (v == null) m.remove(s.key);
            else m.put(s.key, v);
            Engine.write(f, Json.write(m));
        }

        void print(Engine e) {
            int p = Profiles.current(e.data);
            e.out.add(id + (dir == null ? " (HMG-API's own)" : "") + (schema.profileKeys().isEmpty() ? ""
                    : p == Profiles.UNKNOWN ? " (per-profile values: the car hasn't said which profile yet, so defaults)"
                    : p == Profiles.NO_PROFILES ? " (per-profile values: the car has no driver profiles, so one for everyone)"
                    : " (per-profile values: " + Profiles.name(p) + "'s)") + (schema.version == 1 ? " (settings.json schema 1)" : ""));
            for (Settings.Spec s : schema.list) {
                e.out.add("  " + s.key + " = " + show(s, value(e, s)) + "    [default " + (s.hasDefault ? show(s, s.def) : "none")
                        + ", " + s.scope + ", " + s.applies + ", " + (s.ui ? "app" : "command only") + "]"
                        + (s.title != null && !s.title.equals(s.key) ? "  " + s.title : ""));
            }
        }

        Map<String, Object> json(Engine e) {
            Map<String, Object> m = new LinkedHashMap<String, Object>();
            m.put("id", id);
            m.put("schema", (long) schema.version);
            if (!schema.profileKeys().isEmpty()) m.put("profile", (long) Profiles.current(e.data));
            List<Object> l = new ArrayList<Object>();
            for (Settings.Spec s : schema.list) {
                Map<String, Object> j = s.json();
                j.put("value", value(e, s));
                l.add(j);
            }
            m.put("settings", l);
            return m;
        }
    }

    /**
     * engine settings-doc: HMG-API's own settings as the Markdown table in docs/settings.md
     * (tools/settings-doc.py puts it there and checks it's current).
     */
    static int doc(Engine e) {
        e.out.add("| Setting | Type | Default | Applies | Shown | What it is |");
        e.out.add("|---|---|---|---|---|---|");
        for (Settings.Spec s : CoreSettings.LIST) {
            String about = s.title + (s.description != null ? ". " + s.description : "");
            e.out.add("| `" + s.key + "` | " + s.type + " | `" + show(s, s.def) + "` | " + s.applies + " | "
                    + (s.ui ? "app" : "command") + " | " + about.replace("|", "\\|") + " |");
        }
        return 0;
    }
}
