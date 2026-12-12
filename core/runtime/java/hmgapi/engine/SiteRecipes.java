// SPDX-FileCopyrightText: 2026 AwsomeFox <https://github.com/AwsomeFox>
// SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
// SPDX-License-Identifier: AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception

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
 * little; for any other it starts engine sites detached, so it never waits on a search:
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

    /** engine sites: every enabled mod's relocatable recipes, resolved for this unit's libraries (kept results are reused) */
    static int run(Engine e) {
        run(e, true);
        return 0;
    }

    /**
     * all: resolve every recipe (engine sites). Else (a state publish) only the kept and the
     * bounded ones; true when one is left for a detached engine sites.
     */
    @SuppressWarnings("unchecked")
    static boolean run(Engine e, boolean all) {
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
                    for (Object f : (List<Object>) lib.getValue()) left |= resolveOne(e, d, String.valueOf(f), all, keep);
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

    /** engine sites, detached: it takes the engine lock once this run lets it go */
    static void later(Engine e) {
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

    /** true when the recipe was left for engine sites (not all, and a whole-library search) */
    static boolean resolveOne(Engine e, File modDir, String name, boolean all, Set<String> keep) {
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
            String libMd5 = CarMap.md5(lib);
            File b = base(e.data, mod, name, text, libMd5);
            File ok = new File(b.getPath() + ".recipe"), no = new File(b.getPath() + ".why");
            keep.add(ok.getName());
            keep.add(no.getName());
            if (ok.isFile() || no.isFile()) {
                e.out.add("sites  " + mod + ": " + name + " on " + path + " (" + libMd5.substring(0, 8) + "): " + (ok.isFile() ? "resolved" : "doesn't fit") + " (kept)");
                return false;
            }
            if (!all && !SiteFind.bounded(text)) {
                e.out.add("sites  " + mod + ": " + name + " on " + path + " (" + libMd5.substring(0, 8) + "): searched for in the background");
                return true;
            }
            b.getParentFile().mkdirs();
            SiteFind.Resolved r = SiteFind.resolve(text, SiteFind.bytes(lib));
            Engine.write(r.recipe != null ? ok : no, r.recipe != null ? r.recipe : r.why + "\n");
            e.out.add("sites  " + mod + ": " + name + " on " + path + " (" + libMd5.substring(0, 8) + "): "
                    + (r.recipe != null ? "resolved (" + where(r.sites) + ")" : "doesn't fit: " + r.why));
        } catch (Exception x) {
            e.out.add("sites  " + mod + ": " + name + ": " + x);
        }
        return false;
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
