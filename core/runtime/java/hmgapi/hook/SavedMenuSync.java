package hmgapi.hook;

import hmgapi.engine.Json;
import hmgapi.engine.SystemCheck;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Per-profile saved-menu (HomeSetting all_menu) coordination and mod.json tile parsing
 * for HMG-API launcher entries.
 *
 * Kept free of Android framework and org.json imports so off-car unit tests can exercise
 * boot/live tile loading (icons, id check, SystemCheck), one-time seeding, upgrade
 * migration, hidden-tile preservation, slot preservation across mod disable, and mod
 * uninstall cleanup directly on the host JVM.
 */
final class SavedMenuSync {
    private SavedMenuSync() {}

    static final String SEEDED_FILE = "hmgapi-seeded-menu.json";
    static final int ITEM_ID_BASE = 9000;
    static final int ITEM_ID_LEGACY = 90;
    static final int EMPTY_ITEM_ID = 39;
    static final String EMPTY_TOKEN = "Empty view";

    /** Parsed launcher tile declaration and pictures from a mod folder. */
    static final class Tile {
        final String packageName;
        final String className;
        final String title;
        final byte[] iconDay;
        final byte[] iconNight;
        final byte[] iconDisabledDay;
        final byte[] iconDisabledNight;

        Tile(String packageName, String className, String title, byte[] iconDay, byte[] iconNight,
                byte[] iconDisabledDay, byte[] iconDisabledNight) {
            this.packageName = packageName;
            this.className = className;
            this.title = title;
            this.iconDay = iconDay;
            this.iconNight = iconNight;
            this.iconDisabledDay = iconDisabledDay;
            this.iconDisabledNight = iconDisabledNight;
        }
    }

    static final class Spec {
        final String packageName;
        final String className;
        final int itemId;
        final boolean enabled;
        final boolean installed;

        Spec(String packageName, String className, int itemId, boolean enabled, boolean installed) {
            this.packageName = packageName;
            this.className = className;
            this.itemId = itemId;
            this.enabled = enabled;
            this.installed = installed;
        }
    }

    static final class ProfileResult {
        final String updatedMenuJson;
        final boolean seededChanged;
        final List<String> logs;

        ProfileResult(String updatedMenuJson, boolean seededChanged, List<String> logs) {
            this.updatedMenuJson = updatedMenuJson;
            this.seededChanged = seededChanged;
            this.logs = logs;
        }
    }

    /**
     * Checks mod.json "system" requirements the same way at boot and on live enable.
     * Returns the plain-words refusal reason when unsupported, or null when allowed.
     */
    static String checkSystem(String id, Map<String, Object> raw, Map<String, Object> hmgapi,
            SystemCheck.Facts facts, List<String> logs) {
        if (raw == null || !raw.containsKey("system") || facts == null) return null;
        String why = SystemCheck.check(raw.get("system"), facts, SystemCheck.asksHotspot(raw));
        if (why != null && !SystemCheck.ignored(hmgapi, id)) return why;
        if (why != null && logs != null) {
            logs.add("mods: " + id + ": " + why + "; overrides.ignore_system is set, loading it at the owner's risk");
        }
        return null;
    }

    /**
     * Validates mod.json id + system requirements and reads provides.launcher (with all four
     * optional tile pictures). Returns null if SystemCheck refuses the mod.
     */
    @SuppressWarnings("unchecked")
    static List<Tile> tilesOf(String id, File dir, Map<String, Object> raw, Map<String, Object> hmgapi,
            SystemCheck.Facts facts, List<String> logs) {
        String modId = raw == null ? "" : optStr(raw, "id");
        if (id == null || !id.equals(modId)) {
            throw new IllegalArgumentException("mod.json id \"" + (modId == null ? "" : modId)
                    + "\" doesn't match folder " + id);
        }
        String why = checkSystem(id, raw, hmgapi, facts, logs);
        if (why != null) {
            if (logs != null) logs.add("mods: " + id + " not loaded: " + why);
            return null;
        }
        Object provObj = raw.get("provides");
        if (!(provObj instanceof Map)) return Collections.emptyList();
        Object listObj = ((Map<String, Object>) provObj).get("launcher");
        if (!(listObj instanceof List)) return Collections.emptyList();
        List<Object> entries = (List<Object>) listObj;
        List<Tile> out = new ArrayList<Tile>(entries.size());
        for (Object item : entries) {
            if (!(item instanceof Map)) throw new IllegalArgumentException(id + ": launcher entry isn't an object");
            Map<String, Object> e = (Map<String, Object>) item;
            String pkg = reqStr(id, e, "package");
            String cls = reqStr(id, e, "class");
            if (cls.startsWith(".")) cls = pkg + cls;
            out.add(new Tile(pkg, cls, optStr(e, "title"),
                    picture(dir, optStr(e, "icon"), logs),
                    picture(dir, optStr(e, "icon_night"), logs),
                    picture(dir, optStr(e, "icon_disabled"), logs),
                    picture(dir, optStr(e, "icon_disabled_night"), logs)));
        }
        return out;
    }

    /**
     * Resolved launcher activity class names declared in dir/mod.json (empty if absent or invalid).
     * Shared by boot-disabled slot preservation and live reload tile detection.
     */
    @SuppressWarnings("unchecked")
    static List<String> declaredClasses(String id, File dir) {
        if (id == null || dir == null) return Collections.emptyList();
        File mj = new File(dir, "mod.json");
        if (!mj.isFile()) return Collections.emptyList();
        try {
            Map<String, Object> raw = Json.object(readUtf8(mj));
            if (!id.equals(optStr(raw, "id"))) return Collections.emptyList();
            Object provObj = raw.get("provides");
            if (!(provObj instanceof Map)) return Collections.emptyList();
            Object listObj = ((Map<String, Object>) provObj).get("launcher");
            if (!(listObj instanceof List)) return Collections.emptyList();
            List<String> out = new ArrayList<String>();
            for (Object item : (List<Object>) listObj) {
                if (!(item instanceof Map)) continue;
                Map<String, Object> e = (Map<String, Object>) item;
                String pkg = optStr(e, "package");
                String cls = optStr(e, "class");
                if (pkg == null || pkg.isEmpty() || cls == null || cls.isEmpty()) continue;
                if (cls.startsWith(".")) cls = pkg + cls;
                out.add(cls);
            }
            return out;
        } catch (Exception ignored) {
            return Collections.emptyList();
        }
    }

    /** A PNG in the mod's folder (at most 256 KB), or null. */
    static byte[] picture(File dir, String rel, List<String> logs) {
        if (rel == null || rel.isEmpty() || rel.startsWith("/") || rel.contains("..")) return null;
        File f = new File(dir, rel);
        if (!f.isFile() || f.length() > 256 * 1024) {
            if (logs != null) logs.add("mods: " + dir.getName() + ": tile picture " + rel + " missing or over 256 KB");
            return null;
        }
        try {
            byte[] b = readBytes(f);
            return b.length == 0 ? null : b;
        } catch (IOException e) {
            return null;
        }
    }

    /**
     * Syncs one profile's all_menu JSON against HMG-API's launcher entries:
     * - Installed entries already on the grid (enabled or disabled) keep their saved slot,
     *   are recorded in {@code seeded} (covering upgrades), and have stale itemIds updated in place.
     * - Entries of mods disabled at boot ({@code disabledClasses}) likewise keep their saved
     *   slot and {@code seeded} flag across restarts, while the in-memory menu list omits them.
     * - Active (enabled + installed) entries not on the grid and not yet in {@code seeded}
     *   are placed into the first "Empty view" slot and recorded in {@code seeded}.
     * - Seeded entries later hidden or removed from the grid by the owner are NOT re-inserted.
     * - Entries whose mod (or target package) is gone have their HMG-API slot emptied and are
     *   removed from {@code seeded}, so re-installing seeds them cleanly again.
     */
    @SuppressWarnings("unchecked")
    static ProfileResult syncProfile(String user, String menuJson, List<Spec> specs,
            Set<String> disabledClasses, Set<String> seeded) {
        Map<String, Object> root = Json.object(menuJson);
        Object rawArr = root.get("menuItems");
        if (!(rawArr instanceof List)) {
            return new ProfileResult(null, false, Collections.<String>emptyList());
        }
        List<Object> arr = (List<Object>) rawArr;
        Map<String, Spec> byClass = new LinkedHashMap<String, Spec>();
        for (Spec s : specs) byClass.put(s.className, s);

        boolean menuChanged = false;
        boolean seededChanged = false;
        List<String> logs = new ArrayList<String>();
        Set<String> present = new HashSet<String>();

        for (int k = 0; k < arr.size(); k++) {
            Object elem = arr.get(k);
            if (!(elem instanceof Map)) continue;
            Map<String, Object> it = (Map<String, Object>) elem;
            int id = intVal(it.get("itemId"), -1);
            String cls = strVal(it.get("className"));
            boolean ours = id >= ITEM_ID_BASE || id == ITEM_ID_LEGACY;
            Spec m = byClass.get(cls);
            boolean keptDisabled = m == null && disabledClasses != null && disabledClasses.contains(cls);
            if (ours && !keptDisabled && (m == null || !m.installed)) {
                arr.set(k, emptySlot());
                menuChanged = true;
                if (seeded.remove(cls)) seededChanged = true;
                logs.add("saved menu (" + user + "): removed " + cls + " (its mod is gone), slot " + (k + 1));
            } else if (m != null && m.installed) {
                present.add(cls);
                if (seeded.add(cls)) seededChanged = true;
                if (id != m.itemId) {
                    it.put("itemId", Long.valueOf(m.itemId));
                    menuChanged = true;
                }
            } else if (ours && keptDisabled) {
                present.add(cls);
                if (seeded.add(cls)) seededChanged = true;
            }
        }

        for (Iterator<String> sit = seeded.iterator(); sit.hasNext();) {
            String cls = sit.next();
            Spec m = byClass.get(cls);
            boolean keptDisabled = m == null && disabledClasses != null && disabledClasses.contains(cls);
            if (!keptDisabled && (m == null || !m.installed)) {
                sit.remove();
                seededChanged = true;
            }
        }

        for (Spec m : specs) {
            if (!m.enabled || !m.installed || present.contains(m.className) || seeded.contains(m.className)) continue;
            int empty = -1;
            for (int k = 0; k < arr.size() && empty < 0; k++) {
                Object elem = arr.get(k);
                if (elem instanceof Map && EMPTY_TOKEN.equals(strVal(((Map<String, Object>) elem).get("packageName")))) {
                    empty = k;
                }
            }
            if (empty < 0) {
                logs.add("saved menu (" + user + "): no empty slot for " + m.className);
                continue;
            }
            arr.set(empty, slot(m.packageName, m.itemId, m.className));
            seeded.add(m.className);
            seededChanged = true;
            menuChanged = true;
            logs.add("saved menu (" + user + "): added " + m.className + " in slot " + (empty + 1));
        }

        return new ProfileResult(menuChanged ? compactJson(root) : null, seededChanged, logs);
    }

    @SuppressWarnings("unchecked")
    static Map<String, Set<String>> readSeeded(File file) {
        Map<String, Set<String>> out = new LinkedHashMap<String, Set<String>>();
        if (file == null || !file.isFile()) return out;
        try {
            Map<String, Object> root = Json.object(readUtf8(file));
            Object raw = root.get("seeded");
            if (!(raw instanceof Map)) return out;
            for (Map.Entry<String, Object> e : ((Map<String, Object>) raw).entrySet()) {
                Set<String> set = new LinkedHashSet<String>();
                if (e.getValue() instanceof List) {
                    for (Object v : (List<Object>) e.getValue()) {
                        if (v != null) set.add(String.valueOf(v));
                    }
                }
                out.put(e.getKey(), set);
            }
        } catch (Exception ignored) {
            // Corrupt state must never prevent launcher menu sync; existing grid items re-record cleanly.
        }
        return out;
    }

    /**
     * Atomically writes and fsyncs the small seeded-tile record. Called on the launcher's
     * background menu-load task only when the seeded set actually changes.
     */
    static void writeSeeded(File file, Map<String, Set<String>> seededByProfile) throws IOException {
        if (file == null) return;
        File parent = file.getParentFile();
        if (parent != null && !parent.exists()) parent.mkdirs();
        Map<String, Object> seededObj = new LinkedHashMap<String, Object>();
        for (Map.Entry<String, Set<String>> e : seededByProfile.entrySet()) {
            seededObj.put(e.getKey(), new ArrayList<Object>(e.getValue()));
        }
        Map<String, Object> root = new LinkedHashMap<String, Object>();
        root.put("seeded", seededObj);
        byte[] bytes = (Json.write(root) + "\n").getBytes("UTF-8");
        File tmp = new File(parent, "." + file.getName() + ".tmp");
        FileOutputStream out = new FileOutputStream(tmp);
        try {
            out.write(bytes);
            out.getFD().sync();
        } finally {
            out.close();
        }
        if (!tmp.renameTo(file)) {
            FileOutputStream direct = new FileOutputStream(file);
            try {
                direct.write(bytes);
                direct.getFD().sync();
            } finally {
                direct.close();
            }
            tmp.delete();
        }
    }

    private static Map<String, Object> emptySlot() {
        return slot(EMPTY_TOKEN, EMPTY_ITEM_ID, EMPTY_TOKEN);
    }

    private static Map<String, Object> slot(String packageName, int itemId, String className) {
        Map<String, Object> it = new LinkedHashMap<String, Object>();
        it.put("packageName", packageName);
        it.put("itemId", Long.valueOf(itemId));
        it.put("className", className);
        return it;
    }

    private static String reqStr(String id, Map<String, Object> m, String key) {
        String s = optStr(m, key);
        if (s == null || s.isEmpty()) throw new IllegalArgumentException(id + ": missing \"" + key + "\"");
        return s;
    }

    private static String optStr(Map<String, Object> m, String key) {
        Object o = m == null ? null : m.get(key);
        return o instanceof String ? (String) o : null;
    }

    private static int intVal(Object o, int fallback) {
        return o instanceof Number ? ((Number) o).intValue() : fallback;
    }

    private static String strVal(Object o) {
        return o == null ? "" : String.valueOf(o);
    }

    static byte[] readBytes(File f) throws IOException {
        InputStream in = new FileInputStream(f);
        try {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] b = new byte[8192];
            int n;
            while ((n = in.read(b)) > 0) out.write(b, 0, n);
            return out.toByteArray();
        } finally {
            in.close();
        }
    }

    private static String readUtf8(File f) throws IOException {
        return new String(readBytes(f), "UTF-8");
    }

    /** Single-line JSON matching org.json.JSONObject.toString() for the all_menu column. */
    @SuppressWarnings("unchecked")
    static String compactJson(Object v) {
        StringBuilder b = new StringBuilder();
        appendCompact(b, v);
        return b.toString();
    }

    @SuppressWarnings("unchecked")
    private static void appendCompact(StringBuilder b, Object v) {
        if (v == null) {
            b.append("null");
        } else if (v instanceof String) {
            quote(b, (String) v);
        } else if (v instanceof Boolean || v instanceof Number) {
            b.append(v);
        } else if (v instanceof Map) {
            b.append('{');
            int n = 0;
            for (Map.Entry<String, Object> e : ((Map<String, Object>) v).entrySet()) {
                if (n++ > 0) b.append(',');
                quote(b, e.getKey());
                b.append(':');
                appendCompact(b, e.getValue());
            }
            b.append('}');
        } else if (v instanceof List) {
            b.append('[');
            List<Object> a = (List<Object>) v;
            for (int i = 0; i < a.size(); i++) {
                if (i > 0) b.append(',');
                appendCompact(b, a.get(i));
            }
            b.append(']');
        } else {
            quote(b, String.valueOf(v));
        }
    }

    private static void quote(StringBuilder b, String s) {
        b.append('"');
        for (int k = 0; k < s.length(); k++) {
            char c = s.charAt(k);
            switch (c) {
                case '"': b.append("\\\""); break;
                case '\\': b.append("\\\\"); break;
                case '\n': b.append("\\n"); break;
                case '\t': b.append("\\t"); break;
                case '\r': b.append("\\r"); break;
                case '\b': b.append("\\b"); break;
                case '\f': b.append("\\f"); break;
                default:
                    if (c < 0x20) b.append(String.format("\\u%04x", (int) c));
                    else b.append(c);
            }
        }
        b.append('"');
    }
}
