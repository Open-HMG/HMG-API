package hmgapi.engine;

import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * The settings schema: what every setting says about itself, HMG-API's own (CoreSettings) and
 * each mod's (settings.json). docs/settings.md is the guide; this is the one place that reads it.
 *
 *   {"schema": 2, "settings": [
 *     {"key": "seat", "type": "choice", "title": "Seat", "default": "low",
 *      "scope": "profile", "applies": "live", "ui": true,
 *      "options": [{"value": "low", "title": "Low"}, {"value": "high", "title": "High"}]}]}
 *
 * Every setting says (schema 2, required):
 *   key      [a-z][a-z0-9_]* (48 at most), unique in the file
 *   type     toggle | choice | number | text, or (command only, "ui": false) list | object | json
 *   default  a value of that type. Every profile starts with it, and Guest goes back to it when
 *            the car logs Guest off
 *   scope    global (one value for every driver profile) | profile (Guest, Profile 1 and
 *            Profile 2 each keep their own)
 *   applies  live (running code sees it at once) | apply (Apply changes rebuilds what it changes)
 *            | restart (after Apply changes, the head unit restarts)
 *   ui       true: shown in the HMG-API app; false: only the command (hmgapid setting) sees it
 *   title    required when "ui" is true
 * Optional: description, warning, private, options (choice), min/max (number), pattern (text).
 *
 * Rules: a "profile" setting is "live" and not "private"; a setting a "when" uses (mod.json,
 * patches.json) is "global" and "apply" or "restart"; a "private" setting has "ui": false.
 *
 * A settings.json without "schema" is schema 1 (before this). It's read as far as it can be:
 * scope global, applies live (apply if a "when" uses it), ui true (false if private), title
 * the key; a missing default stays missing (the mod's code had its own). upgrade() writes
 * schema 2 for the author (engine settings-upgrade, the SDK's bin/upgrade-settings.sh).
 */
public final class Settings {
    private Settings() {}

    public static final int SCHEMA = 2;
    static final String[] TYPES = { "toggle", "choice", "number", "text", "list", "object", "json" };
    static final String[] SCOPES = { "global", "profile" };
    static final String[] APPLIES = { "live", "apply", "restart" };

    /** One setting. */
    public static final class Spec {
        public String key, type, title, description, warning, scope, applies, pattern;
        public Object def;
        public boolean hasDefault, ui, priv;
        public List<Map<String, Object>> options;
        public Long min, max;
        /** HMG-API's own settings only: where the value is kept (CoreSettings) */
        String store;

        public boolean perProfile() {
            return "profile".equals(scope);
        }

        /** the schema 2 form */
        public Map<String, Object> json() {
            Map<String, Object> m = new LinkedHashMap<String, Object>();
            m.put("key", key);
            m.put("type", type);
            if (title != null) m.put("title", title);
            if (description != null) m.put("description", description);
            if (warning != null) m.put("warning", warning);
            if (hasDefault) m.put("default", def);
            m.put("scope", scope);
            m.put("applies", applies);
            m.put("ui", ui);
            if (priv) m.put("private", true);
            if (options != null) m.put("options", options);
            if (min != null) m.put("min", min);
            if (max != null) m.put("max", max);
            if (pattern != null) m.put("pattern", pattern);
            return m;
        }
    }

    /** A settings.json, read. */
    public static final class Schema {
        /** the file's schema: 2, 1 (no "schema"), 0 (no settings.json) */
        public int version;
        public final List<Spec> list = new ArrayList<Spec>();
        /** schema 1: what was filled in, one line per setting and field */
        public final List<String> filled = new ArrayList<String>();
        /** what's wrong with it (the install refuses it) */
        public final List<String> problems = new ArrayList<String>();

        public Spec get(String key) {
            for (Spec s : list) if (s.key.equals(key)) return s;
            return null;
        }

        public Set<String> profileKeys() {
            Set<String> out = new LinkedHashSet<String>();
            for (Spec s : list) if (s.perProfile()) out.add(s.key);
            return out;
        }

        /** the declared defaults (a schema 1 setting without one: left out) */
        public Map<String, Object> defaults() {
            Map<String, Object> out = new LinkedHashMap<String, Object>();
            for (Spec s : list) if (s.hasDefault) out.put(s.key, s.def);
            return out;
        }

        public Map<String, Object> json() {
            Map<String, Object> m = new LinkedHashMap<String, Object>();
            m.put("schema", (long) SCHEMA);
            List<Object> l = new ArrayList<Object>();
            for (Spec s : list) l.add(s.json());
            m.put("settings", l);
            return m;
        }
    }

    /** A mod's settings.json (its folder), never null; problems say what couldn't be read. */
    public static Schema of(File modDir) {
        return of(modDir, true);
    }

    /**
     * whens false: without reading mod.json and patches.json for the "when"s that use each
     * setting (only the rules about those, and schema 1's guess at "applies", need them). For
     * the hooks in every app process, which only need the keys, scopes and defaults.
     */
    public static Schema of(File modDir, boolean whens) {
        File sj = new File(modDir, "settings.json");
        if (!sj.isFile()) {
            Schema s = new Schema();
            s.version = 0;
            return s;
        }
        try {
            return read(Json.object(Engine.read(sj)), whens ? whenKeys(modDir) : null);
        } catch (Exception x) {
            Schema s = new Schema();
            s.version = 1;
            s.problems.add("settings.json: " + x.getMessage());
            return s;
        }
    }

    /** settings.json's object; whens: the setting keys a "when" uses (key -> where) */
    @SuppressWarnings("unchecked")
    static Schema read(Map<String, Object> json, Map<String, String> whens) {
        Schema out = new Schema();
        Object v = json.get("schema");   // schema 1 files had none (some say "version": 1)
        out.version = v == null ? 1 : v instanceof Long ? (int) (long) (Long) v : -1;
        if (out.version != 1 && out.version != SCHEMA) {
            out.problems.add("settings.json: \"schema\" is " + Json.write(v) + "; this HMG-API reads 1 and 2");
            return out;
        }
        boolean v1 = out.version == 1;
        Object list = json.get("settings");
        if (list == null) list = new ArrayList<Object>();
        if (!(list instanceof List)) {
            out.problems.add("settings.json: \"settings\" must be a list");
            return out;
        }
        Set<String> seen = new LinkedHashSet<String>();
        int n = 0;
        for (Object o : (List<Object>) list) {
            n++;
            if (!(o instanceof Map)) {
                out.problems.add("settings.json: setting " + n + " isn't an object");
                continue;
            }
            Spec s = spec((Map<String, Object>) o, v1, whens, out, "setting " + n);
            if (s == null) continue;
            if (!seen.add(s.key)) {
                if (v1) out.filled.add(s.key + ": there twice (the last one counts; schema 2 refuses it)");
                else out.problems.add("settings.json: \"" + s.key + "\" is there twice");
            }
            out.list.add(s);
        }
        return out;
    }

    @SuppressWarnings("unchecked")
    static Spec spec(Map<String, Object> m, boolean v1, Map<String, String> whens, Schema out, String where) {
        List<String> bad = out.problems;
        Spec s = new Spec();
        Object k = m.get("key");
        if (!(k instanceof String) || ((String) k).isEmpty()) {
            bad.add("settings.json: " + where + " has no \"key\"");
            return null;
        }
        s.key = (String) k;
        String at = "settings.json: \"" + s.key + "\": ";
        if (!v1 && !s.key.matches("[a-z][a-z0-9_]{0,47}")) bad.add(at + "a key is a-z, 0-9 and _, starting with a letter (48 at most)");
        s.type = str(m.get("type"));
        if (s.type == null && v1) s.type = "text";   // as the HMG-API app drew it
        if (v1 && !in(s.type, TYPES)) {
            // schema 1 checked no types: names from other languages, and anything else as the app drew it (text)
            String was = s.type;
            s.type = in(was, new String[] { "boolean", "bool" }) ? "toggle"
                    : in(was, new String[] { "int", "integer" }) ? "number" : "text";
            out.filled.add(s.key + ": type " + s.type + " (it said \"" + was + "\")");
        }
        if (s.type == null || !in(s.type, TYPES)) {
            bad.add(at + "\"type\" is " + (s.type == null ? "missing" : "\"" + s.type + "\"") + " (toggle, choice, number, text, list, object, json)");
            return s;
        }
        s.title = str(m.get("title"));
        s.description = str(m.get("description"));
        s.warning = str(m.get("warning"));
        s.pattern = str(m.get("pattern"));
        s.priv = Boolean.TRUE.equals(m.get("private"));
        if (m.get("options") instanceof List) {
            s.options = new ArrayList<Map<String, Object>>();
            for (Object o : (List<Object>) m.get("options")) {
                if (o instanceof Map && ((Map<String, Object>) o).get("value") != null) {
                    s.options.add((Map<String, Object>) o);
                } else if (v1 && o instanceof String) {
                    // schema 1 took a plain list of values
                    Map<String, Object> opt = new LinkedHashMap<String, Object>();
                    opt.put("value", o);
                    opt.put("title", o);
                    s.options.add(opt);
                    out.filled.add(s.key + ": option " + Json.write(o) + " as {\"value\": " + Json.write(o) + "}");
                } else if (v1) {
                    out.filled.add(s.key + ": an option with no \"value\" left out (" + Json.write(o) + ")");
                } else {
                    bad.add(at + "each option needs a \"value\"");
                }
            }
        }
        if (m.get("min") instanceof Long) s.min = (Long) m.get("min");
        if (m.get("max") instanceof Long) s.max = (Long) m.get("max");
        s.hasDefault = m.containsKey("default");
        s.def = m.get("default");
        String when = whens == null ? null : whens.get(s.key);

        s.scope = str(m.get("scope"));
        if (s.scope == null && v1) {
            s.scope = "global";
            out.filled.add(s.key + ": scope global (one value for every driver profile)");
        } else if (v1 && !in(s.scope, SCOPES)) {
            out.filled.add(s.key + ": scope global (it said \"" + s.scope + "\", which schema 1 didn't read)");
            s.scope = "global";
        }
        Object ui = m.get("ui");
        if (ui == null && v1) {
            s.ui = !s.priv;
            out.filled.add(s.key + ": ui " + s.ui + (s.priv ? " (it's private)" : " (the app showed it)"));
        } else if (ui instanceof Boolean) {
            s.ui = (Boolean) ui;
        } else if (ui != null) {
            bad.add(at + "\"ui\" must be true (shown in the HMG-API app) or false (the command only)");
        }
        s.applies = str(m.get("applies"));
        String old = v1 ? str(m.get("apply")) : null;   // schema 1's own word for it: live, rebuild, restart
        if (s.applies == null && v1 && old != null && (old.equals("live") || old.equals("rebuild") || old.equals("restart"))) {
            s.applies = old.equals("rebuild") ? "apply" : old;
            if (when != null && "live".equals(s.applies)) {
                s.applies = "apply";
                out.filled.add(s.key + ": applies apply (it said \"apply\": \"live\", but " + when + " uses it)");
            } else {
                out.filled.add(s.key + ": applies " + s.applies + " (from \"apply\": \"" + old + "\")");
            }
        } else if (s.applies == null && v1) {
            s.applies = when != null ? "apply" : "live";
            out.filled.add(s.key + ": applies " + s.applies + (when != null ? " (" + when + " uses it)"
                    : " (guessed: no \"when\" uses it; say \"restart\" if your code reads it only when it starts)"));
        }
        if (s.title == null && v1 && s.ui) {
            s.title = s.key;
            out.filled.add(s.key + ": title \"" + s.key + "\" (it had none)");
        }
        if (!s.hasDefault && v1) out.filled.add(s.key + ": no default (schema 2 needs one; upgrade puts " + Json.write(empty(s)) + ")");

        if (!v1) {
            if (s.scope == null) bad.add(at + "\"scope\" is missing (global or profile)");
            if (s.applies == null) bad.add(at + "\"applies\" is missing (live, apply or restart)");
            if (ui == null) bad.add(at + "\"ui\" is missing (true or false)");
            if (!s.hasDefault) bad.add(at + "\"default\" is missing (every profile starts with it; Guest goes back to it)");
            if (s.ui && s.title == null) bad.add(at + "\"title\" is missing (the app shows it)");
        }
        if (s.scope != null && !in(s.scope, SCOPES)) bad.add(at + "\"scope\" is \"" + s.scope + "\" (global or profile)");
        if (s.applies != null && !in(s.applies, APPLIES)) bad.add(at + "\"applies\" is \"" + s.applies + "\" (live, apply or restart)");
        if (s.ui && (s.type.equals("list") || s.type.equals("object") || s.type.equals("json"))) {
            if (v1) {
                // the 1.x app drew it as text, and a save turned the value into a string: the command only
                s.ui = false;
                out.filled.add(s.key + ": ui false (a " + s.type + " can't be shown in the app; set it with hmgapid setting)");
            } else {
                bad.add(at + "a " + s.type + " can't be shown in the app (\"ui\": false)");
            }
        }
        if ("choice".equals(s.type) && (s.options == null || s.options.isEmpty())) {
            if (v1) {
                s.type = "text";   // the app drew no buttons for it; as text it can at least be set
                out.filled.add(s.key + ": type text (a choice with no options)");
            } else {
                bad.add(at + "a choice needs \"options\"");
            }
        }
        if (s.priv && s.ui && !v1) bad.add(at + "a private setting is command only (\"ui\": false)");
        if (s.perProfile()) {
            if (s.priv) bad.add(at + "can't be both private and per profile (running apps only hear public values)");
            if (when != null) {
                bad.add(when + " uses \"" + s.key + "\", a per-profile setting; a \"when\" changes files at Apply, so it can only use global settings");
            } else if (s.applies != null && !"live".equals(s.applies)) {
                bad.add(at + "a per-profile setting is \"live\": a driver switch changes no files and restarts nothing");
            }
        } else if (when != null && "live".equals(s.applies) && !v1) {
            bad.add(at + "\"applies\" is live, but " + when + " uses it, and a \"when\" changes files at Apply (apply or restart)");
        }
        if (s.hasDefault) {
            String why = check(s, s.def);
            if (why != null && v1) out.filled.add(s.key + ": the default " + why + " (kept as it is; schema 2 refuses it)");
            else if (why != null) bad.add(at + "the default " + why);
        }
        return s;
    }

    static String str(Object o) {
        return o instanceof String ? (String) o : null;
    }

    static boolean in(String s, String[] all) {
        for (String a : all) if (a.equals(s)) return true;
        return false;
    }

    /** null if v is a value of s, else why not */
    @SuppressWarnings("unchecked")
    public static String check(Spec s, Object v) {
        if ("toggle".equals(s.type)) return v instanceof Boolean ? null : "must be true or false";
        if ("number".equals(s.type)) {
            if (!(v instanceof Long)) return "must be a whole number";
            if (s.min != null && (Long) v < s.min) return "is under " + s.min;
            if (s.max != null && (Long) v > s.max) return "is over " + s.max;
            return null;
        }
        if ("text".equals(s.type)) {
            if (!(v instanceof String)) return "must be text";
            if (s.pattern != null && !((String) v).matches(s.pattern)) return "doesn't match " + s.pattern;
            return null;
        }
        if ("choice".equals(s.type)) {
            if (s.options == null) return null;
            for (Map<String, Object> o : s.options) if (String.valueOf(o.get("value")).equals(String.valueOf(v))) return null;
            List<String> vs = new ArrayList<String>();
            for (Map<String, Object> o : s.options) vs.add(String.valueOf(o.get("value")));
            return "must be one of " + join(vs, ", ");
        }
        if ("list".equals(s.type)) return v instanceof List ? null : "must be a JSON list";
        if ("object".equals(s.type)) return v instanceof Map ? null : "must be a JSON object";
        return null;   // json: anything
    }

    /** the command's words for a value: on/off, a number, a choice's value, text, or JSON */
    public static Object parse(Spec s, String raw) {
        Object v;
        if ("toggle".equals(s.type)) {
            String r = raw.trim().toLowerCase(java.util.Locale.ROOT);
            if (r.equals("on") || r.equals("true") || r.equals("yes") || r.equals("1")) v = Boolean.TRUE;
            else if (r.equals("off") || r.equals("false") || r.equals("no") || r.equals("0")) v = Boolean.FALSE;
            else throw new IllegalArgumentException(s.key + " is on or off");
        } else if ("number".equals(s.type)) {
            try {
                v = Long.parseLong(raw.trim());
            } catch (NumberFormatException x) {
                throw new IllegalArgumentException(s.key + " is a whole number");
            }
        } else if ("text".equals(s.type) || "choice".equals(s.type)) {
            v = raw;
        } else {
            try {
                v = Json.parse(raw);
            } catch (IllegalArgumentException x) {
                throw new IllegalArgumentException(s.key + " is JSON (" + x.getMessage() + ")");
            }
        }
        String why = check(s, v);
        if (why != null) throw new IllegalArgumentException(s.key + " " + why);
        return v;
    }

    /** the value upgrade() gives a schema 1 setting without a default */
    static Object empty(Spec s) {
        if ("toggle".equals(s.type)) return Boolean.FALSE;
        if ("number".equals(s.type)) return s.min != null ? s.min : 0L;
        if ("choice".equals(s.type)) return s.options != null && !s.options.isEmpty() ? s.options.get(0).get("value") : "";
        if ("list".equals(s.type)) return new ArrayList<Object>();
        if ("object".equals(s.type)) return new LinkedHashMap<String, Object>();
        if ("json".equals(s.type)) return null;
        return "";
    }

    static String join(List<String> l, String sep) {
        StringBuilder b = new StringBuilder();
        for (String x : l) b.append(b.length() == 0 ? "" : sep).append(x);
        return b.toString();
    }

    /** the setting keys a "when" in mod.json or patches.json uses: key -> where ("patches.json: \"when\": \"...\"") */
    static Map<String, String> whenKeys(File dir) {
        Map<String, String> out = new LinkedHashMap<String, String>();
        for (String name : new String[] { "mod.json", "patches.json" }) {
            File f = new File(dir, name);
            if (!f.isFile()) continue;
            List<String> ws = new ArrayList<String>();
            try {
                Profiles.whens(Json.parse(Engine.read(f)), ws);
            } catch (Exception x) {
                continue;   // a broken file: the loader and the engine report it on their own
            }
            for (String w : ws) {
                String k = Profiles.whenKey(w);
                if (k != null && !out.containsKey(k)) out.put(k, name + ": \"when\": \"" + w + "\"");
            }
        }
        return out;
    }

    // ---- engine settings-upgrade <mod dir> [--write]: for the mod's author (host or SDK) ----

    /**
     * Reads a mod's settings.json and says what schema 2 makes of it; --write replaces the file
     * (the old one kept as settings.json.v1). Exit 0: nothing to do or written; 1: left as it
     * is (problems to fix first, or schema 1 without --write); 2: usage.
     */
    static int upgrade(Engine e, String[] args) throws Exception {
        if (args.length < 2 || args.length > 3 || (args.length == 3 && !"--write".equals(args[2]))) {
            e.out.add("usage: settings-upgrade <mod folder> [--write]");
            return 2;
        }
        File dir = new File(args[1]);
        Schema s = of(dir);
        if (s.version == 0) {
            e.out.add("no settings.json in " + dir);
            return 0;
        }
        for (String p : s.problems) e.out.add("problem: " + p);
        if (s.version == SCHEMA) {
            e.out.add(s.problems.isEmpty() ? "settings.json is schema 2 already: nothing to do" : "settings.json is schema 2, with the problems above");
            return s.problems.isEmpty() ? 0 : 1;
        }
        e.out.add("settings.json is schema 1. Schema 2 reads it as:");
        for (String f : s.filled) e.out.add("  " + f);
        for (Spec x : s.list) {
            if (!x.hasDefault) {
                x.def = empty(x);
                x.hasDefault = true;
            }
            if (x.priv) x.ui = false;
        }
        e.out.add("Check each line above: only the mod's author knows when its code reads a setting and whether it's per driver profile.");
        if (!s.problems.isEmpty()) {
            e.out.add("not written: fix the problems above first");
            return 1;
        }
        Schema would = read(s.json(), whenKeys(dir));   // what the written file would be: it must pass
        for (String p : would.problems) e.out.add("problem in schema 2: " + p);
        if (!would.problems.isEmpty()) {
            e.out.add("not written: fix these in settings.json first (schema 1 let them by)");
            return 1;
        }
        if (args.length < 3) {
            e.out.add("run again with --write to write it (the old file stays as settings.json.v1)");
            return 1;
        }
        File sj = new File(dir, "settings.json");
        Engine.copy(sj, new File(dir, "settings.json.v1"));
        Engine.write(sj, Json.write(s.json()) + "\n");
        e.out.add("wrote " + sj + " (schema 2; the old file is settings.json.v1, which packaging leaves out)");
        return 0;
    }

    /**
     * engine settings-check <mod folder>: for packaging and a mod's CI. Problems: listed, exit 1
     * (the install would refuse it). Schema 1: a note, exit 0 (it installs, read as far as it can be).
     */
    static int checkCommand(Engine e, String[] args) {
        if (args.length != 2) {
            e.out.add("usage: settings-check <mod folder>");
            return 2;
        }
        Schema s = of(new File(args[1]));
        for (String p : s.problems) e.out.add("problem: " + p);
        if (!s.problems.isEmpty()) return 1;
        if (s.version == 1 && !s.list.isEmpty()) {
            e.out.add("note: settings.json is schema 1; it installs, with " + s.filled.size()
                    + " fields filled in. settings-upgrade shows them and writes schema 2 (docs/settings.md)");
        } else if (s.version == SCHEMA) {
            e.out.add("settings.json: schema 2, " + s.list.size() + " setting" + (s.list.size() == 1 ? "" : "s") + ", ok");
        }
        return 0;
    }

    /**
     * Install: why a package's settings.json can't be installed (null: it can). Schema 1 is read
     * as far as it can be; e gets one line saying so.
     */
    static String installCheck(Engine e, File dir) {
        Schema s = of(dir);
        if (!s.problems.isEmpty()) return s.problems.get(0);
        if (s.version == 1 && !s.list.isEmpty()) {
            e.out.add("note: settings.json is the old format (schema 1): read with " + s.filled.size()
                    + " filled-in fields; its author can run settings-upgrade (docs/settings.md)");
        }
        return null;
    }
}
