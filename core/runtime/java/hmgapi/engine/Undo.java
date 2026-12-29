package hmgapi.engine;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

/**
 * What /system was at the last good start, kept until the next one (#628). An apply that finishes
 * can still leave a unit that doesn't start, and with a broken library Dalvik, so this engine,
 * doesn't run either. So the undo is boot.sh's (undo_files: sh, toolbox and hmgapid only), from a
 * plain list this class writes before an apply changes anything:
 *
 *   state/undo/list        boot &lt;boot_id the last apply ran in&gt;
 *                          firmware &lt;ro.build.fingerprint&gt;
 *                          binds &lt;mods|-&gt;
 *                          file &lt;md5|absent&gt; &lt;mode&gt; &lt;uid&gt; &lt;gid&gt; &lt;label|-&gt; &lt;copy|-&gt; &lt;mods|-&gt; &lt;path&gt;
 *                          folder &lt;path&gt;   (HMG-API made it since: gone again once empty; innermost first)
 *   state/undo/files/N     the saved copies, by the list's name
 *   state/undo/files.json, binds.txt   the engine's record and the binds then
 *   state/undo/stock/&lt;path&gt;             a stock backup that record names, replaced since (keepStock)
 *   state/undo/was-safe, was-tripped   safe mode or a tripped boot guard was there already
 *   state/undo/changed, by-owner       boot.sh's: an undo has begun (by hand), and isn't finished while they're there
 *
 * Several applies before a restart are one undo: a path keeps the first copy, so it always goes
 * back to the last state Android is known to have started with (none of the states in between was
 * ever started), and there's never more than one copy of a file. boot.sh drops the folder after a
 * good start in a later kernel boot. When the boot guard acts first, it puts the files back, turns
 * off the mods that changed them, and renames the folder to state/undone: settle() then makes the
 * record match. The way back to stock (engine restore) is never undone: it drops the list.
 */
final class Undo {
    static final String NOTICE = "public/undone";   // boot.sh's words for the owner, until they turn safe mode off, apply a change or restore

    static final class Entry {
        String md5 = "absent", mode = "-", uid = "-", gid = "-", context = "-", copy = "-";
        Set<String> mods = new TreeSet<String>();
    }

    final Engine e;
    final File dir;
    final Map<String, Entry> files = new LinkedHashMap<String, Entry>();
    final Set<String> bindMods = new TreeSet<String>();
    final TreeSet<String> folders = new TreeSet<String>();
    private int next;

    private Undo(Engine e) {
        this.e = e;
        dir = dir(e);
    }

    static File dir(Engine e) { return new File(e.stateDir, "undo"); }

    static File undone(Engine e) { return new File(e.stateDir, "undone"); }

    /** The undo so far, or a new one from the unit as it is now. Its list is written by write(). */
    static Undo open(Engine e) throws IOException {
        Undo u = new Undo(e);
        if (u.read(new File(u.dir, "list"), true)) return u;
        u = new Undo(e);
        Engine.rm(u.dir);   // none, or not of this firmware, or one cut off before its list was written
        new File(u.dir, "files").mkdirs();
        File binds = new File(e.stateDir, "binds.txt");
        Engine.write(new File(u.dir, "files.json"), e.stateFile.isFile() ? Engine.read(e.stateFile) : "{}");
        Engine.write(new File(u.dir, "binds.txt"), binds.isFile() ? Engine.read(binds) : "");
        return u;
    }

    private boolean read(File list, boolean thisFirmware) throws IOException {
        if (!list.isFile()) return false;
        for (String l : Engine.read(list).split("\n")) {
            String[] w = l.split(" ");
            if ("firmware".equals(w[0])) {
                if (thisFirmware && !l.equals("firmware " + firmware(e))) return false;
            } else if ("binds".equals(w[0]) && w.length == 2) {
                addMods(bindMods, w[1]);
            } else if ("folder".equals(w[0])) {
                if (w.length != 2 || !Engine.systemPath(w[1])) return false;
                folders.add(w[1]);
            } else if ("file".equals(w[0])) {
                if (w.length != 9 || !Engine.systemPath(w[8])) return false;
                Entry x = new Entry();
                x.md5 = w[1];
                x.mode = w[2];
                x.uid = w[3];
                x.gid = w[4];
                x.context = w[5];
                x.copy = w[6];
                addMods(x.mods, w[7]);
                if (x.copy.matches("[0-9]{1,8}")) next = Math.max(next, Integer.parseInt(x.copy) + 1);
                files.put(w[8], x);
            }
        }
        return true;
    }

    private static void addMods(Set<String> to, String list) {
        if (!"-".equals(list)) for (String m : list.split(",")) to.add(m);
    }

    /**
     * path is about to change for these mods. The first change since the last good start keeps a
     * checked copy of it here and returns that (the journal uses the same copy); null when there's
     * one already, or nothing to copy.
     */
    File keep(String path, File live, String md5, FileMeta m, Set<String> mods) throws IOException {
        Entry x = files.get(path);
        File copy = null;
        if (x == null) {
            x = new Entry();
            if (m != null) {
                x.copy = String.valueOf(next++);
                copy = new File(dir, "files/" + x.copy);
                x.md5 = Engine.checkedCopy(live, copy, md5);
                x.mode = m.modeString();
                x.uid = String.valueOf(m.uid);
                x.gid = String.valueOf(m.gid);
                if (m.context != null && m.context.matches("\\S+")) x.context = m.context;
            }
            files.put(path, x);
        }
        x.mods.addAll(mods);
        return copy;
    }

    /**
     * HMG-API's stock backup of path (odex: of that app's odex) is about to go or be replaced, as the file was
     * changed outside HMG-API and is taken as found. The record of the last good start may name that backup, and an
     * undo brings that record back: so it's kept here, the first time only, and stockBack() puts it back.
     */
    static void keepStock(Engine e, String path, boolean odex) {
        String file = odex ? odex(path) : path;
        File backup = e.backup(file), to = new File(dir(e), "stock" + file);
        if (!backup.isFile() || to.exists() || !new File(dir(e), "list").isFile()) return;
        try {
            Object files = Json.object(Engine.read(new File(dir(e), "files.json"))).get("files");
            Object r = files instanceof Map ? ((Map<?, ?>) files).get(path) : null;
            if (!(r instanceof Map) || (odex && !Boolean.TRUE.equals(((Map<?, ?>) r).get("app")))) return;
            Object md5 = ((Map<?, ?>) r).get(odex ? "odex" : "stock");   // null: an odex an older engine backed up
            if (md5 != null && !md5.equals(Engine.md5(backup))) return;
            to.getParentFile().mkdirs();
            backup.renameTo(to);   // if not: replaced, as without an undo
        } catch (Exception x) {
            e.out.add("note     " + path + ": couldn't keep its replaced stock backup for the undo (" + x + ")");
        }
    }

    /** the stock backups kept by keepStock for these paths, back in their place (a plan moves nothing: read from here) */
    private static void stockBack(Engine e, File undo, Iterable<String> paths) {
        for (String p : paths) {
            for (String f : p.endsWith(".apk") ? new String[] { p, odex(p) } : new String[] { p }) {
                File kept = new File(undo, "stock" + f);
                if (!kept.isFile()) continue;
                if (e.planOnly) {
                    e.keptStock.put(f, kept);
                    continue;
                }
                e.backup(f).getParentFile().mkdirs();
                if (!kept.renameTo(e.backup(f))) e.out.add("WARNING: couldn't put HMG-API's stock backup of " + f + " back");
            }
        }
    }

    private static String odex(String apk) { return apk.replaceAll("\\.apk$", ".odex"); }

    /** the list, whole, before anything it names changes */
    void write() throws IOException {
        mark("was-safe", Safe.file(e.data));
        mark("was-tripped", new File(e.data, "hook/tripped"));
        StringBuilder b = new StringBuilder();
        b.append("boot ").append(bootId(e)).append("\nfirmware ").append(firmware(e)).append("\nbinds ").append(ids(bindMods)).append('\n');
        for (Map.Entry<String, Entry> f : files.entrySet()) {
            Entry x = f.getValue();
            b.append("file ").append(x.md5).append(' ').append(x.mode).append(' ').append(x.uid).append(' ').append(x.gid).append(' ')
                    .append(x.context).append(' ').append(x.copy).append(' ').append(ids(x.mods)).append(' ').append(f.getKey()).append('\n');
        }
        for (String d : folders.descendingSet()) b.append("folder ").append(d).append('\n');
        Engine.write(new File(dir, "list"), b.toString());
    }

    /** boot.sh's marks of an undo that has begun and isn't finished (undo_cut), for the journal of the apply that ends it; null: none */
    static Map<String, Object> begun(Engine e) throws IOException {
        File owner = new File(dir(e), "by-owner"), changed = new File(dir(e), "changed");
        if (!owner.exists() && !changed.exists()) return null;
        Map<String, Object> m = new LinkedHashMap<String, Object>();
        m.put("by-owner", owner.exists());
        if (changed.isFile()) m.put("changed", Engine.read(changed));
        return m;
    }

    /** that undo ends here: the apply's journal is down and has the marks, in case the apply is taken back */
    static void end(Engine e) {
        new File(dir(e), "by-owner").delete();
        new File(dir(e), "changed").delete();
    }

    /** that apply was taken back (Engine.rollback), so the files are half undone again: boot.sh goes on with its undo */
    static void goOn(Engine e, Object begun) throws IOException {
        if (!(begun instanceof Map) || !new File(dir(e), "list").isFile()) return;
        Object changed = ((Map<?, ?>) begun).get("changed");
        if (changed != null) Engine.write(new File(dir(e), "changed"), String.valueOf(changed));
        if (Boolean.TRUE.equals(((Map<?, ?>) begun).get("by-owner"))) Engine.write(new File(dir(e), "by-owner"), "");
    }

    /** the guard had acted before this apply: that isn't what this apply did (boot.sh, guard_acted) */
    private void mark(String name, File there) throws IOException {
        File f = new File(dir, name);
        if (there.exists()) Engine.write(f, "");
        else f.delete();
    }

    /**
     * An apply or a restore while boot.sh's undo has begun and isn't finished (cut off, or a file that wouldn't go
     * back; boot.sh, undo_cut): it goes ahead, as the undo may never get to its end. The files that are back already
     * get their record of then, or it wouldn't know them for HMG-API's. An apply that changes files then ends that
     * undo (end()), and a restore drops it. A plan only looks, by the same record (the app applies nothing without
     * one). Cut off before that, or taken back, the undo still goes on, to the same end.
     */
    static void takeOver(Engine e) throws Exception {
        Undo u = new Undo(e);
        if (!(new File(u.dir, "by-owner").exists() || new File(u.dir, "changed").exists()) || !u.read(new File(u.dir, "list"), true)) return;
        if (!e.planOnly) u.whole();
        List<String> paths = new ArrayList<String>();
        for (Map.Entry<String, Entry> f : u.files.entrySet()) if (f.getValue().md5.equals(Engine.md5(e.sys(f.getKey())))) paths.add(f.getKey());
        int n = paths.size();
        Map<String, Object> was;
        try {
            was = Json.object(Engine.read(new File(u.dir, "files.json")));
        } catch (Exception x) {
            e.out.add("WARNING: the record from the last good start can't be read (" + x.getClass().getSimpleName() + "); `engine status` shows the files that went back");
            return;
        }
        Map<String, Object> state = e.loadState();
        paths.addAll(back(e, state, was, u.files.keySet(), paths));
        stockBack(e, u.dir, paths);
        if (e.planOnly) e.takenOver = state;
        else Engine.write(e.stateFile, Json.write(state));
        e.out.add("note     an undo of the last change wasn't finished: " + n + " of its " + u.files.size() + " file(s) are back, and this goes on from there");
    }

    /**
     * The power went in boot.sh's undo_put. A file that had just made room for its saved copy isn't on /system any
     * more: it's in state/undo/now.<copy> only (checked before it went), so it goes back first, or it would be gone
     * for good with this folder. What isn't wholly written beside a file goes too, for its room.
     */
    private void whole() throws Exception {
        List<String> gone = new ArrayList<String>();
        List<File> strays = new ArrayList<File>();
        for (Map.Entry<String, Entry> f : files.entrySet()) {
            File live = e.sys(f.getKey()), stray = new File(live.getPath() + ".hmgapi-new");
            if (stray.exists()) strays.add(stray);
            if (live.exists()) now(f.getValue()).delete();   // there again, so that copy is over
            else if (now(f.getValue()).isFile()) gone.add(f.getKey());
        }
        if (gone.isEmpty() && strays.isEmpty()) return;
        e.remount("rw");
        try {
            for (File f : strays) f.delete();
            for (String p : gone) {
                Entry x = files.get(p);
                Map<String, Object> m = new LinkedHashMap<String, Object>();
                m.put("mode", x.mode);
                if (x.uid.matches("[0-9]{1,9}")) m.put("uid", Long.valueOf(x.uid));
                if (x.gid.matches("[0-9]{1,9}")) m.put("gid", Long.valueOf(x.gid));
                if (!"-".equals(x.context)) m.put("context", x.context);
                FileMeta meta = FileMeta.from(m);
                e.put(now(x), e.sys(p), meta != null ? meta : FileMeta.defaults(p));
                now(x).delete();
                e.out.add("put back " + p + ": an undo that was cut off had taken it away to make room");
            }
        } finally {
            e.remount("ro");
        }
    }

    private File now(Entry x) { return new File(dir, "now." + x.copy); }

    private static String ids(Set<String> mods) {
        StringBuilder b = new StringBuilder();
        for (String m : mods) if (m.matches("[a-z0-9][a-z0-9-]*")) b.append(b.length() == 0 ? "" : ",").append(m);
        return b.length() == 0 ? "-" : b.toString();
    }

    static String bootId(Engine e) {
        try {
            String s = Engine.read(new File(e.root + "/proc/sys/kernel/random/boot_id")).trim();
            return s.matches("\\S+") ? s : "-";
        } catch (IOException x) {
            return "-";
        }
    }

    static String firmware(Engine e) {
        String s = e.getprop("ro.build.fingerprint");
        return s == null || s.trim().isEmpty() ? "-" : s.trim();
    }

    /**
     * Before any engine command that has the engine's lock: waits for boot.sh's undo if it's at work
     * (it checks for a running engine after taking its own lock, so never both), then makes the
     * record match an undo that finished without the engine. False: the undo is still at work.
     * (engine sites takes the lock in between and only waits, without it: it doesn't use the record.)
     */
    static boolean settle(Engine e) throws Exception {
        if (!over(e)) return false;
        File d = undone(e);
        if (!d.isDirectory()) return true;
        Undo u = new Undo(e);
        File base = new File(d, "files.json"), lost = new File(d, "lost");
        List<String> paths = new ArrayList<String>();
        if (u.read(new File(d, "list"), false)) paths.addAll(u.files.keySet());
        Set<String> stay = new TreeSet<String>();   // couldn't go back: still the later apply's
        if (lost.isFile()) stay.addAll(java.util.Arrays.asList(Engine.read(lost).split("\n")));
        paths.removeAll(stay);
        Map<String, Object> was = new LinkedHashMap<String, Object>();
        if (!paths.isEmpty()) try {
            was = Json.object(Engine.read(base));
        } catch (Exception x) {   // the records then stay as they are (status: CHANGED); it never stops an engine command for good
            paths.clear();
            e.out.add("WARNING: the record from the last good start can't be read (" + x.getClass().getSimpleName() + "); `engine status` shows the files that went back");
        }
        Map<String, Object> state = e.loadState();
        // the folders made since the last good start went with the undo: one that's there again, or had someone
        // else's file in it, isn't HMG-API's to take away (unless a file that couldn't go back is in it)
        Set<String> made = e.folders(state, Engine.MADE);
        for (String f : u.folders) {
            boolean in = false;
            for (String p : stay) in |= p.startsWith(f + "/");
            if (!in) made.remove(f);
        }
        Engine.setFolders(state, Engine.MADE, made);
        List<String> halves = back(e, state, was, u.files.keySet(), paths);
        Map<String, Object> j = e.journalFile.exists() ? e.journal() : null;
        if (j != null) {
            // an apply cut off, or a trial: its files are further back already, so recover only does its settings
            // and staged updates. A cut-off restore's (never undone) aren't in the list: those stay recover's, and so
            // does one the undo couldn't put back, as the journal may have a good copy of it
            File binds = new File(e.stateDir, "binds.txt");
            List<Object> rest = new ArrayList<Object>();
            for (Object o : (List<?>) j.get("entries")) {
                Object path = ((Map<?, ?>) o).get("path");
                if (!u.files.containsKey(path) || stay.contains(path)) rest.add(o);
            }
            j.put("entries", rest);
            j.put("binds", binds.isFile() ? Engine.read(binds) : null);
            back(e, (Map<?, ?>) j.get("state"), was, u.files.keySet(), paths);
            Engine.write(e.journalFile, Json.write(j));
        }
        stagedOff(e, u, j);
        paths.addAll(halves);
        stockBack(e, d, paths);
        Engine.write(e.stateFile, Json.write(state));
        new File(d, "list").delete();   // first, as in drop(): a cut in rm must not leave the list without the record it needs
        Engine.rm(d);
        e.out.add("undone   the boot guard's undo of what changed since the last good start is on record; the mods it turned off stay off until you turn them on");
        try {
            LiveState.publish(e);
        } catch (Exception x) {
            e.out.add("WARNING: couldn't publish the mods' state: " + x);   // the command goes on: the next one publishes it
        }
        return true;
    }

    /** waits for boot.sh's undo if it's at work, two minutes at most; false: it still is, and the owner is told */
    static boolean over(Engine e) throws InterruptedException {
        String t = e.host ? Engine.env("HMGAPI_TEST_UNDO_WAIT", null) : null;   // off-car tests: seconds
        int tries = t == null ? 600 : Integer.parseInt(t) * 5;
        for (int i = 0; atWork(e); i++) {
            if (i >= tries) {
                e.out.add("busy: HMG-API is putting back files that kept Android from starting; try again when it has");
                return false;
            }
            Thread.sleep(200);
        }
        return true;
    }

    /**
     * A mod boot.sh turned off whose staged update that apply had put in: recover puts the version before it back
     * (previous/&lt;id&gt;), so that one is off too.
     */
    private static void stagedOff(Engine e, Undo u, Map<String, Object> j) throws IOException {
        Set<String> staged = new TreeSet<String>(Catalog.swapped(e)), mods = new TreeSet<String>(u.bindMods);
        if (j != null && j.get("staged") instanceof List) for (Object o : (List<?>) j.get("staged")) staged.add(String.valueOf(o));
        for (Entry x : u.files.values()) mods.addAll(x.mods);
        staged.retainAll(mods);
        for (String id : staged) {
            File was = new File(e.data, "previous/" + id);
            if (id.matches("[a-z0-9][a-z0-9-]*") && was.isDirectory() && new File(e.data, "mods/" + id + "/.disabled").exists()) {
                new File(was, ".disabled").createNewFile();
            }
        }
    }

    /**
     * What stands in for an apply's journal that can't be read (engine recover): the list was written before that
     * journal, so it has every file the apply may have changed. As a journal: each one as at the last good start, with
     * the records and binds of then, and the mod versions that apply's staged updates replaced. Null without a list
     * of this firmware, or when its record can't be read.
     */
    static Map<String, Object> journal(Engine e) throws IOException {
        Undo u = new Undo(e);
        Map<String, Object> was, j = new LinkedHashMap<String, Object>();
        String binds;
        try {
            if (!u.read(new File(u.dir, "list"), true)) return null;
            was = Json.object(Engine.read(new File(u.dir, "files.json")));
            binds = Engine.read(new File(u.dir, "binds.txt"));
        } catch (Exception x) {
            return null;
        }
        List<Object> entries = new ArrayList<Object>(), staged = new ArrayList<Object>();
        for (Map.Entry<String, Entry> f : u.files.entrySet()) {
            Entry x = f.getValue();
            Map<String, Object> m = new LinkedHashMap<String, Object>();
            m.put("path", f.getKey());
            if (!"absent".equals(x.md5)) {
                if (!x.uid.matches("[0-9]{1,9}") || !x.gid.matches("[0-9]{1,9}")) return null;
                m.put("md5", x.md5);
                m.put("prev", new File(u.dir, "files/" + x.copy).getPath());
                m.put("mode", x.mode);
                m.put("uid", Long.valueOf(x.uid));
                m.put("gid", Long.valueOf(x.gid));
                if (!"-".equals(x.context)) m.put("context", x.context);
            }
            entries.add(m);
        }
        File[] previous = new File(e.data, "previous").listFiles();   // there only until the apply that took the update is final
        if (previous != null) for (File p : previous) {
            String id = p.getName();   // (one whose mod is gone can't go back, and mustn't hold up recover)
            if (new File(e.data, "mods/" + id).isDirectory() || new File(e.data, "pending/" + id).isDirectory()) staged.add(id);
        }
        Map<String, Object> state = e.loadState();
        back(e, state, was, u.files.keySet(), u.files.keySet());
        stockBack(e, u.dir, u.files.keySet());
        j.put("entries", entries);
        j.put(Engine.MADE, new ArrayList<Object>(u.folders));
        j.put("binds", binds.isEmpty() ? null : binds);
        j.put("staged", staged);
        j.put("state", state);
        return j;
    }

    /**
     * The records of the files that went back (paths, of the undo's all) as they were. An app is two files with one
     * record, the .apk's: with only one of them back, the record it has now stays, else the one it had then, marked
     * "half", so the next apply or restore writes both (Engine.half). Returned: the apps with the one it had then.
     */
    @SuppressWarnings("unchecked")
    private static List<String> back(Engine e, Map<?, ?> state, Map<String, Object> was, Set<String> all, java.util.Collection<String> paths) {
        List<String> halves = new ArrayList<String>();
        if (!(state.get("files") instanceof Map)) return halves;
        Map<String, Object> to = (Map<String, Object>) state.get("files");
        for (String key : new String[] { Engine.MADE, Engine.OPENED }) {
            // those of then and now, but only the ones there: one the undo took away may be someone else's when it's there again
            Map<String, Object> there = e.folderRecords(state, key);
            there.putAll(e.folderRecords(was, key));
            Engine.setFolders((Map<String, Object>) state, key, there.values());
        }
        Map<?, ?> from = was.get("files") instanceof Map ? (Map<?, ?>) was.get("files") : new LinkedHashMap<String, Object>();
        for (String p : all) {
            boolean isBack = paths.contains(p);
            Object r = from.get(p);
            if (p.endsWith(".apk") && all.contains(odex(p)) && isBack != paths.contains(odex(p)) && (app(to.get(p)) || app(r))) {
                if (!app(to.get(p))) halves.add(p);
                Map<String, Object> half = new LinkedHashMap<String, Object>((Map<String, Object>) (app(to.get(p)) ? to.get(p) : r));
                half.put("half", true);
                to.put(p, half);
            } else if (isBack) {
                if (r != null) to.put(p, r);
                else to.remove(p);
            }
        }
        return halves;
    }

    private static boolean app(Object record) {
        return record instanceof Map && Boolean.TRUE.equals(((Map<?, ?>) record).get("app"));
    }

    /** boot.sh holds its undo lock (/dev, so never one from an earlier boot) and still runs */
    static boolean atWork(Engine e) {
        try {
            String pid = Engine.read(new File(e.root + "/dev/.hmgapi-undo/pid")).trim();
            return pid.matches("[0-9]+") && Engine.read(new File(e.root + "/proc/" + pid + "/cmdline")).contains("boot.sh");
        } catch (IOException x) {
            return false;
        }
    }

    /** back at stock (engine restore): nothing may put a mod's file back any more */
    static void drop(Engine e) {
        new File(dir(e), "list").delete();   // first: without it the rest is nothing
        Engine.rm(dir(e));
    }

    /** engine status: what isn't proven by a good start yet, and what was undone */
    static void describe(Engine e) throws IOException {
        Undo u = new Undo(e);
        if (u.read(new File(u.dir, "list"), true)) {
            int n = 0;
            for (Map.Entry<String, Entry> f : u.files.entrySet()) if (!f.getValue().md5.equals(Engine.md5(e.sys(f.getKey())))) n++;
            if (n > 0) e.out.add("unproven " + n + " file(s) changed since the last good start: put back at a start if Android fails to start several times (state/undo)");
        }
        File n = new File(e.data, NOTICE);
        if (n.isFile()) e.out.add("undone   " + Engine.read(n).trim());
    }
}
