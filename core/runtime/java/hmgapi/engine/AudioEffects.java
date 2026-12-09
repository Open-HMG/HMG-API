package hmgapi.engine;

import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * A mod's own audio effects in Android's effects list (patches.json "effects" on
 * /system/etc/audio_effects.conf), and the guard that takes them out again when the audio
 * server crashes with them.
 *
 *   {"type": "effects", "path": "/system/etc/audio_effects.conf", "stock": "any",
 *    "libraries": {"myeq": "/system/lib/soundfx/libmyeq.so"},
 *    "effects": {"myeq_eq": {"library": "myeq", "uuid": "<the effect's implementation uuid>"}}}
 *
 * The library file is the mod's own, put there with an "add" change (stock check, exact
 * restore). HMG-API writes the entries inside the file's libraries {} and effects {} blocks,
 * merged with other mods' (the same name twice: only if both say the same), and never
 * replaces or removes a stock entry: a name or uuid the stock file has is refused. Android's
 * audio server reads the list when it starts, so a change takes effect at the head unit's
 * next start; HMG-API never restarts the audio server itself.
 *
 * What an effect can and can't reach on these units (stock files, 2026-12-08): it runs in
 * Android's audio server on the music Android mixes (Android Auto, Bluetooth audio, apps).
 * CarPlay's library can write to the sound hardware directly (tinyalsa) or through Android
 * (AudioTrack); in the EV6 logs we have, its music and Siri streams opened the hardware
 * directly, so no effect here touched them (not checked on other cars yet). Reverse lowers the volume and plays its beeps on
 * the amplifier side (the car's audio service sends both to the MICOM), after any effect, so
 * an effect can't take them away; the reverse camera app plays nothing through Android.
 *
 * The guard (main: HMG-API's service "audioguard", run by hmgapid while an enabled mod has
 * effects): it watches the audio server's process. A new process while the zygote stays the
 * same, with a new crash dump of /system/bin/mediaserver, is a crash (a restart someone asked
 * for leaves no crash dump; a restart of Android's framework restarts the zygote too). Two
 * crashes in one start turn every mod's effects off (state/audio-effects-off.json, the reason
 * per mod), build the effects list again without them (`engine audio-effects off`: that file
 * only), and say so on screen, or that it couldn't. Updating the mod turns its effects on
 * again; so does `hmgapid engine audio-effects on`. The guard starts at boot, before Android:
 * a crash loop that keeps Android from starting is counted too.
 */
public final class AudioEffects {
    private AudioEffects() {}

    public static final String CONF = "/system/etc/audio_effects.conf";
    static final String OFF = "audio-effects-off.json";
    static final String GUARD = "audio-guard.json";
    static final Pattern NAME = Pattern.compile("[A-Za-z0-9_]{1,40}");
    static final Pattern LIB = Pattern.compile("/(system|vendor)/lib/soundfx/[A-Za-z0-9_.-]{1,80}\\.so");
    static final Pattern UUID = Pattern.compile("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}");
    /** crashes in one start that turn the effects off */
    static final int CRASHES = 2;

    /** mods whose effects the guard turned off, and why */
    @SuppressWarnings("unchecked")
    static Map<String, String> off(Engine e) {
        Map<String, String> out = new LinkedHashMap<String, String>();
        try {
            File f = new File(e.stateDir, OFF);
            if (!f.isFile()) return out;
            for (Map.Entry<String, Object> m : Json.object(Engine.read(f)).entrySet()) out.put(m.getKey(), String.valueOf(m.getValue()));
        } catch (Exception x) {
            // unreadable: as if none
        }
        return out;
    }

    /** a mod installed again (an update): its effects back on. The reason they were off, or null if they weren't */
    static String clearOff(Engine e, String mod) {
        Map<String, String> off = off(e);
        String why = off.remove(mod);
        if (why == null) return null;
        try {
            File f = new File(e.stateDir, OFF);
            if (off.isEmpty()) f.delete();
            else Engine.write(f, Json.write(new LinkedHashMap<String, Object>(off)));
        } catch (Exception x) {
            return null;   // left as it was
        }
        return why;
    }

    /** the files a mod's patches.json adds ("add" changes, in its active parts): the only libraries its effects may name */
    @SuppressWarnings("unchecked")
    static Set<String> adds(Map<String, Object> patches, Set<String> activeParts) {
        Set<String> out = new LinkedHashSet<String>();
        Object list = patches == null ? null : patches.get("changes");
        if (!(list instanceof List)) return out;
        for (Object o : (List<Object>) list) {
            if (!(o instanceof Map)) continue;
            Map<String, Object> c = (Map<String, Object>) o;
            String part = (String) c.get("part");
            if (part != null && (activeParts == null || !activeParts.contains(part))) continue;
            if ("add".equals(c.get("type")) && c.get("path") != null) out.add(String.valueOf(c.get("path")));
        }
        return out;
    }

    /** one mod's "effects" change into the merged set: null, or what's wrong with it. own: the files the mod adds */
    @SuppressWarnings("unchecked")
    static String declare(Map<String, String[]> into, String path, Map<String, Object> c, String mod, Set<String> own, List<String> problems) {
        if (!CONF.equals(path)) return "audio effects go in " + CONF + " only";
        if (!"any".equals(c.get("stock"))) return "an \"effects\" change merges onto any version of the file: \"stock\": \"any\"";
        Object libs = c.get("libraries"), fx = c.get("effects");
        if (!(libs instanceof Map) || !(fx instanceof Map) || ((Map<String, Object>) fx).isEmpty()) {
            return "\"effects\" needs \"libraries\": {\"<name>\": \"/system/lib/soundfx/<file>.so\"} and \"effects\": {\"<name>\": {\"library\": \"<name>\", \"uuid\": \"<uuid>\"}}";
        }
        for (Map.Entry<String, Object> l : ((Map<String, Object>) libs).entrySet()) {
            if (!NAME.matcher(l.getKey()).matches()) return "library name \"" + l.getKey() + "\" (letters, digits, _)";
            if (!LIB.matcher(String.valueOf(l.getValue())).matches()) return "library " + l.getKey() + ": a file in /system/lib/soundfx (got " + l.getValue() + ")";
            if (!own.contains(String.valueOf(l.getValue()))) {
                return "library " + l.getKey() + ": " + l.getValue() + " isn't a file this mod adds (an \"add\" change): a mod's effects run its own library only, never a stock one";
            }
            merge(into, path, "library " + l.getKey(), String.valueOf(l.getValue()), mod, problems);
        }
        for (Map.Entry<String, Object> x : ((Map<String, Object>) fx).entrySet()) {
            if (!NAME.matcher(x.getKey()).matches()) return "effect name \"" + x.getKey() + "\" (letters, digits, _)";
            Map<String, Object> v = x.getValue() instanceof Map ? (Map<String, Object>) x.getValue() : null;
            String lib = v == null ? null : String.valueOf(v.get("library")), uuid = v == null ? null : String.valueOf(v.get("uuid")).toLowerCase();
            if (lib == null || !((Map<String, Object>) libs).containsKey(lib)) return "effect " + x.getKey() + ": \"library\" must be one of this change's libraries";
            if (!UUID.matcher(uuid).matches()) return "effect " + x.getKey() + ": \"uuid\" like 01234567-89ab-cdef-0123-456789abcdef";
            merge(into, path, "effect " + x.getKey(), lib + " " + uuid, mod, problems);
        }
        return null;
    }

    static void merge(Map<String, String[]> into, String path, String key, String value, String mod, List<String> problems) {
        String[] prev = into.get(key);
        if (prev != null && !prev[0].equals(value)) problems.add("conflict: " + path + ": " + key + ": " + prev[1] + " and " + mod + " declare it differently");
        into.put(key, new String[] { value, mod });
    }

    /**
     * The effects list with the mods' entries added: {text, null}, or {null, why}. The entries
     * go last inside the top-level libraries {} and effects {} blocks (each block made when the
     * file has none). Comments are kept; a stock name or uuid is never replaced.
     */
    static String[] edit(String conf, Map<String, String[]> entries) {
        List<String> lines = new ArrayList<String>(java.util.Arrays.asList(conf.split("\n", -1)));
        Map<String, int[]> blocks = blocks(lines);   // "libraries"/"effects" -> {open line, close line}
        Set<String> stock = names(lines, blocks);
        StringBuilder libs = new StringBuilder(), fx = new StringBuilder();
        for (Map.Entry<String, String[]> en : entries.entrySet()) {
            String[] k = en.getKey().split(" ", 2);
            String[] v = en.getValue()[0].split(" ");
            if (stock.contains(en.getKey())) return new String[] { null, en.getValue()[1] + ": " + en.getKey() + " is already in the stock list (a mod adds its own, never replaces one)" };
            if ("effect".equals(k[0]) && stock.contains("uuid " + v[1])) {
                return new String[] { null, en.getValue()[1] + ": effect " + k[1] + ": the stock list already has uuid " + v[1] };
            }
            if ("library".equals(k[0])) libs.append("  ").append(k[1]).append(" {\n    path ").append(v[0]).append("\n  }\n");
            else fx.append("  ").append(k[1]).append(" {\n    library ").append(v[0]).append("\n    uuid ").append(v[1]).append("\n  }\n");
        }
        // insert the later block first, so the earlier one's line numbers still hold
        List<String[]> ins = new ArrayList<String[]>();
        ins.add(new String[] { "libraries", libs.toString() });
        ins.add(new String[] { "effects", fx.toString() });
        java.util.Collections.sort(ins, new java.util.Comparator<String[]>() {
            public int compare(String[] a, String[] b) {
                return line(blocks, b[0]) - line(blocks, a[0]);
            }
        });
        for (String[] i : ins) {
            if (i[1].isEmpty()) continue;
            int[] b = blocks.get(i[0]);
            List<String> add = new ArrayList<String>(java.util.Arrays.asList(i[1].split("\n")));
            if (b == null) {
                int at = lines.size() > 0 && lines.get(lines.size() - 1).isEmpty() ? lines.size() - 1 : lines.size();
                add.add(0, i[0] + " {");
                add.add("}");
                lines.addAll(at, add);
            } else {
                lines.addAll(b[1], add);
            }
        }
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < lines.size(); i++) out.append(lines.get(i)).append(i + 1 < lines.size() ? "\n" : "");
        return new String[] { out.toString(), null };
    }

    static int line(Map<String, int[]> blocks, String name) {
        int[] b = blocks.get(name);
        return b == null ? Integer.MAX_VALUE : b[0];
    }

    /** the top-level libraries {} and effects {} blocks: {open line, close line}; # comments skipped */
    static Map<String, int[]> blocks(List<String> lines) {
        Map<String, int[]> out = new LinkedHashMap<String, int[]>();
        int depth = 0;
        String open = null;
        int openAt = -1;
        for (int i = 0; i < lines.size(); i++) {
            String l = code(lines.get(i));
            for (int j = 0; j < l.length(); j++) {
                char ch = l.charAt(j);
                if (ch == '{') {
                    if (depth == 0) {
                        String head = l.substring(0, j).trim();
                        open = head.isEmpty() && i > 0 ? code(lines.get(i - 1)).trim() : head;
                        openAt = i;
                    }
                    depth++;
                } else if (ch == '}') {
                    depth--;
                    if (depth == 0 && open != null) {
                        if (("libraries".equals(open) || "effects".equals(open)) && !out.containsKey(open)) out.put(open, new int[] { openAt, i });
                        open = null;
                    }
                }
            }
        }
        return out;
    }

    /** "library <name>", "effect <name>" and "uuid <uuid>" already in the list */
    static Set<String> names(List<String> lines, Map<String, int[]> blocks) {
        Set<String> out = new LinkedHashSet<String>();
        for (Map.Entry<String, int[]> b : blocks.entrySet()) {
            String kind = "libraries".equals(b.getKey()) ? "library " : "effect ";
            int depth = 0;
            for (int i = b.getValue()[0]; i <= b.getValue()[1]; i++) {
                String l = code(lines.get(i));
                Matcher m = Pattern.compile("^\\s*([A-Za-z0-9_]+)\\s*\\{").matcher(l);
                if (depth == 1 && m.find()) out.add(kind + m.group(1));
                Matcher u = Pattern.compile("^\\s*uuid\\s+([0-9a-fA-F-]{36})").matcher(l);
                if (u.find()) out.add("uuid " + u.group(1).toLowerCase());
                for (char ch : l.toCharArray()) depth += ch == '{' ? 1 : ch == '}' ? -1 : 0;
            }
        }
        return out;
    }

    static String code(String l) {
        int h = l.indexOf('#');
        return h < 0 ? l : l.substring(0, h);
    }

    /** engine audio-effects [on|off]: which mods have effects and whether the guard turned them off; on: back on; off: the guard's step */
    static int command(Engine e, String[] args) throws Exception {
        if (args.length > 1 && "off".equals(args[1])) return takeOut(e, args.length > 2 && "--guard".equals(args[2]));
        if (args.length > 1 && "on".equals(args[1])) {
            new File(e.stateDir, OFF).delete();
            new File(e.stateDir, GUARD).delete();
            e.out.add("audio effects: back on; run `engine apply` (Apply changes in the app), then restart the head unit");
            return 0;
        }
        List<String> mods = withEffects(e.data);
        Map<String, String> off = off(e);
        if (mods.isEmpty()) e.out.add("audio effects: no enabled mod has any");
        for (String m : mods) e.out.add("audio effects: " + m + (off.containsKey(m) ? ": off (" + off.get(m) + ")" : ": on"));
        return 0;
    }

    /** the enabled mods whose patches.json has an "effects" change */
    @SuppressWarnings("unchecked")
    static List<String> withEffects(File data) {
        List<String> out = new ArrayList<String>();
        File[] ds = new File(data, "mods").listFiles();
        if (ds == null) return out;
        java.util.Arrays.sort(ds);
        for (File d : ds) {
            if ("hmgapi".equals(d.getName()) || new File(d, ".disabled").exists()) continue;
            try {
                File pj = new File(d, "patches.json");
                if (!pj.isFile()) continue;
                Object ch = Json.object(Engine.read(pj)).get("changes");
                if (ch instanceof List) {
                    for (Object o : (List<Object>) ch) {
                        if (o instanceof Map && "effects".equals(((Map<String, Object>) o).get("type"))) {
                            out.add(d.getName());
                            break;
                        }
                    }
                }
            } catch (Exception x) {
                // unreadable: the engine reports it when it applies
            }
        }
        return out;
    }

    /**
     * engine audio-effects off: the effects list built again with every mod's effects that the
     * guard turned off left out (state/audio-effects-off.json), and nothing else. Only this file
     * is written (Plan.only): the stock list, or the other mods' changes to it without those
     * effects. Whatever else the owner installed but hasn't applied stays as it is, and a problem
     * in another mod's other files doesn't stop it. The mods' state is published either way, so
     * hmgapid drops the guard once no mod's effects are on. guard: the guard asked (--guard), so
     * this says it on screen, before the state goes out: publishing it stops the guard.
     */
    static int takeOut(Engine e, boolean guard) throws Exception {
        int rc = 3;
        try {
            Engine.Plan p = e.plan(false, false);
            p.only(CONF, e.problems);
            if (!e.problems.isEmpty()) {
                e.out.add("audio effects: " + CONF + " not rebuilt: " + e.problems.size() + " problem(s)");
                for (String x : e.problems) e.out.add("  " + x);
                rc = 3;
            } else if (p.isEmpty()) {
                e.out.add("audio effects: " + CONF + " already without them");
                rc = 0;
            } else {
                rc = e.apply(p, false);
            }
        } finally {
            if (guard) {
                try {
                    Engine.exec("/system/bin/am", "broadcast", "-a", "com.hkmc.intent.action.TOAST", "-e", "com.hkmc.intent.extra.TOAST_MESSAGE",
                            toast(rc), "--ez", "com.hkmc.intent.extra.TOAST_POPUPSHOWING", "true");
                } catch (Exception x) {
                    e.out.add("audio effects: couldn't say it on screen: " + x);   // Android not up yet: the log and the app say it
                }
            }
            LiveState.publish(e);
        }
        return rc;
    }

    // ---- the guard

    /** a crash dump's identity: its name, length and time (rotated names are written again) */
    static String key(File t) {
        return t.getName() + " " + t.length() + " " + t.lastModified();
    }

    /** the crash dumps there now (the guard's start: none of them is a crash of this start) */
    static Set<String> dumps(String root) {
        Set<String> out = new LinkedHashSet<String>();
        File[] ts = new File(root + "/data/tombstones").listFiles();
        if (ts != null) for (File t : ts) if (t.getName().startsWith("tombstone_")) out.add(key(t));
        return out;
    }

    /**
     * A crash dump of the audio server process pid that the guard hasn't seen yet, or null.
     * debuggerd starts a dump with "pid: <pid>, tid: ..., name: ... >>> <command> <<<". Matched by
     * the pid and by being new, never by the file's time: these units start on a boot clock and set
     * the real time later, so times jump (and a dump from an earlier start can look newer).
     */
    static File crashDump(String root, int pid, Set<String> seen) {
        File[] ts = new File(root + "/data/tombstones").listFiles();
        if (ts == null) return null;
        for (File t : ts) {
            if (!t.getName().startsWith("tombstone_") || seen.contains(key(t))) continue;
            try {
                String head = Engine.read(t);
                if (head.length() > 8192) head = head.substring(0, 8192);
                if (head.contains(">>> /system/bin/mediaserver <<<") && head.contains("pid: " + pid + ",")) {
                    seen.add(key(t));
                    return t;
                }
            } catch (Exception x) {
                // unreadable: not counted
            }
        }
        return null;
    }

    /** the pid of the process whose command line starts with name ("/system/bin/mediaserver", "zygote"), or -1 */
    static int pid(String root, String name) {
        File[] ps = new File(root + "/proc").listFiles();
        if (ps == null) return -1;
        for (File p : ps) {
            if (!p.getName().matches("[0-9]+")) continue;
            try {
                String cmd = Engine.read(new File(p, "cmdline"));
                int z = cmd.indexOf('\0');
                if ((z < 0 ? cmd : cmd.substring(0, z)).equals(name)) return Integer.parseInt(p.getName());
            } catch (Exception x) {
                // gone meanwhile
            }
        }
        return -1;
    }

    /** the guard's memory between looks */
    static final class Watch {
        int media, zygote = -2;
        final Set<String> seen;

        Watch(String root) {
            seen = dumps(root);
        }
    }

    /**
     * One look: the audio server's and zygote's pids now, against the last look. Returns the crash
     * dump when the audio server crashed since, else null: a new audio server while the zygote
     * stays the same (a framework restart restarts both), with a new dump of the old one. The dump
     * can be written seconds before the new process shows up (init restarts a process that lived
     * under 5 s only 5 s after its start), so it isn't matched by time.
     */
    static File crashed(String root, Watch w) {
        int media = pid(root, "/system/bin/mediaserver"), zygote = pid(root, "zygote");
        File dump = null;
        if (w.media > 0 && media > 0 && media != w.media && zygote == w.zygote) dump = crashDump(root, w.media, w.seen);
        if (media > 0) w.media = media;
        w.zygote = zygote;   // -1 before the zygote starts (the guard starts at boot)
        return dump;
    }

    /** this start's crash count (state/audio-guard.json, by the kernel's boot id) after one more */
    @SuppressWarnings("unchecked")
    static int count(Engine e, String bootId) throws Exception {
        File f = new File(e.stateDir, GUARD);
        Map<String, Object> g = f.isFile() ? Json.object(Engine.read(f)) : new LinkedHashMap<String, Object>();
        int n = bootId.equals(g.get("boot")) && g.get("crashes") instanceof Number ? ((Number) g.get("crashes")).intValue() : 0;
        g.put("boot", bootId);
        g.put("crashes", ++n);
        Engine.write(f, Json.write(g));
        return n;
    }

    /** the guard's step after a crash: the count, and at CRASHES every mod's effects off; true when it turned them off */
    static boolean afterCrash(Engine e, String bootId, String dump) throws Exception {
        int n = count(e, bootId);
        System.out.println("audioguard: Android's audio server crashed (" + dump + "), " + n + " this start");
        if (n < CRASHES) return false;
        Map<String, Object> off = new LinkedHashMap<String, Object>();
        for (Map.Entry<String, String> m : off(e).entrySet()) off.put(m.getKey(), m.getValue());
        for (String m : withEffects(e.data)) {
            if (!off.containsKey(m)) off.put(m, "Android's audio server crashed " + n + " times in one start with them loaded");
        }
        Engine.write(new File(e.stateDir, OFF), Json.write(off));
        System.out.println("audioguard: mods' audio effects off: " + off.keySet());
        return true;
    }

    /** what the guard says on screen once it turned the effects off: rc of `engine audio-effects off` */
    static String toast(int rc) {
        if (rc == 0) {
            return "HMG-API turned the mods' audio effects off: Android's audio server kept crashing with them."
                    + " Updating the mod turns its effects on again (or: hmgapid engine audio-effects on, then Apply changes)";
        }
        return "HMG-API couldn't take the mods' audio effects out of Android's effects list (Android's audio server kept crashing"
                + " with them): uninstall the mod with audio effects in the HMG-API app";
    }

    public static void main(String[] a) throws Exception {
        Engine e = new Engine();
        List<String> on = withEffects(e.data);
        on.removeAll(off(e).keySet());
        if (on.isEmpty()) return;   // no mod's effects are on: nothing to watch (hmgapid drops the guard when the state is published)
        String bootId = Engine.read(new File(e.root + "/proc/sys/kernel/random/boot_id")).trim();
        // started at "boot", before the zygote: no zygote yet is a state like any other (-1), so a
        // crash loop that keeps Android from starting is counted too
        Watch w = new Watch(e.root);
        while (true) {
            File dump = crashed(e.root, w);
            if (dump != null && afterCrash(e, bootId, dump.getName())) {
                // hmgapid runs it on its own: it says it on screen, and publishing the state ends
                // this guard (hmgapid drops it), maybe before the answer comes back here
                System.out.println("audioguard: building the effects list again without them (engine audio-effects off)");
                Engine.Run r = Engine.exec(Engine.env("HMGAPI_HMGAPID", "/system/bin/hmgapid"), "engine", "audio-effects", "off", "--guard");
                System.out.println("audioguard: " + (r.code == 0 ? "effects list without them: " : "effects list NOT rebuilt (" + r.code + "): ") + r.text.trim());
                System.exit(0);   // nothing left to watch: no mod's effects are on
            }
            Thread.sleep(2000);
        }
    }
}
