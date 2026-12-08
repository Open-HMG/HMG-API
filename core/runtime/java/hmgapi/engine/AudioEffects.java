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
 * CarPlay's music goes from the CarPlay app's own library straight to the sound hardware
 * (tinyalsa), so no effect here touches it. Reverse lowers the volume and plays its beeps on
 * the amplifier side (the car's audio service sends both to the MICOM), after any effect, so
 * an effect can't take them away; the reverse camera app plays nothing through Android.
 *
 * The guard (main: HMG-API's service "audioguard", run by hmgapid while an enabled mod has
 * effects): it watches the audio server's process. A new process while the zygote stays the
 * same, with a new crash dump of /system/bin/mediaserver, is a crash (a restart someone asked
 * for leaves no crash dump; a restart of Android's framework restarts the zygote too). Two
 * crashes in one start turn every mod's effects off (state/audio-effects-off.json, the reason
 * per mod), put the stock effects list back (engine apply), and say so on screen. The owner
 * turns them back on with `hmgapid engine audio-effects on`.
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

    /** one mod's "effects" change into the merged set: null, or what's wrong with it */
    @SuppressWarnings("unchecked")
    static String declare(Map<String, String[]> into, String path, Map<String, Object> c, String mod, List<String> problems) {
        if (!CONF.equals(path)) return "audio effects go in " + CONF + " only";
        if (!"any".equals(c.get("stock"))) return "an \"effects\" change merges onto any version of the file: \"stock\": \"any\"";
        Object libs = c.get("libraries"), fx = c.get("effects");
        if (!(libs instanceof Map) || !(fx instanceof Map) || ((Map<String, Object>) fx).isEmpty()) {
            return "\"effects\" needs \"libraries\": {\"<name>\": \"/system/lib/soundfx/<file>.so\"} and \"effects\": {\"<name>\": {\"library\": \"<name>\", \"uuid\": \"<uuid>\"}}";
        }
        for (Map.Entry<String, Object> l : ((Map<String, Object>) libs).entrySet()) {
            if (!NAME.matcher(l.getKey()).matches()) return "library name \"" + l.getKey() + "\" (letters, digits, _)";
            if (!LIB.matcher(String.valueOf(l.getValue())).matches()) return "library " + l.getKey() + ": a file in /system/lib/soundfx (got " + l.getValue() + ")";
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

    /** engine audio-effects [on]: which mods have effects and whether the guard turned them off; on: back on */
    static int command(Engine e, String[] args) throws Exception {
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

    // ---- the guard

    /** a crash dump of the audio server newer than since (ms), or null */
    static File crashDump(String root, long since) {
        File[] ts = new File(root + "/data/tombstones").listFiles();
        if (ts == null) return null;
        for (File t : ts) {
            if (!t.getName().startsWith("tombstone_") || t.lastModified() <= since) continue;
            try {
                String head = Engine.read(t);
                if (head.length() > 8192) head = head.substring(0, 8192);
                if (head.contains(">>> /system/bin/mediaserver <<<")) return t;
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

    /**
     * One look: the audio server's and zygote's pids now, against the last look ({media, zygote,
     * last check ms}). Returns the crash dump when the audio server crashed since, else null.
     */
    static File crashed(String root, long[] last, long now) {
        int media = pid(root, "/system/bin/mediaserver"), zygote = pid(root, "zygote");
        File dump = null;
        if (last[0] > 0 && media > 0 && media != last[0] && zygote == last[1]) dump = crashDump(root, last[2] - 5000);
        if (media > 0) last[0] = media;
        if (zygote > 0) last[1] = zygote;
        last[2] = now;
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

    public static void main(String[] a) throws Exception {
        Engine e = new Engine();
        String bootId = Engine.read(new File(e.root + "/proc/sys/kernel/random/boot_id")).trim();
        long[] last = { 0, 0, System.currentTimeMillis() };
        while (true) {
            File dump = crashed(e.root, last, System.currentTimeMillis());
            if (dump != null && afterCrash(e, bootId, dump.getName())) {
                Engine.Run r = Engine.exec(Engine.env("HMGAPI_HMGAPID", "/system/bin/hmgapid"), "engine", "apply");
                System.out.println("audioguard: stock effects list back: " + r.text.trim());
                Engine.exec("/system/bin/am", "broadcast", "-a", "com.hkmc.intent.action.TOAST", "-e", "com.hkmc.intent.extra.TOAST_MESSAGE",
                        "HMG-API turned the mods' audio effects off: Android's audio server kept crashing with them",
                        "--ez", "com.hkmc.intent.extra.TOAST_POPUPSHOWING", "true");
                System.exit(0);   // nothing left to watch: no mod's effects are on
            }
            Thread.sleep(2000);
        }
    }
}
