package hmgapi.engine;

import java.io.File;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * A mod's relocatable native recipes ("hooks": {"native_sites": {"<lib>.so": ["<file>", ...]}},
 * SiteFind's format), resolved for the library this unit has. Next to "native" (fixed
 * recipes, one build each): an app tries a mod's fixed recipes first, then these.
 *
 * Finding a site can take an md5 per byte of the library: tens of seconds on the unit for
 * a site searched in the whole library. So the engine resolves them (engine sites, at boot)
 * and keeps each result by the recipe's and the library's md5, in
 * /data/hmgapi/public/sites/<mod>/, where the apps read it. A state publish (every apply,
 * install and switch) reuses kept results and resolves only bounded recipes, which cost
 * little; for any other it starts engine sites detached, so it never waits on a search.
 * Nor does anything else: engine sites searches without the engine's lock, takes it only to
 * see what's needed and to store each result (after checking that the mod, the recipe and the
 * library are still the ones it searched), and there's one search at a time (run). A result:
 *   <name>.<recipe md5, 8>.<library md5>.recipe   the plain recipe (MemRecipe) for that build
 *   <name>.<recipe md5, 8>.<library md5>.why      why it doesn't fit that build
 * An app with no result for its library's md5 (the library changed since) resolves the
 * recipe itself only if every site says where to look (in <symbol> or at <ref>), which
 * costs little; otherwise the mod's native patch waits for the engine (the next start).
 *
 * Only hashes and the mod's own bytes are in a result: it's the mod's recipe, with the
 * offsets filled in. HMG-API ships the mechanism; the recipes stay the mods'.
 */
public final class SiteRecipes {
    private SiteRecipes() {}

    static final String DIR = "public/sites";

    /** a recipe file's name in the cache: its path in the mod, each other byte (and '_') as _xx, so two names never share one */
    static String safe(String name) {
        StringBuilder b = new StringBuilder();
        for (byte c : bytes(name)) {
            char ch = (char) (c & 0xff);
            if (ch < 0x80 && (Character.isLetterOrDigit(ch) || ch == '.' || ch == '-')) b.append(ch);
            else b.append('_').append(String.format("%02x", c & 0xff));
        }
        return b.toString();
    }

    static File base(File data, String mod, String name, String text, String libMd5) {
        return new File(new File(data, DIR + "/" + safe(mod)), safe(name) + "." + MemRecipe.md5(bytes(text)).substring(0, 8) + "." + libMd5);
    }

    static byte[] bytes(String s) {
        try {
            return s.getBytes("UTF-8");
        } catch (java.io.UnsupportedEncodingException e) {
            throw new IllegalStateException(e);
        }
    }

    /** the device path a recipe patches (its "file" line), or null */
    static String fileOf(String text) {
        for (String raw : text.split("\n")) {
            String[] w = SiteFind.words(raw);
            if (w != null && w[0].equals("file") && w.length > 1) return w[1];
        }
        return null;
    }

    /**
     * In an app: this mod's relocatable recipe as a plain one for the library at libPath
     * (md5 libMd5), or null and why (why[0]).
     */
    public static MemRecipe forLibrary(File data, String mod, String name, String text, String libPath, String libMd5, String[] why) {
        try {
            File b = base(data, mod, name, text, libMd5);
            File ok = new File(b.getPath() + ".recipe"), no = new File(b.getPath() + ".why");
            if (ok.isFile()) return MemRecipe.parse(Engine.read(ok));
            if (no.isFile()) {
                why[0] = name + ": " + Engine.read(no).trim();
                return null;
            }
            if (!SiteFind.bounded(text)) {
                why[0] = name + ": not resolved for this build of the library yet (md5 " + libMd5 + "); the engine does it at the next start";
                return null;
            }
            SiteFind.Resolved r = SiteFind.resolve(text, SiteFind.bytes(new File(libPath)));
            if (r.recipe == null) {
                why[0] = name + ": " + r.why;
                return null;
            }
            return MemRecipe.parse(r.recipe);
        } catch (Exception e) {
            why[0] = name + ": " + e;
            return null;
        }
    }

    /** a recipe engine sites has to search a library for */
    static final class Job {
        final File modDir, lib;
        final String name, text, path, libMd5;

        Job(File modDir, String name, String text, File lib, String path, String libMd5) {
            this.modDir = modDir;
            this.name = name;
            this.text = text;
            this.lib = lib;
            this.path = path;
            this.libMd5 = libMd5;
        }

        String key() {
            return modDir.getName() + "/" + name + " " + MemRecipe.md5(bytes(text)) + " " + libMd5;
        }

        /** the mod still on, the recipe and the library as they were read? (under the engine's lock) */
        boolean still(Engine e, SiteFind.Found found) throws Exception {
            File rf = new File(modDir, name);
            return new File(modDir, "mod.json").isFile() && !new File(modDir, ".disabled").exists()
                    && rf.isFile() && text.equals(Engine.read(rf)) && lib.isFile() && libMd5.equals(found.md5(e, lib));
        }
    }

    /**
     * engine sites: every enabled mod's relocatable recipes, resolved for this unit's libraries
     * (kept results are reused). One runs at a time (state/sites.lock). Another says so and ends:
     * it left state/sites.again first, and the one running looks for that once more after it has
     * let its lock go, so what the other came for is never missed.
     */
    static int run(Engine e) throws Exception {
        File again = again(e);
        again.createNewFile();
        Set<String> tried = new java.util.HashSet<String>();
        SiteFind.Found found = new SiteFind.Found();
        boolean taken = true;   // the request's file could be deleted (else it would be seen again for ever)
        while (taken && again.exists()) {
            java.io.RandomAccessFile l = searchLock(e);
            if (l == null) {
                e.out.add("sites  another engine sites is searching: it looks at these too");
                return 0;
            }
            try {
                do {
                    taken = again.delete();
                    if (!pass(e, tried, found)) {
                        again.createNewFile();
                        e.out.add("sites  not done: the next start does the rest, or the next change of a mod");
                        return 4;
                    }
                } while (taken && again.exists());
            } finally {
                l.close();   // the lock goes with the file
            }
        }
        return 0;
    }

    static File again(Engine e) {
        return new File(e.stateDir, "sites.again");
    }

    /** engine sites' own lock (held until the file is closed), or null while another has it */
    static java.io.RandomAccessFile searchLock(Engine e) throws java.io.IOException {
        java.io.RandomAccessFile f = new java.io.RandomAccessFile(new File(e.stateDir, "sites.lock"), "rw");
        java.nio.channels.FileLock l = null;
        try {
            l = f.getChannel().tryLock();
        } catch (java.io.IOException x) {
            l = null;
        }
        if (l != null) return f;
        f.close();
        return null;
    }

    static final int LOCK_TRIES = 4;

    /**
     * the engine's lock, and no undo of boot.sh's at work (as every engine run that has it: Undo.settle).
     * What a search found took minutes, so one wait that ends without it isn't the end: an hour in all
     * behind another run (Engine.lock: 15 minutes each), 8 minutes for an undo, without the lock meanwhile.
     * Only a wait that ran out counts as a try: after an undo that ended in the last one, it still looks.
     */
    static boolean lock(Engine e) throws Exception {
        int said = e.out.size();
        for (int i = 0; i < LOCK_TRIES; ) {
            while (e.out.size() > said) e.out.remove(e.out.size() - 1);   // only the last wait's "busy"
            if (!Undo.over(e) || !e.lock("sites")) {
                i++;
                continue;
            }
            if (!Undo.atWork(e)) return true;
            Engine.release();   // one that began since: waited for first
        }
        return false;
    }

    /** search for whatever has no result yet, until nothing new is left; false: the engine's lock never came free, or an undo is still at work */
    static boolean pass(Engine e, Set<String> tried, SiteFind.Found found) throws Exception {
        for (boolean first = true; ; first = false) {
            List<Job> jobs = new java.util.ArrayList<Job>();
            if (!lock(e)) return false;
            int said = e.out.size();
            try {
                run(e, jobs, found);
            } finally {
                Engine.release();
            }
            // a look after a search: the results it just stored aren't news
            if (!first) for (int i = e.out.size() - 1; i >= said; i--) if (e.out.get(i).endsWith("(kept)")) e.out.remove(i);
            boolean any = false;
            for (Job j : jobs) {
                if (!tried.add(j.key())) continue;
                any = true;
                if (!search(e, j, tried, found)) return false;
            }
            if (!any) return true;
        }
    }

    /** one recipe: the search without the engine's lock and below everything else, then the result stored under it */
    static boolean search(Engine e, Job j, Set<String> tried, SiteFind.Found found) throws Exception {
        String what = "sites  " + j.modDir.getName() + ": " + j.name;
        SiteFind.Resolved r = null;
        String failed = null;
        priority(e, 19);
        try {
            byte[] lib = SiteFind.bytes(j.lib);
            if (MemRecipe.md5(lib).equals(j.libMd5)) r = SiteFind.resolve(j.text, lib, found);
            testPause(e);
        } catch (Exception x) {
            failed = what + ": " + x;
        } finally {
            priority(e, 0);   // others wait for the lock it takes next
        }
        if (failed != null) {
            e.out.add(failed);
            return true;
        }
        if (!lock(e)) return false;
        try {
            if (r == null || !j.still(e, found)) {
                tried.remove(j.key());   // back as it was later on: searched then
                e.out.add(what + " or " + j.path + " changed meanwhile: looked at again");
            } else {
                store(e, j.modDir, j.name, j.text, j.path, j.libMd5, r);
                readable(new File(e.data, DIR));
            }
        } catch (Exception x) {
            e.out.add(what + ": " + x);
        } finally {
            Engine.release();
        }
        return true;
    }

    /** this thread's nice value on the unit (with 10 and up Android's background group too); nothing on a desktop */
    static void priority(Engine e, int nice) {
        if (e.host) return;
        try {
            Class.forName("android.os.Process").getMethod("setThreadPriority", int.class).invoke(null, nice);
        } catch (Throwable x) {
            // the search runs at the normal priority
        }
    }

    /** off-car tests: a search that lasts while the file HMGAPI_TEST_SITES_HOLD names is there; it says it's searching in <file>.on */
    private static void testPause(Engine e) throws Exception {
        String f = e.host ? Engine.env("HMGAPI_TEST_SITES_HOLD", null) : null;
        if (f == null || !new File(f).exists()) return;
        new File(f + ".on").createNewFile();
        while (new File(f).exists()) Thread.sleep(20);
    }

    /**
     * Under the engine's lock. jobs: gets the recipes that need a search (engine sites). null: a
     * state publish, which starts a detached engine sites for them; true when it's needed.
     */
    @SuppressWarnings("unchecked")
    static boolean run(Engine e, List<Job> jobs, SiteFind.Found found) {
        File cache = new File(e.data, DIR);
        Set<String> mods = new LinkedHashSet<String>();
        boolean left = false;
        File[] ds = new File(e.data, "mods").listFiles();
        if (ds != null) {
            java.util.Arrays.sort(ds);
            for (File d : ds) {
                File mf = new File(d, "mod.json");
                if (!d.isDirectory() || new File(d, ".disabled").exists() || !mf.isFile()) continue;
                Map<String, Object> mod;
                try {
                    mod = Json.object(Engine.read(mf));
                } catch (Exception x) {
                    continue;   // the mod loader reports it
                }
                Object hooks = mod.get("hooks");
                Object nat = hooks instanceof Map ? ((Map<String, Object>) hooks).get("native_sites") : null;
                if (!(nat instanceof Map)) continue;
                mods.add(safe(d.getName()));
                Set<String> keep = new java.util.HashSet<String>();   // this mod's current results' names
                for (Map.Entry<String, Object> lib : ((Map<String, Object>) nat).entrySet()) {
                    if (!(lib.getValue() instanceof List)) continue;
                    for (Object f : (List<Object>) lib.getValue()) left |= resolveOne(e, d, String.valueOf(f), jobs, found, keep);
                }
                // results for other builds of the libraries, older versions of the recipes, recipes the mod dropped
                File[] old = new File(cache, safe(d.getName())).listFiles();
                if (old != null) for (File o : old) if (!keep.contains(o.getName())) Engine.rm(o);
            }
        }
        // results of mods that are gone or off
        File[] kept = cache.listFiles();
        if (kept != null) for (File k : kept) if (!mods.contains(k.getName())) Engine.rm(k);
        if (cache.isDirectory()) readable(cache);
        if (left) later(e);
        return left;
    }

    /** engine sites, detached: it takes the engine lock once this run lets it go. Not when one runs: that one is asked to look again */
    static void later(Engine e) {
        try {
            again(e).createNewFile();   // before the look at the lock (run)
            java.io.RandomAccessFile l = searchLock(e);
            if (l == null) {
                e.out.add("sites  the rest resolve in the background (the engine sites that's running)");
                return;
            }
            l.close();
        } catch (java.io.IOException x) {
            // a new one then: it finds out itself
        }
        if (e.host) {
            e.out.add("sites  the rest resolve in the background (engine sites)");
            return;
        }
        try {
            String h = Engine.env("HMGAPI_HMGAPID", "/system/bin/hmgapid");
            ProcessBuilder pb = new ProcessBuilder("/system/bin/sh", "-c",
                    "(" + h + " engine sites) </dev/null >" + new File(e.data, "sites.log").getPath() + " 2>&1 &");
            pb.environment().remove(Engine.LOCKED_ENV);   // its own run, after this one
            pb.redirectErrorStream(true);
            Process p = pb.start();
            // only sh's exit, never its output: the unit's mksh gives a background job copies of
            // the shell's fds 1 and 2, so reading to the end would wait for the whole search
            p.waitFor();
            p.getInputStream().close();
            p.getOutputStream().close();
            e.out.add("sites  the rest resolve in the background (engine sites, " + new File(e.data, "sites.log").getPath() + ")");
        } catch (Exception x) {
            e.out.add("sites  can't start engine sites: " + x + "; the next start resolves them");
        }
    }

    /** true when a state publish left the recipe for engine sites (no kept result, and a whole-library search) */
    static boolean resolveOne(Engine e, File modDir, String name, List<Job> jobs, SiteFind.Found found, Set<String> keep) {
        String mod = modDir.getName();
        try {
            File rf = new File(modDir, name);
            if (new File(name).isAbsolute() || !rf.getCanonicalPath().startsWith(modDir.getCanonicalPath() + File.separator) || !rf.isFile()) {
                e.out.add("sites  " + mod + ": " + name + " isn't a file in the mod");
                return false;
            }
            String text = Engine.read(rf), path = fileOf(text);
            if (path == null || !path.startsWith("/system/")) {
                e.out.add("sites  " + mod + ": " + name + " has no file /system/... line");
                return false;
            }
            File lib = new File(e.root + path);
            if (!lib.isFile()) {
                e.out.add("sites  " + mod + ": " + name + ": no " + path + " on this unit");
                return false;
            }
            String libMd5 = found.md5(e, lib);
            File b = base(e.data, mod, name, text, libMd5);
            File ok = new File(b.getPath() + ".recipe"), no = new File(b.getPath() + ".why");
            keep.add(ok.getName());
            keep.add(no.getName());
            if (ok.isFile() || no.isFile()) {
                e.out.add("sites  " + mod + ": " + name + " on " + path + " (" + libMd5.substring(0, 8) + "): " + (ok.isFile() ? "resolved" : "doesn't fit") + " (kept)");
                return false;
            }
            if (!SiteFind.bounded(text)) {
                if (jobs != null) {
                    jobs.add(new Job(modDir, name, text, lib, path, libMd5));
                    return false;
                }
                e.out.add("sites  " + mod + ": " + name + " on " + path + " (" + libMd5.substring(0, 8) + "): searched for in the background");
                return true;
            }
            store(e, modDir, name, text, path, libMd5, SiteFind.resolve(text, SiteFind.bytes(lib), found));
        } catch (Exception x) {
            e.out.add("sites  " + mod + ": " + name + ": " + x);
        }
        return false;
    }

    /** a result, whole or not at all (Engine.write renames it into place): the apps read it without a lock */
    static void store(Engine e, File modDir, String name, String text, String path, String libMd5, SiteFind.Resolved r) throws java.io.IOException {
        String b = base(e.data, modDir.getName(), name, text, libMd5).getPath();
        Engine.write(new File(b + (r.recipe != null ? ".recipe" : ".why")), r.recipe != null ? r.recipe : r.why + "\n");
        e.out.add("sites  " + modDir.getName() + ": " + name + " on " + path + " (" + libMd5.substring(0, 8) + "): "
                + (r.recipe != null ? "resolved (" + where(r.sites) + ")" : "doesn't fit: " + r.why));
    }

    static String where(Map<String, Integer> sites) {
        StringBuilder s = new StringBuilder();
        for (Map.Entry<String, Integer> e : sites.entrySet()) s.append(s.length() == 0 ? "" : ", ").append(e.getKey()).append(" at 0x").append(Integer.toHexString(e.getValue()));
        return s.toString();
    }

    /** the apps read the results: the folders traversable and listable, the files readable */
    static void readable(File d) {
        d.setReadable(true, false);
        d.setExecutable(true, false);
        File[] fs = d.listFiles();
        if (fs == null) return;
        for (File f : fs) {
            if (f.isDirectory()) readable(f);
            else f.setReadable(true, false);
        }
    }
}
