package hmgapi.engine;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Settings that follow the car's driver profiles (Guest, Profile 1, Profile 2).
 *
 * A setting in a mod's settings.json is global unless it says "scope": "profile"; only
 * the author chooses. Where the values live (all root-only, in /data/hmgapi):
 *
 *   settings/<id>.json              the owner's global values (as before)
 *   settings/profile/<n>/<id>.json  the owner's values of its "profile" settings, per profile
 *                                   (0 Guest, 1 Profile 1, 2 Profile 2: the car's own numbers)
 *   state/profile                   the current profile, as the car last said (kept across restarts)
 *   state/profile-mods.txt          installed mods with "profile" settings, one id per line (for hmgapid)
 *   state/settings/<id>.json        such a mod's owner values for the current profile (hmgapid setting-get)
 *
 * A mod's values for profile n: settings.json defaults, then settings/<id>.json for its global
 * settings, then settings/profile/n/<id>.json for its "profile" settings. Every profile starts
 * from the defaults, so Guest uses the defaults until it saves its own (and again after the car
 * logs it off). While the profile isn't known yet, "profile" settings have their defaults and
 * can't be saved.
 *
 * A car that never says which profile it's on (no driver profiles, or none its MICOM reports):
 * HMG-API's watcher sends "none" a few minutes after the start, and the car counts as having one
 * profile (NO_PROFILES): "profile" settings are kept in settings/<id>.json and are the same for
 * everyone. If the car says a profile later, those values become Profile 1's and Profile 2's
 * (below), as for a mod update.
 *
 * A value of a "profile" setting found in settings/<id>.json (saved when the setting was still
 * global, before its mod's update made it per profile) moves to Profile 1 and Profile 2, where
 * they have none of their own; Guest keeps the default. It's logged, once.
 *
 * Who tells: HMG-API's watcher in system_server (hmgapi.hook.ProfileWatch) hears the car's own
 * broadcasts and runs `hmgapid profile-event <0|1|2|guest-off|guest-to-1>`, which runs
 * `engine profile <event>` here. Guest follows the car: when the car logs Guest off it puts
 * Guest's own settings back to defaults, and HMG-API drops the mods' Guest values; when the car
 * copies Guest to Profile 1, HMG-API copies the mods' Guest values to Profile 1 too. Both are
 * logged and reach the mods' hook code (ModEntry.onGuestCleared, onGuestCopiedToProfile1).
 *
 * "profile" settings are for the mod's own code (hooks, apps, services), which sees the
 * change at once: they may not be "private" (a running app only hears public values) and no
 * "when" (parts, patches, bindings, network rules: those change files at Apply) may use them.
 */
public final class Profiles {
    private Profiles() {}

    /** NO_PROFILES: the car hasn't said a profile since it started (state/profile "none"): one profile for everyone */
    public static final int NO_PROFILES = -2, UNKNOWN = -1, GUEST = 0, PROFILE_1 = 1, PROFILE_2 = 2;
    static final String[] NAMES = { "Guest", "Profile 1", "Profile 2" };

    public static String name(int p) {
        return p >= 0 && p < NAMES.length ? NAMES[p] : p == NO_PROFILES ? "no profiles" : "unknown";
    }

    /** a real profile (Guest, 1, 2): per-profile settings are kept per profile */
    public static boolean real(int p) {
        return p >= GUEST && p <= PROFILE_2;
    }

    /** the current profile (state/profile), UNKNOWN until the car has said */
    public static int current(File data) {
        try {
            File f = new File(data, "state/profile");
            if (!f.isFile()) return UNKNOWN;
            String s = Engine.read(f).trim();
            if ("none".equals(s)) return NO_PROFILES;
            int p = Integer.parseInt(s);
            return p >= GUEST && p <= PROFILE_2 ? p : UNKNOWN;
        } catch (Exception x) {
            return UNKNOWN;
        }
    }

    static File file(File data, int p, String id) {
        return new File(data, "settings/profile/" + p + "/" + id + ".json");
    }

    /** the keys of a mod's settings.json with "scope": "profile" */
    public static Set<String> keys(File modDir) {
        return Settings.of(modDir, false).profileKeys();
    }

    /**
     * The owner's values for profile p (no defaults): settings/<id>.json for the global settings,
     * then the profile's file for the "profile" settings. p UNKNOWN: the global ones alone.
     * p NO_PROFILES: everything in settings/<id>.json, "profile" settings too.
     */
    public static Map<String, Object> owner(File data, File modDir, String id, int p) {
        Map<String, Object> out = new LinkedHashMap<String, Object>();
        try {
            Set<String> keys = keys(modDir);
            File own = new File(data, "settings/" + id + ".json");
            if (own.isFile()) {
                for (Map.Entry<String, Object> v : Json.object(Engine.read(own)).entrySet()) {
                    if (p == NO_PROFILES || !keys.contains(v.getKey())) out.put(v.getKey(), v.getValue());
                }
            }
            if (!real(p) || keys.isEmpty()) return out;
            File pf = file(data, p, id);
            if (!pf.isFile()) return out;
            for (Map.Entry<String, Object> v : Json.object(Engine.read(pf)).entrySet()) {
                if (keys.contains(v.getKey())) out.put(v.getKey(), v.getValue());
            }
        } catch (Exception x) {
            // unreadable values: what could be read
        }
        return out;
    }

    @SuppressWarnings("unchecked")
    static void whens(Object v, List<String> out) {
        if (v instanceof Map) {
            for (Map.Entry<String, Object> e : ((Map<String, Object>) v).entrySet()) {
                if ("when".equals(e.getKey()) && e.getValue() instanceof String) out.add((String) e.getValue());
                else whens(e.getValue(), out);
            }
        } else if (v instanceof List) {
            for (Object o : (List<Object>) v) whens(o, out);
        }
    }

    /** "settings.k", "!settings.k", "settings.k=v" -> k (Engine.when's forms) */
    static String whenKey(String w) {
        if (w.startsWith("!")) w = w.substring(1);
        if (w.startsWith("settings.")) w = w.substring(9);
        int eq = w.indexOf('=');
        return eq < 0 ? w : w.substring(0, eq);
    }

    // ---- engine commands (hmgapid runs them; quick: their own lock, not the engine's) ----

    /**
     * engine settings-store <id> [<file>]: hmgapid wrote the values a setting-set sent to
     * settings/.<id>.<pid>.json.in, one file per call (before, settings/.<id>.json.in, which two
     * saves at once shared); split them into settings/<id>.json and the current profile's file.
     * Like setting-set before, each file is replaced, not merged. While the car hasn't said its
     * profile, the values of "profile" settings already in settings/<id>.json stay there, for
     * migrate() to move once it does.
     *
     * expect: the profile the values were read for (hmgapid profile, just before the caller's
     * setting-get), or null. Checked here, under state/settings.lock, so a save that crosses a
     * profile switch is refused (exit 3) instead of putting one profile's values into another's
     * (AwsomeFox, #591). The app sends it; mods' own apps and older callers don't.
     */
    static int store(Engine e, String id, String name, Integer expect) throws Exception {
        if (!id.matches("[a-z0-9][a-z0-9-]{0,63}")) {
            e.out.add("bad mod id");
            return 2;
        }
        File in;
        if (name == null) {
            in = new File(e.data, "settings/." + id + ".json.in");
        } else {
            // only the file hmgapid names: in settings/, for this mod, nothing else
            String base = new File(name).getName();
            in = new File(e.data, "settings/" + base);
            if (!base.matches("\\." + java.util.regex.Pattern.quote(id) + "\\.[0-9]{1,10}\\.json\\.in")
                    || !in.getCanonicalPath().equals(new File(name).getCanonicalPath())) {
                e.out.add("bad settings file: " + name);
                return 2;
            }
        }
        if (!in.isFile()) {
            e.out.add("nothing to store for " + id);
            return 1;
        }
        Map<String, Object> values;
        try {
            values = Json.object(Engine.read(in));
        } catch (Exception x) {
            in.delete();
            e.out.add("settings must be a JSON object");
            return 2;
        }
        int p = current(e.data);
        if (expect != null && expect != p) {
            in.delete();
            e.out.add("not saved: the car's driver profile is " + name(p) + " now, not " + name(expect)
                    + " as when these values were read");
            return 3;
        }
        File dir = new File(e.data, "mods/" + id);
        Settings.Schema schema = Settings.of(dir);
        Set<String> keys = schema.profileKeys();
        // a mod update that made a setting per profile: its value moves first, so this save (one
        // profile's) doesn't take it from the others before the next publish would have moved it
        if (real(p) && !keys.isEmpty()) migrate(e, id, keys);
        Map<String, Object> global = new LinkedHashMap<String, Object>(), mine = new LinkedHashMap<String, Object>();
        Map<String, Object> was = owner(e.data, dir, id, p);
        for (Map.Entry<String, Object> v : values.entrySet()) {
            if (!keys.contains(v.getKey()) || p == NO_PROFILES) {
                global.put(v.getKey(), v.getValue());
            } else if (p != UNKNOWN) {
                mine.put(v.getKey(), v.getValue());
            } else {
                // no profile to save it for: refused if it's a change (the app sends every value each time)
                Settings.Spec s = schema.get(v.getKey());
                Object now = was.containsKey(v.getKey()) ? was.get(v.getKey()) : s.def;
                if (!String.valueOf(now).equals(String.valueOf(v.getValue()))) {
                    in.delete();
                    e.out.add("not saved: " + (s.title != null ? s.title : s.key) + " is kept per driver profile, and the car "
                            + "hasn't said which profile it's on yet; try again once the head unit has started with HMG-API");
                    return 1;
                }
            }
        }
        File own = new File(e.data, "settings/" + id + ".json");
        if (p == UNKNOWN && !keys.isEmpty() && own.isFile()) {
            // saved while the setting was global (1.x, or before the mod's update): kept as it is,
            // not dropped, until there's a profile to move it to (AwsomeFox, #591)
            try {
                for (Map.Entry<String, Object> v : Json.object(Engine.read(own)).entrySet()) {
                    if (keys.contains(v.getKey())) global.put(v.getKey(), v.getValue());
                }
            } catch (Exception x) {
                // unreadable: replaced, as before
            }
        }
        Engine.write(own, Json.write(global));
        if (real(p) && !keys.isEmpty()) Engine.write(file(e.data, p, id), Json.write(mine));
        in.delete();
        LiveState.publish(e);   // resolves state/settings first
        e.out.add("saved" + (real(p) && !mine.isEmpty() ? " (" + mine.size() + " for " + name(p) + ")" : "")
                + " (live settings change now; apply for file changes)");
        return 0;
    }

    /** engine profile <0|1|2|guest-off|guest-to-1>: what the car just did */
    static int event(Engine e, String what) throws Exception {
        int was = current(e.data);
        String event = null;
        if (what.matches("[012]")) {
            int p = Integer.parseInt(what);
            if (p == was) {
                e.out.add("profile: still " + name(p));
                resolve(e);
                return 0;
            }
            // the new profile's values first, state/profile last: the app reads the profile, then the
            // values, so in between it can only see the old profile with the new values, which the
            // save's check refuses under this lock; the other order gave the new profile the old values
            resolve(e, p);
            Engine.write(new File(e.data, "state/profile"), p + "\n");
            log(e, "now " + name(p) + " (was " + name(was) + ")");
        } else if ("none".equals(what)) {
            // the watcher: no profile from the car since it started
            if (real(was)) {
                e.out.add("profile: the car hasn't said a profile since it started; still " + name(was) + ", as it last said");
                resolve(e);
                return 0;
            }
            if (was == NO_PROFILES) {
                e.out.add("profile: still no profiles");
                resolve(e);
                return 0;
            }
            resolve(e, NO_PROFILES);   // as above: the values first
            Engine.write(new File(e.data, "state/profile"), "none\n");
            log(e, "the car hasn't said which driver profile it's on since it started, so HMG-API treats it as a car "
                    + "with one profile: per-profile settings are the same for everyone until it says one");
        } else if ("guest-off".equals(what)) {
            // the car logged Guest off and put Guest's own settings back to defaults: the mods' too
            File[] fs = new File(e.data, "settings/profile/" + GUEST).listFiles();
            for (int i = 0; fs != null && i < fs.length; i++) {
                String n = fs[i].getName();
                if (!n.endsWith(".json")) continue;
                if (fs[i].delete()) log(e, "Guest logged off (the car's own reset): " + n.substring(0, n.length() - 5)
                        + "'s Guest settings back to defaults");
            }
            event = "guest_cleared";
        } else if ("guest-to-1".equals(what)) {
            // the car copied Guest's settings to Profile 1: the mods' too (Profile 1's are replaced).
            // A mod with no Guest values has Guest on its defaults, so Profile 1 goes back to them.
            File[] ones = new File(e.data, "settings/profile/" + PROFILE_1).listFiles();
            for (int i = 0; ones != null && i < ones.length; i++) {
                String n = ones[i].getName();
                if (!n.endsWith(".json") || new File(e.data, "settings/profile/" + GUEST + "/" + n).isFile()) continue;
                if (ones[i].delete()) log(e, "Guest copied to Profile 1 (the car's own copy): " + n.substring(0, n.length() - 5)
                        + " had no Guest settings, so its Profile 1 settings are back to defaults");
            }
            File[] fs = new File(e.data, "settings/profile/" + GUEST).listFiles();
            for (int i = 0; fs != null && i < fs.length; i++) {
                String n = fs[i].getName();
                if (!n.endsWith(".json") || !fs[i].isFile()) continue;
                Engine.write(file(e.data, PROFILE_1, n.substring(0, n.length() - 5)), Engine.read(fs[i]));
                log(e, "Guest copied to Profile 1 (the car's own copy): " + n.substring(0, n.length() - 5)
                        + "'s Guest settings are Profile 1's now");
            }
            event = "guest_copied_to_profile_1";
        } else {
            e.out.add("usage: engine profile <0|1|2|none|guest-off|guest-to-1>");
            return 2;
        }
        if (event != null) {
            Engine.write(new File(e.data, "state/profile-event"), event + " " + System.currentTimeMillis() + "\n");
        }
        LiveState.publish(e);   // resolves state/settings first
        return 0;
    }

    /**
     * One line of the engine's output. The watcher in system_server logs each line it gets
     * back in HMG-API's log (tag HMG-API), which the log keeper and the Car Report collect.
     */
    static void log(Engine e, String msg) {
        e.out.add("profile: " + msg);
    }

    /** state/profile-mods.txt and state/settings/<id>.json for the current profile */
    static void resolve(Engine e) throws IOException {
        resolve(e, current(e.data));
    }

    /** the same for profile p (the one the car is switching to, before state/profile says it) */
    static void resolve(Engine e, int p) throws IOException {
        StringBuilder list = new StringBuilder();
        Set<String> want = new LinkedHashSet<String>();
        File[] ds = new File(e.data, "mods").listFiles();
        if (ds != null) {
            java.util.Arrays.sort(ds);
            for (File d : ds) {
                if (!d.isDirectory()) continue;
                Set<String> keys = keys(d);
                if (keys.isEmpty()) continue;
                if (real(p)) migrate(e, d.getName(), keys);   // not while there's no profile to give them to
                want.add(d.getName());
                list.append(d.getName()).append('\n');
                Engine.write(new File(e.data, "state/settings/" + d.getName() + ".json"), Json.write(owner(e.data, d, d.getName(), p)));
            }
        }
        File[] old = new File(e.data, "state/settings").listFiles();
        for (int i = 0; old != null && i < old.length; i++) {
            String n = old[i].getName();
            if (n.endsWith(".json") && !want.contains(n.substring(0, n.length() - 5))) old[i].delete();
        }
        Engine.write(new File(e.data, "state/profile-mods.txt"), list.toString());
    }

    /**
     * Values of "profile" settings in the global file (saved while the setting was global):
     * to Profile 1 and Profile 2 where they have none of their own, out of the global file.
     */
    static void migrate(Engine e, String id, Set<String> keys) throws IOException {
        File own = new File(e.data, "settings/" + id + ".json");
        if (!own.isFile()) return;
        Map<String, Object> global;
        try {
            global = Json.object(Engine.read(own));
        } catch (Exception x) {
            return;   // unreadable: left for the owner's next save
        }
        Map<String, Object> moved = new LinkedHashMap<String, Object>();
        for (String k : keys) if (global.containsKey(k)) moved.put(k, global.remove(k));
        if (moved.isEmpty()) return;
        for (int p = PROFILE_1; p <= PROFILE_2; p++) {
            File pf = file(e.data, p, id);
            Map<String, Object> m = new LinkedHashMap<String, Object>();
            try {
                if (pf.isFile()) m = Json.object(Engine.read(pf));
            } catch (Exception x) {
                // unreadable: replaced
            }
            for (Map.Entry<String, Object> v : moved.entrySet()) if (!m.containsKey(v.getKey())) m.put(v.getKey(), v.getValue());
            Engine.write(pf, Json.write(m));
        }
        Engine.write(own, Json.write(global));
        StringBuilder ks = new StringBuilder();
        for (String k : moved.keySet()) ks.append(ks.length() == 0 ? "" : ", ").append(k);
        log(e, id + ": " + ks + " per profile now: your value is Profile 1's and Profile 2's, Guest uses the default");
    }

    /** state.json's "profile" and "profile_event" ({"what", "at"}): read by every app's runtime */
    static void publish(Engine e, Map<String, Object> state) {
        state.put("profile", (long) current(e.data));
        try {
            File f = new File(e.data, "state/profile-event");
            if (!f.isFile()) return;
            String[] w = Engine.read(f).trim().split(" ");
            if (w.length != 2) return;
            Map<String, Object> ev = new LinkedHashMap<String, Object>();
            ev.put("what", w[0]);
            ev.put("at", Long.parseLong(w[1]));
            state.put("profile_event", ev);
        } catch (Exception x) {
            // no event to tell
        }
    }
}
