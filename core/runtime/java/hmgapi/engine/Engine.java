package hmgapi.engine;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;

/**
 * HMG-API's patch engine: changes files (and Android settings) for the enabled
 * mods, always rebuilt from the stock originals, as one transaction.
 *
 *   engine plan                what would change, conflicts, restarts (writes nothing)
 *   engine apply [--trial]     build and install; --trial: undone at the next start unless kept
 *                              (a change to /system only starts in P: ParkGate; --gear-unknown-ok
 *                              when the car gives no gear reading; never while an HMG-API install
 *                              or uninstall runs: InstallLock); --own: HMG-API's own change set
 *                              only, the mods' changes left for the next apply (an update's install)
 *   engine keep                keep a trial apply
 *   engine restore             every file and setting HMG-API changed back to stock
 *   engine status              files HMG-API owns: stock, mods, expected and live md5
 *   engine recover             at start (hmgapid): roll back an unfinished or trial apply, start the apps it held
 *   engine release-held        at start, once Android is up: start apps an apply left stopped (state/held.txt)
 *
 * Mods: /data/hmgapi/mods/<id>/patches.json (see the wiki's patch engine page).
 * The goal: mods work side by side and never overwrite each other. HMG-API
 * provides hooks and extension points so a mod rarely needs to change a file;
 * where one does, the engine merges changes to the same file (keys, lines,
 * non-overlapping recipes) or refuses with the reason, and a mod that replaces
 * a whole file (delta, app, add over a stock file) owns it, so no other mod can
 * change it: the plan says so. A missing hook can be added to HMG-API (PR).
 *
 * Change types: add, props, lines, recipe, delta, app, setting, prop, bind.
 * bind: {"src": "/system/bin/x", "target": "/sbin/x", "service": "x"}: hmgapid
 * bind-mounts src over target and restarts the init service, checks it runs
 * src, else puts stock back (nothing on disk changes; a restart clears it).
 *
 * Safety (the unit must always boot): /system/build.prop only takes "props"
 * changes, never to ro.*, dalvik.* or persist.sys.dalvik.* keys (CRITICAL_PROPS),
 * and every edit must keep every other line; boot-critical files (see critical(), and
 * BootLibs: only patches made for the exact stock file, with a warning) are refused
 * unless hmgapi.json overrides.allow_critical lists the path
 * ("/system/build.prop:<key>" for a key, "prop:<key>" for a live property); files
 * HMG-API's installer owns are always refused. Live properties ("prop") are
 * persist.* only (not persist.sys.dalvik.*: the runtime switch): they live in
 * /data/property, and removing that file undoes them. A prop's "value" "" means
 * unset. "mirror": a live (non-persist) property set to the same value, for init
 * triggers such as sys.usb.config; "restart": services restarted after the
 * change (ctl.stop + ctl.start). Both run after the result is printed, since
 * they may cut the adb link that asked (hmgapid lets the engine finish). Neither
 * may restart Android or the unit (afterRefused), and an apply that restarts any
 * other service than adbd starts only in P (restartsNow).
 *
 * Plain Java 7 and java.io only (Android 4.4 has no java.nio.file), so it runs
 * on a desktop JVM for tests: HMGAPI_ROOT puts / under a folder, HMGAPI_HOST=1
 * skips what only the head unit can do (remount, chmod/chown, pm, dexopt,
 * settings), HMGAPI_PRODUCT / HMGAPI_ONEBIN replace getprop, HMGAPI_LPATCH
 * names the lpatch binary.
 */
public final class Engine {
    /** the engine's commands for its usage line, one per line: a new command is a line of its own */
    static final String[] USAGE = {
        "plan",
        "apply [--trial] [--own] [--gear-unknown-ok]",
        "keep",
        "restore",
        "status",
        "recover",
        "release-held",
        "firmware-reset",
        "install <zip|dir>",
        "remove <id>",
        "safe [on | off]",
        "nemesis-sync",
        "map",
        "map-car [--local [--if-needed] | --write | --forget]",
        "verify-map",
        "report [--usb]",
        "rescue-stick",
        "install-check [--usb]",
        "boot-guard [reset]",
        "usb-port [reset]",
        "usb-scan",
        "update-hmgapi <zip>",
        "uninstall-hmgapi [--purge [--keep-nothing]] [--gear-unknown-ok]",
        "publish-state",
        "apps",
        "sites",
        "audio-effects [on|off]",
        "settings-store <id> [<file> [<profile>]]",
        "profile <0|1|2|none|guest-off|guest-to-1>",
        "setting <list [<id>] [--json], get <id> <key>, set <id> <key> <value>, reset <id> <key>>",
        "settings-upgrade <mod folder> [--write]",
        "settings-check <mod folder>",
        "settings-doc",
    };

    static String usage() {
        StringBuilder b = new StringBuilder("usage: engine");
        for (int i = 0; i < USAGE.length; i++) b.append(i == 0 ? " " : " | ").append(USAGE[i]);
        return b.toString();
    }

    public static final String HMGAPI_VERSION = "2.0.0-beta.2";
    /**
     * The release a pre-release leads to (1.1.0 for 1.1.0-rc.1): what a mod's "hmgapi"
     * range of final versions is checked against (Version.meetsHmgapi). Updates compare
     * the full version: 1.1.0 is newer than 1.1.0-rc.1.
     */
    public static final String HMGAPI_API = HMGAPI_VERSION.replaceFirst("-.*$", "");
    final String root = env("HMGAPI_ROOT", "");
    final boolean host = "1".equals(env("HMGAPI_HOST", ""));
    boolean planOnly;   // engine plan: says what an apply would do, writes nothing (AudioEffects.tryLoad)
    boolean ownOnly;    // apply --own: HMG-API's own change set only (Plan.own)
    boolean effectsInPlaceOnly;   // AudioEffects.takeOut: a mod's effects only with its libraries on the unit
    boolean gearUnknownOk;   // --gear-unknown-ok: the owner's go-ahead when the car gives no gear reading (ParkGate)
    final String lpatch = env("HMGAPI_LPATCH", "/system/bin/lpatch");
    /** How the enabled mods' hooks fit together (the same rules the zygote's loader uses). */
    HookPlan hookPlan() {
        Map<String, Map<String, Object>> enabled = HookPlan.enabled(new File(data, "mods"));   // as the mod loader reads them
        return hookPlan(enabled, CarMap.load(root, facts, hmgapi));
    }

    /** the plan for these mods on this car's map (HookCheck: with a mod that isn't installed yet) */
    HookPlan hookPlan(Map<String, Map<String, Object>> enabled, CarMap map) {
        if (host && "1".equals(env("HMGAPI_TEST_ANY_CAR", ""))) return HookPlan.of(enabled, null);   // desktop tests: no map
        if (!map.runnable) return HookPlan.of(enabled, java.util.Collections.<String>emptySet(), offMissing(map));
        return HookPlan.of(enabled, map.points.keySet(), map.missing, map.localOnly(), map.allow);
    }

    /** hooks off on this car: every catalogue point counts as missing, with the map's reason */
    Map<String, String> offMissing(CarMap map) {
        Map<String, String> m = new java.util.TreeMap<String, String>();
        try {
            for (String id : read(new File(root + "/data/hmgapi/maps/points.txt")).split("\n")) {
                if (!id.trim().isEmpty()) m.put(id.trim(), "hooks are off: " + map.reason);
            }
        } catch (Exception ignored) {
            // no catalogue list: mods' points read as unknown
        }
        return m;
    }

    /** whole-file replacements: the mod owns the file, other mods can't change it */
    static final String[] FILE_TYPES = { "delta", "app" };

    /** The whole-file change types a patches.json uses ("delta, app"), or null if none. */
    @SuppressWarnings("unchecked")
    static String fileChanges(Map<String, Object> patches) {
        Object list = patches == null ? null : patches.get("changes");
        if (!(list instanceof List)) return null;
        Set<String> used = new LinkedHashSet<String>();
        for (Object o : (List<Object>) list) {
            Object t = o instanceof Map ? ((Map<String, Object>) o).get("type") : null;
            for (String f : FILE_TYPES) if (f.equals(t)) used.add(f);
        }
        if (used.isEmpty()) return null;
        StringBuilder b = new StringBuilder();
        for (String u : used) b.append(b.length() == 0 ? "" : ", ").append(u);
        return b.toString();
    }

    static String ownsWhy(String types) {
        return "replaces whole files (" + types + "), so no other mod can change those files."
                + " A hook in HMG-API lets mods share them (a missing hook can be added to HMG-API by pull request)";
    }
    final File data = new File(root + "/data/hmgapi");
    final File stockDir = new File(data, "stock");
    final File stateDir = new File(data, "state");
    final File stageDir = new File(data, "stage");
    final File prevDir = new File(stateDir, "prev");
    final File stateFile = new File(stateDir, "files.json");
    final File journalFile = new File(stateDir, "journal.json");

    final List<String> out = new ArrayList<String>();
    final Problems problems = new Problems();   // stop the apply

    /**
     * The problems that stop an apply, each with what it's about ("mod <id>", "path <file>",
     * "setting <key>": the context it was found in, Problems.ctx, or the keys given), so apply
     * --own keeps the ones about HMG-API's own change set without reading their text (Plan.own).
     * One found with no context has no keys: it counts as HMG-API's own.
     */
    static final class Problems extends ArrayList<String> {
        String ctx;
        final Map<String, Set<String>> keys = new java.util.HashMap<String, Set<String>>();

        @Override
        public boolean add(String text) {
            return ctx == null ? super.add(text) : add(text, ctx);
        }

        boolean add(String text, String... about) {
            Set<String> k = keys.get(text);
            if (k == null) keys.put(text, k = new LinkedHashSet<String>());
            k.addAll(java.util.Arrays.asList(about));
            return super.add(text);
        }

        /** the problems about this (apply --own: a file it builds again) */
        void drop(String about) {
            for (java.util.Iterator<String> it = iterator(); it.hasNext(); ) if (about(it.next()).contains(about)) it.remove();
        }

        /** whether any problem is about this */
        boolean has(String about) {
            for (String x : this) if (about(x).contains(about)) return true;
            return false;
        }

        /** what this problem is about; empty when it was found with no context */
        Set<String> about(String text) {
            Set<String> k = keys.get(text);
            return k == null ? Collections.<String>emptySet() : k;
        }
    }
    /** mods installed anyway (overrides.ignore_system) whose patches.json has no set for this unit */
    final Set<String> noSet = new LinkedHashSet<String>();
    String product, onebin;
    Map<String, Object> hmgapi = new LinkedHashMap<String, Object>();
    SystemCheck.Facts facts;

    /**
     * One engine run at a time: two at once (the app's status plan and its plan after an
     * install, a background publish-state, a USB scan) wrote the same files and wiped each
     * other's stage/ (rc.5: a mod's .features file "rename ... .tmp" failed). A run waits for
     * state/engine.lock (HMGAPI_LOCK_WAIT seconds, 15 minutes: an apply's length), then gives
     * up saying who holds it. The engine's own child processes (the installer's engine
     * firmware-reset, NEMESIS scripts) run inside the holder's run: HMGAPI_ENGINE_LOCKED=1
     * passes them through. status and map only read, for the app's screens: never wait.
     * usb-port neither: it reads, or puts back one property no mod holds.
     * problem neither: it only reads, and writes its own file in public/reports and its stop
     * flag; a recording lasts up to 30 minutes and its "problem stop" must get through.
     * sites takes it only to see what's needed and to store what it found, never while it
     * searches (minutes): SiteRecipes.run.
     */
    static final String LOCKED_ENV = "HMGAPI_ENGINE_LOCKED";
    static volatile boolean locked;
    static java.io.RandomAccessFile lockFile;   // held open (the lock goes with the process)

    /** this run holds state/settings.lock (settings-store, profile, setting): LiveState.publish doesn't take it again */
    boolean settingsLocked;

    boolean lock(String cmd) throws IOException, InterruptedException {
        if ("status".equals(cmd) || "map".equals(cmd) || "problem".equals(cmd) || "boot-guard".equals(cmd) || "usb-port".equals(cmd) || "1".equals(env(LOCKED_ENV, null))) return true;
        // the catalogue's reads (and refreshes: written whole, each in its own temporary folder) don't wait for an apply
        if ("catalog".equals(cmd) || "updates".equals(cmd) || "catalog-plan".equals(cmd)) return true;
        // the app's Uninstall button waits on its progress screen: with an apply or an install
        // running, it says so at once (busy, exit 4) instead of sitting on "Starting…" for 15 minutes
        if ("uninstall-hmgapi".equals(cmd)) return lock(cmd, Long.parseLong(env("HMGAPI_LOCK_WAIT", "5")));
        // settings and the driver profile touch only settings and state files: never behind an apply
        if (quick(cmd)) return lock(cmd, Long.parseLong(env("HMGAPI_LOCK_WAIT", "30")));
        return lock(cmd, Long.parseLong(env("HMGAPI_LOCK_WAIT", "900")));
    }

    /** settings-store, profile, setting: state/settings.lock, not the engine's */
    static boolean quick(String cmd) {
        return "settings-store".equals(cmd) || "profile".equals(cmd) || "setting".equals(cmd);
    }

    /** the lock, waiting at most waitSeconds (0: only if it's free now) */
    boolean lock(String cmd, long waitSeconds) throws IOException, InterruptedException {
        if (locked || "1".equals(env(LOCKED_ENV, null))) return true;
        boolean quick = quick(cmd);
        File f = new File(stateDir, quick ? "settings.lock" : "engine.lock");
        java.io.RandomAccessFile raf = new java.io.RandomAccessFile(f, "rw");
        long wait = waitSeconds * 1000000000L, start = System.nanoTime();
        while (true) {
            java.nio.channels.FileLock l;
            try {
                l = raf.getChannel().tryLock();
            } catch (IOException e) {
                l = null;
            }
            if (l != null) {
                raf.setLength(0);
                raf.write((cmd + " " + pid() + "\n").getBytes("UTF-8"));
                lockFile = raf;
                locked = true;
                settingsLocked = quick;
                return true;
            }
            if (System.nanoTime() - start >= wait) {
                byte[] b = new byte[200];
                raf.seek(0);
                int n = Math.max(0, raf.read(b));
                raf.close();
                String who = new String(b, 0, n, "UTF-8").trim();
                out.add("busy: another engine run" + (who.isEmpty() ? "" : " (" + who + ")") + " hasn't finished; try again when it has");
                return false;
            }
            Thread.sleep(200);
        }
    }

    static String pid() {
        try {
            return new File("/proc/self").getCanonicalFile().getName();
        } catch (IOException e) {
            return "?";
        }
    }

    /** lets go of the lock before this run ends (SelfUninstall: its script runs engine commands of its own) */
    static void unlock() {
        java.io.RandomAccessFile f = lockFile;
        lockFile = null;
        locked = false;
        if (f != null) {
            try {
                f.close();   // the lock goes with the file
            } catch (IOException e) {
                // closed already
            }
        }
    }

    /** lets go of the lock in a run that goes on without it (SiteRecipes): nobody is told it still has it */
    static void release() {
        try {
            if (lockFile != null) lockFile.setLength(0);
        } catch (IOException e) {
            // the name stays: at worst another start's boot.sh waits for this run to end
        }
        unlock();
    }

    /** a child process of a locked run: it runs inside this run's lock */
    static ProcessBuilder child(ProcessBuilder pb) {
        if (locked) pb.environment().put(LOCKED_ENV, "1");
        return pb;
    }

    static String env(String k, String d) {
        String v = System.getenv(k);
        return v == null ? d : v;
    }

    public static void main(String[] args) {
        roomToWork();
        Engine e = new Engine();
        int rc;
        try {
            rc = e.run(args);
        } catch (Throwable t) {
            e.out.add("engine error: " + t);
            e.failedAt(t, args);
            rc = 1;
            // HMG-API's log: where, not the message (it may hold a value the command was given)
            StackTraceElement at = null;   // HMG-API's own frame nearest the error, else the first
            for (StackTraceElement f : t.getStackTrace()) {
                if (at == null) at = f;
                if (f.getClassName().startsWith("hmgapi.")) {
                    at = f;
                    break;
                }
            }
            EngineLog.e("engine " + opName(args) + ": " + t.getClass().getName() + (t instanceof IOException ? EngineLog.message(t) : "")
                    + (at != null ? " at " + at : "") + " (the whole trace: state/engine-error.txt)");
        }
        // the code only: the output may hold setting values, Wi-Fi names. plan's 3 (a mod has a problem) is
        // its answer, asked at every refresh while the problem lasts: info, so it doesn't push real warnings
        // out of the Car Report's last 60
        if (rc == 3 && "plan".equals(opName(args))) EngineLog.i("engine plan -> 3 (a problem in the plan)");
        else if (rc != 0) EngineLog.w("engine " + opName(args) + " -> " + rc);
        else {
            String did = e.did != null ? e.did : didLine(args);
            if (did != null && !did.isEmpty()) {
                if (e.didFail) EngineLog.w(did);
                else EngineLog.i(did);
            }
        }
        if (!e.mirrors.isEmpty() || !e.restarts.isEmpty()) e.out.add("then    " + e.describeAfter());
        if (e.bindsChanged) e.out.add("then    binds (service restarts; adb may drop for a few seconds)");
        for (String l : e.out) System.out.println(l);
        System.out.flush();
        try {
            e.runAfter();
        } catch (Throwable t) {
            System.err.println("after: " + t);
            EngineLog.w("engine " + opName(args) + ": the steps after it (properties, service restarts): " + t.getClass().getName());
        }
        System.exit(rc);
    }

    /** what an apply, restore or recover did, for HMG-API's log (main); "": nothing to say */
    String did;
    /** ... and some of it didn't work: a warning */
    boolean didFail;

    /**
     * The commands that change something, for HMG-API's log once they've gone through, so the Logs
     * tab says what HMG-API did and not only what went wrong: the op and the words that are a mod
     * id or a switch (on, off, reset), never a path, a value or anything else it was given. An
     * apply, restore, install, remove, setting or safe mode says more itself (did, EngineLog).
     */
    static final java.util.Set<String> DONE_OPS = new java.util.HashSet<String>(java.util.Arrays.asList(
            "keep", "firmware-reset", "release-held", "catalog-install", "update", "update-hmgapi",
            "update-source", "uninstall-hmgapi", "audio-effects", "usb-port", "boot-guard", "settings-store", "probe"));
    /** the ones that only show something when they're given no word */
    static final java.util.Set<String> STATUS_BARE = new java.util.HashSet<String>(java.util.Arrays.asList(
            "audio-effects", "usb-port", "boot-guard"));

    static String didLine(String[] args) {
        String op = opName(args);
        if (!DONE_OPS.contains(op) || (STATUS_BARE.contains(op) && (args.length < 2 || "status".equals(args[1])))) return null;
        if ("settings-store".equals(op)) return args.length > 1 && args[1].matches("[a-z0-9][a-z0-9-]{0,63}") ? "settings saved: " + args[1] : null;
        StringBuilder b = new StringBuilder("engine ").append(op);
        for (int i = 1; i < args.length && i < 12; i++) {
            if (args[i].matches("[a-z0-9][a-z0-9-]{0,63}")) b.append(' ').append(args[i]);
        }
        return b.append(": done").toString();
    }

    /** the op's name for HMG-API's log, never its arguments */
    static String opName(String[] args) {
        String op = args.length > 0 ? args[0] : "status";
        return op.matches("[a-z][a-z-]{0,31}") ? op : "?";
    }

    /**
     * The whole heap Dalvik allows (dalvik.vm.heapsize), not its growth limit: the engine is
     * a command-line app_process, which gets the growth limit apps do (128 MB of 256 on the
     * TCC897x builds: the K5's Car Report ran out of memory there). Off the unit there's no
     * VMRuntime: nothing to do.
     */
    static void roomToWork() {
        try {
            Class<?> c = Class.forName("dalvik.system.VMRuntime");
            Object rt = c.getMethod("getRuntime").invoke(null);
            c.getMethod("clearGrowthLimit").invoke(rt);
        } catch (Throwable ignored) {
            // not Dalvik, or no such method: the growth limit stays
        }
    }

    static final int ERROR_FRAMES = 8;

    /**
     * Where an engine error happened: its first frames in the output (the app shows it, so a
     * photo of the screen says where), and the whole trace in state/engine-error.txt (the
     * next Car Report's errors). Best effort: after an OutOfMemoryError this may fail too.
     */
    void failedAt(Throwable t, String[] args) {
        try {
            StackTraceElement[] st = t.getStackTrace();
            for (int i = 0; i < st.length && i < ERROR_FRAMES; i++) out.add("  at " + st[i]);
            if (st.length > ERROR_FRAMES) out.add("  ... " + (st.length - ERROR_FRAMES) + " more");
            for (Throwable c = t.getCause(); c != null && c != c.getCause(); c = c.getCause()) {
                out.add("  caused by " + c);
                if (c.getStackTrace().length > 0) out.add("    at " + c.getStackTrace()[0]);
            }
        } catch (Throwable ignored) {
            // no room even for that: the first line is out already
        }
        try {
            if (!data.isDirectory()) return;
            java.io.StringWriter w = new java.io.StringWriter();
            w.write("engine " + (args.length > 0 ? args[0] : "") + " at " + new java.util.Date() + "\n");
            t.printStackTrace(new java.io.PrintWriter(w, true));
            write(errorFile, w.toString());
        } catch (Throwable ignored) {
            // the output has the frames
        }
    }

    final File errorFile = new File(stateDir, "engine-error.txt");

    /** Live properties and service restarts, run after the result is printed. */
    final Map<String, String> mirrors = new LinkedHashMap<String, String>();
    final Set<String> restarts = new LinkedHashSet<String>();

    void after(Map<String, Object> s, String value) {
        // refused at the plan; still here from a record or journal an older engine wrote
        String why = afterRefused(s);
        if (why != null) {
            out.add("note     left out: " + why + "; the change is used from the next restart of the head unit");
            return;
        }
        Object m = s.get("mirror");
        if (m != null) mirrors.put(String.valueOf(m), value);
        restarts.addAll(services(s.get("restart")));
    }

    /**
     * after() for what recover puts back, which runs by itself at boot, in any gear: another service
     * than adbd restarts only in P here too, else it takes the old value at the next restart.
     */
    void afterRecover(Map<String, Object> s, String value) {
        List<String> l = services(s.get("restart"));
        boolean adbd = l.remove("adbd");
        if (!l.isEmpty() && afterRefused(s) == null && ParkGate.read(this) != 1) {
            out.add("note     " + l + " not restarted: the car doesn't read as in P; the change is used from the next restart of the head unit");
            s = new LinkedHashMap<String, Object>(s);
            s.put("restart", adbd ? "adbd" : null);
        }
        after(s, value);
    }

    /** a change's "restart": one service or a list */
    @SuppressWarnings("unchecked")
    static List<String> services(Object restart) {
        List<String> l = new ArrayList<String>();
        if (restart instanceof List) for (Object x : (List<Object>) restart) l.add(String.valueOf(x));
        else if (restart != null) l.add(String.valueOf(restart));
        return l;
    }

    /**
     * Init services that take Android down with them (servicemanager and surfaceflinger restart the
     * zygote) or that init restarts the unit for (ueventd, healthd: "critical"). A restart of the unit
     * takes the reverse camera's picture away for about a minute, so it's the owner's step, in P.
     */
    static final Set<String> CORE_SERVICES = new LinkedHashSet<String>(java.util.Arrays.asList(
            "zygote", "surfaceflinger", "servicemanager", "ueventd", "healthd"));

    /**
     * Services Android can't go on without (CRITICAL says why): a setting's restart of one waits for P,
     * but a bind restarts its service at every start, in whatever gear.
     */
    static final Set<String> NEEDED_SERVICES = new LinkedHashSet<String>(java.util.Arrays.asList(
            "media", "netd", "vold", "installd"));

    /** why a change's "restart" or "mirror" can't be done, or null: it would restart Android or the unit, or start and stop services past "restart" */
    static String afterRefused(Map<String, Object> c) {
        for (String svc : services(c.get("restart"))) {
            if (CORE_SERVICES.contains(svc)) return "\"restart\" of " + svc + " restarts Android";
        }
        String m = c.get("mirror") == null ? "" : String.valueOf(c.get("mirror"));
        if ("sys.powerctl".equals(m)) return "\"mirror\" to " + m + " restarts the head unit or turns it off";
        if (m.startsWith("ctl.") || "vold.decrypt".equals(m)) return "\"mirror\" to " + m + " starts and stops services";
        return null;
    }

    /**
     * The services this apply restarts right away, for ParkGate: the changed settings' and binds', but
     * adbd's (the adb mods' own: only the adb link drops).
     */
    @SuppressWarnings("unchecked")
    Set<String> restartsNow(Plan p) throws Exception {
        Set<String> now = new LinkedHashSet<String>();
        Map<String, Object> st = (Map<String, Object>) p.state.get("settings");
        for (Map.Entry<String, Object[]> e : p.settings.entrySet()) {
            List<String> l = services(((Map<String, Object>) e.getValue()[2]).get("restart"));
            if (l.isEmpty()) continue;
            Map<String, Object> s = (Map<String, Object>) st.get(e.getKey());
            Object was = s != null ? s.get("value") : settingGet(e.getKey());
            if (!e.getValue()[0].equals(was == null ? "" : String.valueOf(was))) now.addAll(l);
        }
        for (String k : p.settingsRestore) {
            Map<String, Object> s = (Map<String, Object>) st.get(k);
            String back = s.get("stock") == null ? "" : String.valueOf(s.get("stock"));
            if (!back.equals(String.valueOf(s.get("value"))) && afterRefused(s) == null) now.addAll(services(s.get("restart")));
        }
        if (!p.keepBinds) {
            Set<String> had = new LinkedHashSet<String>(java.util.Arrays.asList(currentBinds().split("\n")));
            had.remove("");
            for (String b : p.binds.keySet()) if (!had.remove(b)) now.add(b.split(" ")[2]);
            for (String b : had) if (b.split(" ").length > 2) now.add(b.split(" ")[2]);   // no longer wanted: stock's back
        }
        now.remove("adbd");
        return now;
    }

    String describeAfter() {
        StringBuilder b = new StringBuilder();
        for (Map.Entry<String, String> m : mirrors.entrySet()) b.append(m.getKey()).append(" = ").append(m.getValue()).append("; ");
        for (String r : restarts) b.append("restart ").append(r).append("; ");
        return b.toString().replaceAll("; $", "");
    }

    void runAfter() throws Exception {
        if (bindsChanged) {
            if (host) hostAction("binds");
            else {
                Run r = exec(env("HMGAPI_HMGAPID", "/system/bin/hmgapid"), "binds");
                System.out.println(r.text.trim());
            }
        }
        for (Map.Entry<String, String> m : mirrors.entrySet()) {
            if (!m.getKey().matches("[a-z][A-Za-z0-9._-]*") || m.getKey().startsWith("ro.")) continue;
            if (host) hostAction("live/" + m.getKey() + "=" + m.getValue());
            else exec("/system/bin/setprop", m.getKey(), m.getValue());
        }
        for (String svc : restarts) {
            if (!svc.matches("[a-z][a-z0-9_]*")) continue;
            if (host) {
                hostAction("restart " + svc);
                continue;
            }
            exec("/system/bin/setprop", "ctl.stop", svc);
            Thread.sleep(1000);
            exec("/system/bin/setprop", "ctl.start", svc);
        }
    }

    boolean bindsChanged;

    static String bindsText(Map<String, String> binds) {
        StringBuilder b = new StringBuilder();
        for (String k : binds.keySet()) b.append(k).append('\n');
        return b.toString();
    }

    String currentBinds() {
        try {
            File f = new File(stateDir, "binds.txt");
            return f.isFile() ? read(f) : "";
        } catch (IOException e) {
            return "";
        }
    }

    /** null if this bind may be done, else why not. */
    String bindRefused(String src, String target, String svc) {
        if (!src.matches("/data/hmgapi/mods/[a-z0-9][a-z0-9-]*/[A-Za-z0-9._/-]+") || src.contains("..")) {
            return "src must be a file in the mod's own folder";
        }
        if (!target.matches("/(sbin|system/bin)/[A-Za-z0-9._-]+")) return "target must be in /sbin or /system/bin";
        if (!svc.matches("[a-z0-9_]+")) return "service must be an init service name";
        if (CORE_SERVICES.contains(svc)) return "restarting " + svc + " restarts Android";
        for (String x : HMGAPI_OWNED) if (x.equals(target) || x.equals(src)) return target + " belongs to HMG-API's own install";
        if (critical(target) && !allowedCritical(target)) {
            return "the unit needs " + target + " to boot (hmgapi.json overrides.allow_critical lists it to allow, at your own risk)";
        }
        if (NEEDED_SERVICES.contains(svc) && !allowedCritical(target)) {
            return "restarting " + svc + " at every start can hang Android (hmgapi.json overrides.allow_critical lists " + target + " to allow, at your own risk)";
        }
        if ("/sbin/ueventd".equals(target) || "/sbin/healthd".equals(target) || target.equals("/init")) return target + " can't be swapped";
        return null;
    }

    void hostAction(String line) throws IOException {
        File f = new File(root + "/actions.log");
        String old = f.isFile() ? read(f) : "";
        write(f, old + line + "\n");
    }

    int run(String[] args) throws Exception {
        String cmd = args.length > 0 ? args[0] : "status";
        boolean trial = false, force = false;
        for (int i = 1; i < args.length; i++) {
            if ("--trial".equals(args[i])) trial = true;
            else if ("--force".equals(args[i])) force = true;
            else if (ParkGate.OVERRIDE.equals(args[i])) gearUnknownOk = true;
        }
        if ("settings-upgrade".equals(cmd)) return Settings.upgrade(this, args);   // the author's mod folder, not the unit's
        if ("settings-doc".equals(cmd)) return SettingCommand.doc(this);
        if ("settings-check".equals(cmd)) return Settings.checkCommand(this, args);
        stateDir.mkdirs();
        if ("sites".equals(cmd)) return SiteRecipes.run(this);   // takes the lock itself, in between
        boolean safeCmd = "safe".equals(cmd);   // never waits for another run (an apply can take minutes): Safe.run
        if (!safeCmd && !lock(cmd)) return 4;
        File lj = new File(data, "settings/hmgapi.json");
        if (lj.isFile()) hmgapi = Json.object(read(lj));
        product = env("HMGAPI_PRODUCT", null);
        if (product == null) product = getprop("ro.build.product");
        onebin = env("HMGAPI_ONEBIN", null);
        if (onebin == null) onebin = getprop("ro.mobis.onebindir");
        facts = new SystemCheck.Facts(root, (Map<String, Object>) hmgapi.get("car"));
        facts.basePowersWifi = BaseState.powersWifi(this);
        if (safeCmd) return Safe.run(this, args);
        if (locked && !settingsLocked && !Undo.settle(this)) return 4;

        if ("status".equals(cmd)) return status();
        if ("verify-map".equals(cmd)) return MapCheck.run(this);
        if ("install-check".equals(cmd)) return MapCheck.afterInstall(this, args.length > 1 && "--usb".equals(args[1]));
        if ("map-car".equals(cmd)) return MapProbe.run(this, args);
        if ("audio-effects".equals(cmd)) return AudioEffects.command(this, args);
        if ("report".equals(cmd)) return Report.run(this, args.length > 1 && "--usb".equals(args[1]));
        if ("rescue-stick".equals(cmd)) return RescueStick.run(this);
        if ("report-options".equals(cmd) && args.length > 1) return Report.fillOptions(this, args[1]);
        if ("problem".equals(cmd)) return ProblemLog.run(this, args);
        if ("boot-guard".equals(cmd)) return BootGuard.run(this, args);
        if ("usb-port".equals(cmd)) return UsbPort.run(this, args);
        if ("usb-scan".equals(cmd)) return UsbUpdates.scan(this);
        if ("catalog".equals(cmd) || "catalog-plan".equals(cmd) || "catalog-install".equals(cmd) || "updates".equals(cmd)
                || "update".equals(cmd) || "update-check".equals(cmd) || "update-source".equals(cmd)) return Catalog.run(this, args);
        if ("publish-state".equals(cmd)) return LiveState.publish(this);
        if ("settings-store".equals(cmd)) {   // hmgapid setting-set, for a mod with per-profile settings
            if (args.length < 2 || args.length > 4 || (args.length == 4 && !args[3].matches("-?[0-2]")))
                { out.add("usage: settings-store <id> [<file> [<profile -2..2>]]"); return 2; }
            return Profiles.store(this, args[1], args.length >= 3 ? args[2] : null,
                    args.length == 4 ? Integer.valueOf(args[3]) : null);
        }
        if ("setting".equals(cmd)) return SettingCommand.run(this, args);   // hmgapid setting: one setting by key (docs/settings.md)
        if ("profile".equals(cmd)) {   // hmgapid profile-event: what the car just did (hook.ProfileWatch)
            if (args.length != 2) { out.add("usage: engine profile <0|1|2|none|guest-off|guest-to-1>"); return 2; }
            return Profiles.event(this, args[1]);
        }
        if ("apps".equals(cmd)) return ModApps.sync(this);
        if ("probe".equals(cmd)) {   // a mod's install-time probe again (its answer is kept until then)
            if (args.length < 2 || !args[1].matches("[a-z0-9][a-z0-9-]*")) { out.add("usage: probe <mod id>"); return 2; }
            new File(stateDir, "probes/" + args[1] + ".json").delete();
            out.add("probe of " + args[1] + " will run at the next plan");
            return 0;
        }
        if ("update-hmgapi".equals(cmd)) {
            if (args.length < 2) {
                out.add("usage: engine update-hmgapi <zip> [--force] [--gear-unknown-ok]");
                return 2;
            }
            return UsbUpdates.updateHmgApi(this, args[1], force);
        }
        if ("uninstall-hmgapi".equals(cmd)) return SelfUninstall.run(this, args);
        if ("map".equals(cmd)) {
            out.add(CarMap.load(root, facts, hmgapi).describe());
            return 0;
        }
        if ("install".equals(cmd) || "remove".equals(cmd)) {
            if (journalFile.exists() || Catalog.swapFile(this).exists()) {
                out.add("an earlier apply isn't finished or is a trial: run `engine keep` (trial) or `engine recover` first");
                return 1;
            }
            if (args.length < 2) {
                out.add("usage: engine install <zip|dir> [--uuid <uuid>] [--force] [--any-car] | remove <id>");
                return 2;
            }
            // --from-nemesis: NEMESIS's own install or uninstall of the mod's package runs this, so its list
            // is being changed already (NemesisSync would call NEMESIS from inside NEMESIS)
            boolean fromNemesis = java.util.Arrays.asList(args).contains("--from-nemesis");
            int rc;
            if ("remove".equals(cmd)) {
                for (String d : Catalog.dependents(this, args[1])) {
                    out.add("note     " + d + " requires " + args[1] + ": it won't load until " + args[1] + " is installed again");
                }
                rc = Packages.remove(this, args[1]);
            } else if (fromNemesis) {
                // a mod's NEMESIS package (made for HMG-API 1.x) installing it: 2.0 doesn't install through
                // NEMESIS. Its postinstall fails, so NEMESIS doesn't list it; the mod's own zip is inside.
                out.add("HMG-API " + HMGAPI_VERSION + " doesn't install mods through NEMESIS, so nothing was installed. "
                        + "This package carries the mod's own zip (mod/package.zip): put it in HMGAPI/updates on a USB stick "
                        + "and install it from the HMG-API app.");
                return 1;
            } else {
                String uuid = null;
                boolean anyCar = false;
                for (int i = 2; i < args.length; i++) {
                    if ("--uuid".equals(args[i]) && i + 1 < args.length) uuid = args[i + 1];
                    else if ("--any-car".equals(args[i])) anyCar = true;
                }
                rc = Packages.install(this, args[1], uuid, force, anyCar);
            }
            if (rc == 0 && !fromNemesis) NemesisSync.run(this);   // never fails the install or remove
            return rc;
        }
        if ("nemesis-sync".equals(cmd)) return NemesisSync.run(this);
        if ("recover".equals(cmd)) return recover();
        if ("release-held".equals(cmd)) return releaseHeld();
        if ("keep".equals(cmd)) return keep();
        if ("firmware-reset".equals(cmd)) return firmwareReset();
        if ((journalFile.exists() || Catalog.swapFile(this).exists()) && !"keep".equals(cmd)) {
            out.add("an earlier apply isn't finished or is a trial: run `engine keep` (trial) or `engine recover` first");
            return 1;
        }
        boolean restoreAll = restoring = "restore".equals(cmd);
        // mods apply on any car (each mod's "system" says which it supports); without a good
        // hook map, their hooks don't load (the hook plan below says so per mod)
        if (!restoreAll) {
            CarMap map = CarMap.load(root, facts, hmgapi);
            if (!map.runnable) out.add("hooks are off on this car (" + map.reason + "): mods apply without their hooks");
            else if (map.allowWhy != null) out.add("hook point limits unknown (" + map.allowWhy + "): no point is limited to observe or change; reinstall HMG-API to restore them");
            if (Safe.on(data)) out.add("safe mode is on (" + Safe.describe(data) + "): the mods' files change as planned, but none of them runs until it's off");
        }
        if (!restoreAll && !"plan".equals(cmd) && !"apply".equals(cmd)) {
            out.add(usage());
            return 2;
        }
        boolean installer = java.util.Arrays.asList(args).contains("--installer");   // install.sh's, not one the owner asked for
        planOnly = "plan".equals(cmd);
        // after lock(): an apply that waited for an uninstall's restore gets here once that has ended
        int held = "apply".equals(cmd) ? InstallLock.check(this) : 0;
        if (held != 0) return held;
        // --own: HMG-API's own change set only (Plan.own: an update's install); the staged updates stay staged
        boolean own = !restoreAll && java.util.Arrays.asList(args).contains("--own");
        ownOnly = own;
        // updates the automatic check staged (pending/): in place right before an apply plans, never earlier
        List<String> staged = "apply".equals(cmd) && !own ? Catalog.stagedIn(this) : new ArrayList<String>();
        stagedNow = staged;
        if (!planOnly) finishSettings();   // what a cut-off apply left changed goes back first, or it'd be taken for stock
        if (planOnly && !own) Catalog.stagedReport(this);
        Plan p;
        try {
            Undo.takeOver(this);
            endsUndo = !own;   // --own leaves the mods' files as they are, half undone: boot.sh goes on with that undo
            p = plan(restoreAll, force);
        } catch (Exception x) {
            Catalog.stagedBack(this, staged);
            throw x;
        }
        if (own) {
            p.own(problems);
            for (String id : Catalog.stagedIds(this)) p.wait(null, "the update to " + id + " " + Catalog.stagedVersion(this, id), Collections.singleton(id), null);
        }
        p.report(this);
        if (own) {
            out.add("own      HMG-API's own changes only (the base state, home Wi-Fi's client)");
            out.addAll(p.waits);
            String line = pendingLine(p.counted, p.waiting);
            if (line != null) out.add("pending  " + line);
        }
        if (!restoreAll && !own) {
            out.addAll(hookPlan().report());
            if ("plan".equals(cmd)) for (String s : Protected.describe()) out.add("safety   " + s + " (no mod, built in)");
            Set<String> on = new LinkedHashSet<String>();
            Map<String, Map<String, Object>> all = LiveState.mods(this, on);
            out.addAll(ModRuntime.describe(this, all, on));
            out.addAll(HomeWifi.describe(this, all, on));
            adbTcpWarning(all, on);
            UsbPort.warning(this, on);
        }
        if (!problems.isEmpty()) {
            out.add("nothing changed: " + problems.size() + " problem(s)");
            for (String s : problems) out.add("  " + s);
            Catalog.stagedBack(this, staged);
            return 3;
        }
        if ("plan".equals(cmd)) return 0;
        Set<String> now;   // the services it restarts right away, when no file change asks for P already
        try {
            leaveUnreadable(p);
            now = restoreAll || p.filesChange() ? new LinkedHashSet<String>() : restartsNow(p);
        } catch (Exception x) {
            Catalog.stagedBack(this, staged);
            throw x;
        }
        int rc = 0;
        boolean nothing = p.isEmpty();
        String what = restoreAll ? "engine restore" : "engine apply" + (own ? " --own" : "") + (trial ? " --trial" : "");
        if (nothing) {
            out.add("nothing to do");
            did = what + ": nothing to change";
            // the files as they are: their record has the mods and changes that make them now
            if ("apply".equals(cmd) && !restoreAll) {
                Map<String, Object> was = loadState();
                recordSame(p, Collections.<Target>emptySet());
                if (!Json.write(was).equals(Json.write(p.state))) write(stateFile, Json.write(p.state));
            }
            if ("apply".equals(cmd)) Catalog.stagedDone(this, stagedNow);   // the staged updates changed no /system file: they're in for good
            if ("apply".equals(cmd)) LiveState.publish(this);   // a switch with no file change still reaches running apps
        } else {
            // files on /system change (and apps may be held): only in P (ParkGate). The restore (back
            // to stock, uninstall's first half) warns out of P and goes on. Refused: nothing changed,
            // and the staged updates go back to staged
            boolean files = p.filesChange();   // asked before apply: it records what it writes, and then nothing differs
            if (files) {
                int g = restoreAll ? ParkGate.check(this, "the restore", gearUnknownOk, true) : ParkGate.check(this, "the apply", gearUnknownOk);
                if (g != 0) {
                    Catalog.stagedBack(this, stagedNow);
                    return g;
                }
            } else if (!now.isEmpty()) {
                int g = ParkGate.check(this, "this apply, which restarts " + now + ",", gearUnknownOk);
                if (g != 0) {
                    Catalog.stagedBack(this, stagedNow);
                    return g;
                }
            }
            // again: planning can take a minute, and one may have started since
            held = restoreAll ? 0 : InstallLock.check(this);
            if (held != 0) {
                Catalog.stagedBack(this, stagedNow);
                return held;
            }
            // a staged update stays in mods/ only if the apply that takes it goes through: its code loads
            // from there at boot, and must never run on the /system files of the version before it
            try {
                rc = apply(p, trial);
            } catch (Throwable x) {
                Catalog.stagedBack(this, stagedNow);   // what apply didn't already put back (it does, before the held apps start)
                throw x;
            }
            if (rc != 0) Catalog.stagedBack(this, stagedNow);   // refused before any change (room): staged again
            else {
                did = what + ": done" + (files ? ", /system files changed" : ", no file changed")
                        + (staged.isEmpty() ? "" : ", updates in: " + Catalog.join(staged, ", "));
                // a trial's staged updates stay on the record with it: `engine keep` keeps them, undoing the trial puts them back
                if (!trial) Catalog.stagedDone(this, stagedNow);
                LiveState.publish(this);
            }
        }
        if (rc == 0) {
            if (restoreAll) Undo.drop(this);
            if (restoreAll || !(nothing || installer)) new File(data, Undo.NOTICE).delete();
        }
        // a file left as it is: everything else is back to stock, but not it, so the uninstall
        // (which runs restore first) stops with HMG-API, its record and backups still in place
        if (rc == 0 && restoreAll && !p.held.isEmpty()) {
            out.add("not all back to stock: " + p.held.size() + " file(s) left as they are (`engine status`)");
            return 4;
        }
        if (rc == 0 && restoreAll) dropSettled();
        // a full apply went through: what an install left for one (install.sh's mark) is done
        if (rc == 0 && "apply".equals(cmd) && !own && !trial) new File(stateDir, FULL_APPLY_OWED).delete();
        return rc;
    }

    /**
     * install.sh's mark, written before its install record whenever that install's apply is the full
     * one (a first install, one over 1.x or after a firmware update): gone once a full apply exits 0.
     * While it's there, the next install applies everything again rather than HMG-API's own (--own),
     * so a run that stopped after writing its record, or whose apply failed, isn't taken for an update.
     */
    static final String FULL_APPLY_OWED = "full-apply-owed";

    /** text on one line (a problem's, in apply --own's waits and pending lines, which are read line by line) */
    static String flat(String s) {
        return s.replaceAll("\\s*[\r\n]+\\s*", " ");
    }

    /**
     * apply --own's one line for the owner (install.sh shows it on the progress screen and puts it
     * last in install.log): how many changes wait for their Apply, and whose, with why a mod can't
     * apply when that's the reason (Plan.own's waiting); null when nothing waits
     */
    static String pendingLine(int n, Map<String, String> waiting) {
        if (n == 0) return null;
        StringBuilder who = new StringBuilder();
        for (Map.Entry<String, String> w : waiting.entrySet()) {
            who.append(who.length() == 0 ? "" : "; ").append(w.getKey());
            if (w.getValue() != null) who.append(" (can't apply now: ").append(w.getValue()).append(")");
        }
        return n + " change" + (n == 1 ? "" : "s") + " to your mods wait" + (n == 1 ? "s" : "") + " for Apply in the HMG-API app"
                + (who.length() == 0 ? "" : ": " + who);
    }

    /**
     * /data was wiped (a factory reset) while HMG-API was on /system: install.sh found its wrapper
     * there with no record and no stock copies (lib.sh, hmgapi_record_lost). What /system holds may
     * be HMG-API's or a mod's from before, so it isn't taken for stock.
     */
    boolean recordLost() {
        return new File(stateDir, "record-lost").isFile();
    }

    /** said of a file that goes back as HMG-API found it, when that may not be the stock file (uninstall.sh looks for it) */
    static final String NOT_VOUCHED = "as found, maybe not stock";

    static final String FIRMWARE_BACK = "installing the head unit's own firmware again (the same version, by USB) puts every /system file back";

    /**
     * One of the base state's two Wi-Fi feature files with exactly the bytes HMG-API writes
     * (featureXml). HMG-API's own if it was here before (recordLost); else a firmware may ship the
     * same bytes, and then it's kept. Never another feature's file: stock builds do ship some of
     * those with these very bytes (com.hkmc.hardware.ev), and deleting one would take the feature
     * from the car. The same two as lib.sh's hmgapi_own_features.
     */
    static boolean ownFeature(String path, File f) throws IOException {
        for (String name : new String[] { HOTSPOT, "android.hardware.wifi" }) {
            if (path.equals("/system/etc/permissions/" + name + ".xml")) return f.isFile() && read(f).equals(featureXml(name));
        }
        return false;
    }

    // ------------------------------------------------------------------ mods

    static final class Mod {
        String id;
        File dir;
        Map<String, Object> json, patches, settings = new LinkedHashMap<String, Object>();
        Set<String> activeParts = new LinkedHashSet<String>();
        String set, version;
        List<Version.Dep> requires = new ArrayList<Version.Dep>(), conflicts = new ArrayList<Version.Dep>();
    }

    @SuppressWarnings("unchecked")
    List<Mod> mods() throws IOException {
        List<Mod> all = new ArrayList<Mod>();
        File[] dirs = new File(data, "mods").listFiles();
        if (dirs == null) dirs = new File[0];   // no mods yet: the base state still applies
        java.util.Arrays.sort(dirs);
        for (File d : dirs) {
            File pj = new File(d, "patches.json"), mj = new File(d, "mod.json");
            if (!d.isDirectory() || new File(d, ".disabled").exists() || !mj.isFile()) continue;
            problems.ctx = "mod " + d.getName();
            // apply --own: a mod whose files can't be read (a malformed change) is one of the mod's problems,
            // which waits for the owner's Apply; a full apply stops on it as before
            try {
                Mod m = new Mod();
                m.id = d.getName();
                m.dir = d;
                try {
                    m.json = modFile(mj);
                    if (!pj.isFile() && m.json.get("feature_flags") == null && m.json.get("probe") == null && m.json.get("wifi") == null) continue;   // nothing for the patch engine
                    m.patches = pj.isFile() ? modFile(pj) : new LinkedHashMap<String, Object>();
                    features(m);
                    probe(m);
                } catch (IllegalArgumentException e) {
                    problems.add(m.id + ": " + e.getMessage());
                    continue;
                }
                String fc = fileChanges(m.patches);
                if (fc != null) out.add("note     " + m.id + " " + ownsWhy(fc));
                if (!m.id.equals(m.json.get("id"))) {
                    problems.add(m.id + ": mod.json id doesn't match its folder");
                    continue;
                }
                m.version = String.valueOf(m.json.containsKey("version") ? m.json.get("version") : "0");
                try {
                    new Version(m.version);
                    m.requires = Version.deps(m.json.get("requires"));
                    m.conflicts = Version.deps(m.json.get("conflicts"));
                    Object need = m.json.get("hmgapi");
                    if (need != null && !Version.meetsHmgapi(HMGAPI_VERSION, String.valueOf(need))) {
                        problems.add(m.id + " " + m.version + ": needs HMG-API " + need + " (this is " + HMGAPI_VERSION + ")");
                        continue;
                    }
                    if (need != null && Version.meetsHmgapiByModApi(HMGAPI_VERSION, String.valueOf(need))) {
                        out.add("note     " + m.id + " " + m.version + " asks for HMG-API " + need + ": " + HMGAPI_VERSION + " keeps that mod API, so it runs");
                    }
                } catch (IllegalArgumentException e) {
                    problems.add(m.id + ": " + e.getMessage());
                    continue;
                }
                String sys = SystemCheck.check(m.json.get("system"), facts, SystemCheck.asksHotspot(m.json));
                if (sys != null) {
                    if (!SystemCheck.ignored(hmgapi, m.id)) {
                        problems.add(m.id + ": " + sys);
                        continue;
                    }
                    out.add("WARNING: " + m.id + ": " + sys + "; overrides.ignore_system is set, going on at your own risk");
                }
                try {
                    settings(m);
                } catch (IllegalArgumentException e) {
                    problems.add(m.id + ": " + e.getMessage());
                    continue;
                }
                Object parts = m.json.get("parts");
                if (parts instanceof List) {
                    for (Object o : (List<Object>) parts) {
                        Map<String, Object> part = (Map<String, Object>) o;
                        if (when((String) part.get("when"), m.settings)) {
                            String ps = SystemCheck.check(part.get("system"), facts, SystemCheck.asksHotspot(m.json));
                            if (ps != null && !SystemCheck.ignored(hmgapi, m.id)) {
                                out.add(m.id + ": part " + part.get("id") + " left out: " + ps);
                                continue;
                            }
                            m.activeParts.add(String.valueOf(part.get("id")));
                        }
                    }
                }
                Map<String, Object> cars = (Map<String, Object>) m.patches.get("cars");
                String best = null;
                if (cars != null && product != null) {
                    for (String prefix : cars.keySet()) {
                        if (product.startsWith(prefix) && (best == null || prefix.length() > best.length())) best = prefix;
                    }
                }
                if (cars != null && best == null) {
                    if (!SystemCheck.ignored(hmgapi, m.id)) {
                        problems.add(m.id + ": doesn't support this head unit (" + product + ")");
                        continue;
                    }
                    // "Install anyway" covers the patch set too: a plan with only changes that need no
                    // set (props, added files, merges onto any version) applies; a change made against
                    // a set's stock files refuses the plan, saying it's the missing set (stockCheck)
                    noSet.add(m.id);
                    out.add("WARNING: " + m.id + ": its patches.json has no set for this head unit (" + product
                            + "); overrides.ignore_system is set, so only changes that need no set can apply");
                }
                m.set = best == null ? "" : String.valueOf(cars.get(best));
                all.add(m);
            } catch (RuntimeException | IOException x) {
                if (!ownOnly) throw x;
                problems.add(d.getName() + ": " + x);
            }
        }
        problems.ctx = "mod " + CORE;
        String baseWhy = BaseState.why(this);
        if (baseWhy != null) out.add(baseWhy);
        Mod core = BaseState.coreMod(this);   // HMG-API's own: the base state (#528) and home Wi-Fi's client
        if (core != null) {
            try {
                features(core);
                all.add(core);
            } catch (IllegalArgumentException e) {
                problems.add("hmgapi: " + e.getMessage());
            }
        }
        problems.ctx = null;
        return order(all);
    }

    /** one of a mod's own JSON files; one that can't be read (emptied by a power cut) is named, with the way out */
    static Map<String, Object> modFile(File f) throws IOException {
        try {
            return Json.object(read(f));
        } catch (IllegalArgumentException e) {
            throw new IllegalArgumentException("its " + f.getName() + " can't be read (" + e.getMessage()
                    + "): install the mod again, or turn it off or remove it so the other mods apply");
        }
    }

    static final String FEATURE = "(com\\.hkmc|android\\.hardware|android\\.software)(\\.[a-z0-9_]+)+";

    /**
     * mod.json "feature_flags": Hyundai/Android feature flags the mod needs on
     * (not "system" "features", which is what the unit must already have)
     * (["com.hkmc.software.connectivity.carplay_wireless"]). Each becomes the same two
     * changes in every mod that asks: the permissions file
     * /system/etc/permissions/<name>.xml (byte for byte the same, so the engine
     * shares it; it stays while any mod wants it) and its featurexml.cfg line
     * commented out (the car deletes the file at boot while the line is live).
     */
    /** the permissions file HMG-API writes for a feature: the same bytes for every mod (SystemCheck knows it by them) */
    static String featureXml(String name) {
        return "<permissions>\n    <feature name=\"" + name + "\" />\n</permissions>\n";
    }

    /** the stock hotspot feature: without it the stock Wi-Fi stack doesn't offer the hotspot (BaseState) */
    static final String HOTSPOT = "com.hkmc.software.wifihotspot";

    /** mod.json "wifi": {"client": true}, {"hotspot": true}, {"projection": true} and/or {"home": true} */
    @SuppressWarnings("unchecked")
    static boolean wifiAsk(Object wifi, String what) {
        if (wifi == null) return false;
        String usage = "\"wifi\": {\"client\": true}, {\"hotspot\": true}, {\"projection\": true} and/or {\"home\": true}";
        if (!(wifi instanceof Map)) throw new IllegalArgumentException(usage);
        for (Map.Entry<String, Object> e : ((Map<String, Object>) wifi).entrySet()) {
            String k = e.getKey();
            if (!("client".equals(k) || "hotspot".equals(k) || "projection".equals(k) || "home".equals(k)) || !(e.getValue() instanceof Boolean)) throw new IllegalArgumentException(usage);
        }
        Map<String, Object> w = (Map<String, Object>) wifi;
        if ("hotspot".equals(what) && Boolean.TRUE.equals(w.get("projection"))) return true;   // the projection AP needs the chip powered
        return Boolean.TRUE.equals(w.get(what));
    }

    @SuppressWarnings("unchecked")
    void features(Mod m) throws IOException {
        Object f = m.json.get("feature_flags");
        Object wifi = m.json.get("wifi");
        boolean client = wifiAsk(wifi, "client"), hotspot = wifiAsk(wifi, "hotspot");
        if (hotspot) {
            // "wifi": {"hotspot": true}: the stock hotspot feature, which makes the stock Wi-Fi stack
            // offer the hotspot (Korean units and some US trims ship without it, or delete it at boot
            // from featurexml.cfg); the radio still only comes on when something asks (BaseState). A
            // stock file that's there stays: only its featurexml line is commented out. Otherwise
            // HMG-API's own file goes in, as for "feature_flags", shared by every mod.
            File stock = new File(root + "/system/etc/permissions/" + HOTSPOT + ".xml");
            if (stock.isFile() && !read(stock).equals(featureXml(HOTSPOT))) {
                List<Object> changes = (List<Object>) m.patches.get("changes");
                if (changes == null) m.patches.put("changes", changes = new ArrayList<Object>());
                Map<String, Object> cfg = new LinkedHashMap<String, Object>();
                cfg.put("type", "lines");
                cfg.put("path", "/system/onebin/{onebin}/featurexml.cfg");
                cfg.put("stock", "any");
                cfg.put("comment", new ArrayList<Object>(java.util.Arrays.asList("-/system/etc/permissions/" + HOTSPOT + ".xml")));
                changes.add(cfg);
            } else {
                List<Object> l = f instanceof List ? new ArrayList<Object>((List<Object>) f) : new ArrayList<Object>();
                if (!l.contains(HOTSPOT)) l.add(HOTSPOT);
                m.json.put("feature_flags", f = l);
            }
        }
        if (client) {
            // "wifi": {"client": true}: Hyundai's Wi-Fi client (Tilepad's toggle, the Wireless mod's
            // opt-in): the android.hardware.wifi feature and persist.wifi.state=3 (client + wireless;
            // client and hotspot share one channel on these units). The same for every mod: merged.
            List<Object> l = f instanceof List ? new ArrayList<Object>((List<Object>) f) : new ArrayList<Object>();
            if (!l.contains("android.hardware.wifi")) l.add("android.hardware.wifi");
            m.json.put("feature_flags", f = l);
            List<Object> changes = (List<Object>) m.patches.get("changes");
            if (changes == null) m.patches.put("changes", changes = new ArrayList<Object>());
            Map<String, Object> prop = new LinkedHashMap<String, Object>();
            prop.put("type", "prop");
            prop.put("key", "persist.wifi.state");
            prop.put("value", "3");
            changes.add(prop);
        }
        if (f == null) return;
        if (!(f instanceof List)) throw new IllegalArgumentException("\"feature_flags\" is a list of feature names");
        List<Object> changes = (List<Object>) m.patches.get("changes");
        if (changes == null) m.patches.put("changes", changes = new ArrayList<Object>());
        List<Object> lines = new ArrayList<Object>();
        File dir = new File(m.dir, ".features");
        for (Object o : (List<Object>) f) {
            String name = String.valueOf(o);
            if (!name.matches(FEATURE)) throw new IllegalArgumentException("feature \"" + name + "\": a com.hkmc.*, android.hardware.* or android.software.* name");
            dir.mkdirs();
            File x = new File(dir, name + ".xml");
            String text = featureXml(name);
            if (!(x.isFile() && read(x).equals(text))) write(x, text);
            Map<String, Object> add = new LinkedHashMap<String, Object>();
            add.put("type", "add");
            add.put("path", "/system/etc/permissions/" + name + ".xml");
            add.put("src", ".features/" + name + ".xml");
            add.put("mode", "644");
            add.put("stock", "any");
            changes.add(add);
            lines.add("-/system/etc/permissions/" + name + ".xml");
        }
        if (lines.isEmpty()) return;
        Map<String, Object> cfg = new LinkedHashMap<String, Object>();
        cfg.put("type", "lines");
        cfg.put("path", "/system/onebin/{onebin}/featurexml.cfg");
        cfg.put("stock", "any");
        cfg.put("comment", lines);
        changes.add(cfg);
    }

    /**
     * mod.json "probe": {"script": "probe.sh"} or {"jar": "probe.jar", "class": "x.Probe"}:
     * a mod's install-time step that looks at the unit (Codec Patch: which codecs
     * Android can't instantiate) and prints {"changes": [...]} on stdout. Only
     * "codecs" changes and "add"s of the mod's own files are taken. It runs once per
     * mod version and firmware, against the unit as it was before the mod's changes,
     * and its answer is kept (state/probes/<mod>.json; engine probe <mod> runs it
     * again). Its stderr goes to logs/<mod>/probe.log; it's stopped after 2 minutes.
     */
    @SuppressWarnings("unchecked")
    void probe(Mod m) throws IOException {
        Object po = m.json.get("probe");
        if (po == null) return;
        if (!(po instanceof Map)) throw new IllegalArgumentException("\"probe\": {\"script\": ...} or {\"jar\": ..., \"class\": ...}");
        Map<String, Object> p = (Map<String, Object>) po;
        String script = (String) p.get("script"), jar = (String) p.get("jar"), cls = (String) p.get("class");
        String rel = script != null ? script : jar;
        if (rel == null || !rel.matches("[A-Za-z0-9_][A-Za-z0-9._/-]*") || rel.contains("..") || (jar != null && (cls == null || !cls.matches("[A-Za-z_$][A-Za-z0-9_$.]*")))) {
            throw new IllegalArgumentException("probe: a script, or a jar with its class, in the mod");
        }
        String key = m.json.get("version") + "|" + product + "|" + facts.get("firmware");
        File cache = new File(stateDir, "probes/" + m.id + ".json");
        List<Object> changes = null;
        if (cache.isFile()) {
            Map<String, Object> c = Json.object(read(cache));
            if (key.equals(c.get("key"))) changes = (List<Object>) c.get("changes");
        }
        if (changes == null) {
            File f = new File(m.dir, rel);
            if (!f.isFile()) throw new IllegalArgumentException("probe: no " + rel + " in the mod");
            List<String> cmd = new ArrayList<String>();
            if (script != null) {
                cmd.add(host ? "/bin/sh" : "/system/bin/sh");
                cmd.add(f.getPath());
            } else if (host) {
                cmd.add("java"); cmd.add("-cp"); cmd.add(f.getPath()); cmd.add(cls);
            } else {
                cmd.add("/system/bin/app_process"); cmd.add("/system/bin"); cmd.add(cls);
            }
            ProcessBuilder pb = child(new ProcessBuilder(cmd));
            pb.environment().put("HMGAPI_MOD", m.id);
            pb.environment().put("HMGAPI_MOD_DIR", m.dir.getPath());
            if (jar != null && !host) pb.environment().put("CLASSPATH", f.getPath());
            File log = new File(data, "logs/" + m.id + "/probe.log");
            log.getParentFile().mkdirs();
            final Process pr = pb.start();
            final OutputStream logOut = new FileOutputStream(log);
            Thread err = new Thread() {   // stderr to the log (no ProcessBuilder.Redirect on the unit's Android 4.4)
                @Override
                public void run() {
                    try {
                        byte[] b = new byte[4096];
                        int n;
                        while ((n = pr.getErrorStream().read(b)) > 0) logOut.write(b, 0, n);
                    } catch (IOException e) {
                        // the probe ended
                    }
                }
            };
            err.start();
            Thread kill = new Thread() {
                @Override
                public void run() {
                    try {
                        Thread.sleep(120000);
                        pr.destroy();
                    } catch (InterruptedException e) {
                        // done in time
                    }
                }
            };
            kill.setDaemon(true);
            kill.start();
            String text;
            int code;
            try {
                text = new String(readAll(pr.getInputStream()), "UTF-8");
                code = pr.waitFor();
            } catch (InterruptedException e) {
                throw new IOException("probe interrupted");
            } finally {
                kill.interrupt();
                try {
                    err.join(2000);
                } catch (InterruptedException e) {
                    // closing anyway
                }
                logOut.close();
            }
            if (code != 0) throw new IllegalArgumentException("probe failed (exit " + code + "; " + log.getPath() + ")");
            Object got;
            try {
                got = Json.object(text.trim()).get("changes");
            } catch (IllegalArgumentException e) {
                throw new IllegalArgumentException("probe printed no {\"changes\": [...]}");
            }
            if (!(got instanceof List)) throw new IllegalArgumentException("probe printed no {\"changes\": [...]}");
            changes = (List<Object>) got;
            for (Object o : changes) {
                Map<String, Object> c = o instanceof Map ? (Map<String, Object>) o : null;
                String type = c == null ? null : String.valueOf(c.get("type"));
                String src = c == null ? null : (String) c.get("src");
                if (!"codecs".equals(type) && !("add".equals(type) && src != null && src.matches("[A-Za-z0-9_][A-Za-z0-9._/-]*") && !src.contains(".."))) {
                    throw new IllegalArgumentException("probe: only \"codecs\" changes and \"add\"s of the mod's own files (got " + type + ")");
                }
            }
            Map<String, Object> keep = new LinkedHashMap<String, Object>();
            keep.put("key", key);
            keep.put("changes", changes);
            cache.getParentFile().mkdirs();
            write(cache, Json.write(keep));
            out.add("probe    " + m.id + ": " + changes.size() + " change(s) from its look at this unit");
        }
        List<Object> all = (List<Object>) m.patches.get("changes");
        if (all == null) m.patches.put("changes", all = new ArrayList<Object>());
        all.addAll(changes);
    }

    /** requires (with their version ranges) and conflicts checked; requires first, then by id (stable). */
    List<Mod> order(List<Mod> all) {
        Map<String, Mod> byId = new LinkedHashMap<String, Mod>();
        for (Mod m : all) byId.put(m.id, m);
        for (Mod m : all) {
            for (Version.Dep c : m.conflicts) {
                Mod other = byId.get(c.id);
                if (other != null && Version.satisfies(other.version, c.range)) {
                    problems.add("conflict: " + m.id + " " + m.version + " can't be used with " + other.id + " " + other.version
                            + " (its conflicts list: " + c + ")", "mod " + m.id, "mod " + other.id);
                }
            }
        }
        List<Mod> out = new ArrayList<Mod>();
        Set<String> seen = new LinkedHashSet<String>();
        for (Mod m : all) visit(m, byId, seen, out, new LinkedHashSet<String>());
        return out;
    }

    void visit(Mod m, Map<String, Mod> byId, Set<String> seen, List<Mod> out, Set<String> path) {
        if (seen.contains(m.id)) return;
        if (!path.add(m.id)) {
            problems.add(m.id + ": requires loop", "mod " + m.id);
            return;
        }
        for (Version.Dep r : m.requires) {
            Mod dep = byId.get(r.id);
            if (r.optional) {   // after it when it's there and in range; never a problem, not even a loop
                if (dep != null && !path.contains(dep.id) && Version.satisfies(dep.version, r.range)) visit(dep, byId, seen, out, path);
                continue;
            }
            if (dep == null) problems.add(m.id + ": requires " + r + ", which isn't installed and enabled", "mod " + m.id);
            else if (!Version.satisfies(dep.version, r.range)) {
                problems.add(m.id + ": requires " + r + ", but " + dep.id + " " + dep.version + " is installed", "mod " + m.id);
            } else visit(dep, byId, seen, out, path);
        }
        seen.add(m.id);
        out.add(m);
    }

    void settings(Mod m) throws IOException {
        m.settings.putAll(settingsOf(m.dir, data, m.id));
    }

    /** a mod's settings: its settings.json defaults, then the owner's settings/<id>.json */
    @SuppressWarnings("unchecked")
    static Map<String, Object> settingsOf(File modDir, File data, String id) throws IOException {
        Map<String, Object> out = new LinkedHashMap<String, Object>();
        File sj = new File(modDir, "settings.json");
        if (sj.isFile()) {
            Object list = modFile(sj).get("settings");
            if (list instanceof List) {
                for (Object o : (List<Object>) list) {
                    Map<String, Object> s = (Map<String, Object>) o;
                    if (s.containsKey("key") && s.containsKey("default")) out.put((String) s.get("key"), s.get("default"));
                }
            }
        }
        File own = new File(data, "settings/" + id + ".json");
        if (own.isFile()) {
            try {
                out.putAll(Json.object(read(own)));
            } catch (IllegalArgumentException e) {   // kept over a reinstall and a remove, so neither helps
                throw new IllegalArgumentException("its saved settings (settings/" + own.getName() + ") can't be read (" + e.getMessage()
                        + "): turn it off so the other mods apply, or delete that file (its settings go back to their defaults)");
            }
        }
        return out;
    }

    /**
     * A part's or a binding's "when": none (always), "settings.k" (k is on), "!settings.k"
     * (k is off), "settings.k=v" (k is v, for a choice), "!settings.k=v".
     */
    static boolean when(String when, Map<String, Object> settings) {
        if (when == null) return true;
        boolean not = when.startsWith("!");
        if (not) when = when.substring(1);
        if (when.startsWith("settings.")) when = when.substring(9);
        int eq = when.indexOf('=');
        boolean holds = eq < 0 ? truthy(settings.get(when)) : String.valueOf(settings.get(when.substring(0, eq))).equals(when.substring(eq + 1));
        return holds != not;
    }

    static boolean truthy(Object v) {
        return v instanceof Boolean ? (Boolean) v : v != null && !"".equals(v) && !"0".equals(String.valueOf(v));
    }

    // ------------------------------------------------------------------ plan

    /** One mod's change to one path. */
    static final class Ch {
        Mod mod;
        Map<String, Object> c;
        String type;

        String src(String key) {
            Object v = c.get(key);
            if (v instanceof List) v = ((List<?>) v).isEmpty() ? null : ((List<?>) v).get(0);
            return v == null ? null : new File(mod.dir, String.valueOf(v).replace("{set}", mod.set)).getPath();
        }

        /** "delta": one .lpd or a list (one per stock version: the first that fits is used). */
        List<String> srcs(String key) {
            List<String> out = new ArrayList<String>();
            Object v = c.get(key);
            if (v instanceof List) for (Object o : (List<?>) v) out.add(new File(mod.dir, String.valueOf(o).replace("{set}", mod.set)).getPath());
            else if (v != null) out.add(src(key));
            return out;
        }

        boolean optional() {
            return Boolean.TRUE.equals(c.get("optional"));
        }
    }

    /** an app of which only one of its two files went back in an undo (Undo.back): both are written again, whatever's there */
    static boolean half(Map<String, Object> record) {
        return Boolean.TRUE.equals(record.get("half"));
    }

    static final class Target {
        String path;             // as on the head unit, e.g. /system/lib/x.so
        List<Ch> changes = new ArrayList<Ch>();
        File stage;              // built result; null = the file should not exist
        boolean exists;          // result exists
        String result;           // md5 of the result, or "absent"
        String stock;            // md5 of the stock original, or "absent"
        File baseline;           // where the stock bytes come from (null = absent); restore: what's written back
        boolean newBackup;       // baseline must be backed up at apply
        boolean app;             // rebuilt app: odex regenerated
        File odexSrc;            // app: the stock odex its delta was built from (backed up at apply); restore: what's written back
        String odexStock;        // app: that odex's md5 (recorded in files.json "odex"; null in an older engine's records)
        Set<String> mods = new LinkedHashSet<String>();
        String refused;          // guard()'s refusal, unless the build comes out as the file already on the unit
        boolean restore;         // no mod wants it any more: back to stock
        String held;             // its stock backup is damaged and no NEMESIS copy fits: left as it is, and why
        String fix;              // held: what the owner can do about it
        boolean unvouched;       // "stock" is only what HMG-API found: it may not be the firmware's (NOT_VOUCHED)
        Map<String, Object> stockMeta;   // path (and an app's odex) -> FileMeta's map, as before HMG-API's first write
    }

    /** HMG-API's own change set's id (BaseState.coreMod), as a mod's in plans and files.json */
    static final String CORE = "hmgapi";

    final class Plan {
        Map<String, Target> targets = new TreeMap<String, Target>();
        Map<String, Object[]> settings = new TreeMap<String, Object[]>();   // "ns/key" -> {value, mod}
        Map<String, String> binds = new TreeMap<String, String>();   // "src target service" -> mod
        Map<String, Object> state;
        Set<String> settingsRestore = new LinkedHashSet<String>();
        Map<String, String> rebased = new TreeMap<String, String>();   // path -> live md5: changed outside HMG-API, built on again
        Map<String, String> rebasedFrom = new TreeMap<String, String>();   // path -> what HMG-API had written (merges: checked after build)
        Map<String, String> held = new TreeMap<String, String>();   // path -> why: owned, left as it is (Target.held)
        Map<String, String> fix = new TreeMap<String, String>();    // path -> what the owner can do (Target.fix)
        boolean force;           // --force: owned files that aren't what HMG-API wrote are written again
        boolean keepBinds;       // only(): the binds stay as they are

        /**
         * This plan cut down to one file (AudioEffects.takeOut): its target only, no settings and the
         * binds as they are, so nothing else the mods' plan would change (a mod installed but not
         * applied yet) is applied with it. The problems of other files aren't this file's.
         */
        void only(String path, List<String> problems) {
            Target t = targets.get(path);
            targets.clear();
            if (t != null) targets.put(path, t);
            settings.clear();
            settingsRestore.clear();
            keepBinds = true;
            tight.clear();
            rebased.keySet().retainAll(java.util.Collections.singleton(path));
            rebasedFrom.keySet().retainAll(java.util.Collections.singleton(path));
            for (java.util.Iterator<String> it = problems.iterator(); it.hasNext(); ) if (!it.next().contains(path)) it.remove();
        }

        /**
         * This plan cut down to HMG-API's own change set ("hmgapi": the base state and home Wi-Fi's
         * client, BaseState.coreMod), for engine apply --own: an update's install, so the owner's
         * pending mod changes wait for their own Apply instead of running mid-install (apps rebuilt,
         * services restarted, props such as the USB configuration set live). Kept: every file and
         * setting that change set wants or had, and a file changed outside HMG-API. A kept file the
         * mods change too (featurexml.cfg) is built from HMG-API's changes as they are now and the
         * mods' as files.json recorded them at the last apply ("changes"), so a mod left out now (its
         * "hmgapi" range, a "system" check, a mod.json that can't be read) or turned off but not
         * applied keeps its lines. A record from before that ("changes" missing) is built as the mods
         * are now if it's the same mods, else the whole file waits. Gone: what only mods change or
         * give back (a file changed outside keeps its record as it was), and the binds (kept as they
         * are). problems: only the ones about what's kept (Problems' keys). What waits is in waits
         * (one line each) and waiting (mod -> why); returns how many changes wait.
         */
        @SuppressWarnings("unchecked")
        int own(Problems problems) throws Exception {
            Map<String, Object> files = (Map<String, Object>) state.get("files");
            Map<String, Object> st = (Map<String, Object>) state.get("settings");
            Set<String> kept = new LinkedHashSet<String>();
            Map<String, Set<String>> pathMods = new TreeMap<String, Set<String>>();
            for (String path : new ArrayList<String>(targets.keySet())) {
                Target t = targets.get(path);
                Map<String, Object> f = (Map<String, Object>) recorded.get(path);
                Set<String> others = others(t.mods, f);
                pathMods.put(path, others);
                if (!t.mods.contains(CORE) && !modsOf(f).contains(CORE) && !rebased.containsKey(path)) {
                    if (t.restore || t.result == null || !t.result.equals(owned(path))) {
                        Set<String> d = differing(t, f);
                        wait("path " + path, t.restore ? path + " back to stock" : path, d.isEmpty() ? others : d, null);
                    }
                    targets.remove(path);
                    letBe(path, f);
                    continue;
                }
                // already what the full plan builds (a mod that asks only for what the base state
                // gives, never applied: the app's plan had only "same" lines, so it ran no apply):
                // kept as it is, nothing waits, and recordSame() names the mods it has now. Not a
                // file changed outside, nor one whose build found a problem (those go on below)
                if (!t.restore && t.result != null && t.result.equals(owned(path)) && !rebased.containsKey(path) && !problems.has("build " + path)) {
                    kept.add(path);
                    continue;
                }
                List<Ch> want = new ArrayList<Ch>();
                for (Ch ch : t.changes) if (CORE.equals(ch.mod.id)) want.add(ch);
                List<Ch> rec = recordedChanges(f, want);
                if (rec == null) {
                    // recorded by an older release: as the mods are now if it's the mods it was built with
                    Set<String> now = new LinkedHashSet<String>(t.mods);
                    now.remove(CORE);
                    Set<String> was = modsOf(f);
                    was.remove(CORE);
                    if (now.equals(was)) {
                        kept.add(path);
                        continue;
                    }
                    Set<String> all = new LinkedHashSet<String>(t.mods);
                    all.addAll(modsOf(f));
                    wait("path " + path, path + " (recorded by an older release: built with every mod's changes)", all, null);
                    targets.remove(path);
                    letBe(path, f);
                    continue;
                }
                want.addAll(rec);
                // the full plan's, built with the mods as they are now: dropped, but kept as the reason
                // the mods whose changes to this file wait can't apply now (wait()'s pending line)
                List<String> built = new ArrayList<String>();
                for (String x : problems) if (problems.about(x).contains("build " + path)) built.add(x);
                problems.drop("build " + path);
                problems.ctx = "build " + path;
                Map<String, Object> owned = (Map<String, Object>) files.get(path);
                Target n = new Target();
                n.path = path;
                n.changes = want;
                for (Ch ch : want) n.mods.add(ch.mod.id);
                if (want.isEmpty() && owned == null) {
                    // changed outside, and nothing kept changes it: its record stays as it was
                    problems.ctx = null;
                    wait("path " + path, path, differing(t, f), null);
                    targets.remove(path);
                    letBe(path, f);
                    continue;
                }
                if (want.isEmpty()) {
                    n.restore = true;
                    restoreFrom(n, owned);
                } else {
                    try {
                        build(n, owned);
                    } catch (RuntimeException | IOException x) {
                        n.result = null;
                        problems.add(path + ": can't be built (" + x + ")");
                    }
                }
                problems.ctx = null;
                targets.remove(path);
                if (n.held != null) {
                    held.put(path, n.held);
                    fix.put(path, n.fix);
                } else targets.put(path, n);
                kept.add(path);
                Set<String> d = differing(t, f);
                if (!d.isEmpty()) wait("path " + path, path, d, null);
                for (String x : built) whose(d, x);
            }
            // a file changed outside that no mod changes now: HMG-API lets it go only if that's its own change set's doing
            for (String path : new ArrayList<String>(rebased.keySet())) {
                if (kept.contains(path)) continue;
                Map<String, Object> f = (Map<String, Object>) recorded.get(path);
                Set<String> o = others(Collections.<String>emptySet(), f);
                if (o.isEmpty()) continue;
                wait("path " + path, path, o, null);
                letBe(path, f);
            }
            for (java.util.Iterator<Map.Entry<String, Object[]>> it = settings.entrySet().iterator(); it.hasNext(); ) {
                Map.Entry<String, Object[]> e = it.next();
                Map<String, Object> was = (Map<String, Object>) st.get(e.getKey());
                if (ids(e.getValue()[1]).contains(CORE) || (was != null && ids(was.get("mod")).contains(CORE))) continue;
                String v = String.valueOf(e.getValue()[0]);
                if (!v.equals(ownedSetting(e.getKey()))) wait("setting " + e.getKey(), "setting " + e.getKey() + " = " + (v.isEmpty() ? "(unset)" : v), ids(e.getValue()[1]), null);
                it.remove();
            }
            for (java.util.Iterator<String> it = settingsRestore.iterator(); it.hasNext(); ) {
                String k = it.next();
                Map<String, Object> was = (Map<String, Object>) st.get(k);
                if (was != null && ids(was.get("mod")).contains(CORE)) continue;
                wait("setting " + k, "setting " + k + " back to stock", was == null ? new ArrayList<String>() : ids(was.get("mod")), null);
                it.remove();
            }
            if (!keepBinds) {
                String now = currentBinds();
                for (Map.Entry<String, String> b : binds.entrySet()) {
                    String[] w = b.getKey().split(" ");
                    if (!now.contains(b.getKey() + "\n")) wait(null, "bind " + w[0] + " over " + w[1] + " (service " + w[2] + ")", Collections.singleton(b.getValue()), null);
                }
                for (String l : now.split("\n")) {
                    if (l.isEmpty() || binds.containsKey(l)) continue;
                    String m = l.startsWith("/data/hmgapi/mods/") ? l.substring(18).replaceAll("/.*", "") : null;
                    wait(null, "unbind " + l.split(" ")[1], m == null ? new ArrayList<String>() : Collections.singleton(m), null);
                }
            }
            keepBinds = true;
            tight = tight(this);
            for (java.util.Iterator<String> it = problems.iterator(); it.hasNext(); ) {
                String x = it.next();
                Set<String> about = problems.about(x);
                boolean ours = about.isEmpty() || about.contains("mod " + CORE);
                Set<String> who = new LinkedHashSet<String>(), on = new LinkedHashSet<String>();
                for (String k : about) {
                    String path = k.startsWith("path ") ? k.substring(5) : k.startsWith("build ") ? k.substring(6) : null;
                    if (path != null && kept.contains(path)) ours = true;
                    if (k.startsWith("setting ") && (settings.containsKey(k.substring(8)) || settingsRestore.contains(k.substring(8)))) ours = true;
                    if (k.startsWith("mod ")) who.add(k.substring(4));
                    if (path != null && pathMods.containsKey(path)) who.addAll(pathMods.get(path));
                    if (path != null) on.add("path " + path);
                    if (k.startsWith("setting ")) on.add(k);
                }
                if (ours) continue;
                // counted once: not again when the change it's about waits already (a file's own line),
                // nor for a mod whose changes wait already when it's about the mod as a whole
                Set<String> w = new LinkedHashSet<String>(who);
                w.remove(CORE);
                boolean again = on.isEmpty() ? !w.isEmpty() && waiting.keySet().containsAll(w) : waitedOn.containsAll(on);
                waits.add(line("problem: " + x, who));
                if (!again) counted++;
                waitedOn.addAll(on);
                whose(who, x);
                it.remove();
            }
            return counted;
        }

        Map<String, Set<String>> tight = new TreeMap<String, Set<String>>();   // folders on /system to open to every app -> the mods with a file in them (tight())
        List<String> back = new ArrayList<String>();    // engine restore: the folders on record, which go or are root's only again
        Map<String, Object> recorded;    // files.json's files as plan() found them (before a file changed outside was let go): own()
        List<String> waits = new ArrayList<String>();   // own(): what waits for the owner's Apply, one line each
        int counted;             // own(): how many changes wait (a problem with the change it's about counts once)
        Set<String> waitedOn = new LinkedHashSet<String>();   // own(): "path <file>", "setting <key>": what has a line in waits
        Map<String, String> waiting = new LinkedHashMap<String, String>();   // own(): mod -> why it can't apply now (null: its changes just wait)

        /** one change that waits for the owner's Apply, and whose it is; on: what it changes ("path <file>", "setting <key>"; null: neither) */
        void wait(String on, String what, java.util.Collection<String> mods, String why) {
            waits.add(line(what, mods));
            counted++;
            if (on != null) waitedOn.add(on);
            whose(mods, why);
        }

        /** a line of waits: what, and whose (HMG-API's own left out); one line, whatever a problem's text has in it */
        String line(String what, java.util.Collection<String> mods) {
            Set<String> ids = new LinkedHashSet<String>(mods);
            ids.remove(CORE);
            return "waits    " + flat(what) + (ids.isEmpty() ? "" : " " + ids);
        }

        /** the mods that wait; why: a problem that keeps the mod from applying */
        void whose(java.util.Collection<String> mods, String why) {
            for (String id : mods) {
                if (CORE.equals(id)) continue;
                if (why != null && waiting.get(id) == null) waiting.put(id, flat(reason(id, why)));
                else if (!waiting.containsKey(id)) waiting.put(id, null);
            }
        }

        /** a problem's text without the mod's id it starts with ("pm1 1.0.0: needs HMG-API ..." -> "needs HMG-API ...") */
        String reason(String id, String x) {
            if (x.startsWith(id + ": ")) return x.substring(id.length() + 2);
            if (x.startsWith(id + " ") && x.indexOf(": ") > 0) return x.substring(x.indexOf(": ") + 2);
            return x;
        }

        /** a file changed outside HMG-API that this plan leaves alone: its record stays as it was (the next full apply looks again) */
        void letBe(String path, Map<String, Object> f) {
            if (f == null || !rebased.containsKey(path)) return;
            ((Map<String, Object>) state.get("files")).put(path, f);
            rebased.remove(path);
            rebasedFrom.remove(path);
        }

        /** a file's recorded mods (files.json "mods") */
        Set<String> modsOf(Map<String, Object> f) {
            Set<String> s = new LinkedHashSet<String>();
            if (f != null && f.get("mods") instanceof List) for (Object o : (List<Object>) f.get("mods")) s.add(String.valueOf(o));
            return s;
        }

        /** the mods other than HMG-API's own on a file, now and as recorded */
        Set<String> others(Set<String> now, Map<String, Object> f) {
            Set<String> s = new LinkedHashSet<String>(now);
            s.addAll(modsOf(f));
            s.remove(CORE);
            return s;
        }

        /**
         * The changes files.json recorded for a file at the last apply (Engine.recorded), for every
         * mod but HMG-API's own: empty when no other mod changed it, null when they can't be had (a
         * record from before "changes", or a recorded added file that's gone with its mod and isn't
         * one HMG-API adds the same bytes of itself).
         */
        @SuppressWarnings("unchecked")
        List<Ch> recordedChanges(Map<String, Object> f, List<Ch> core) {
            List<Ch> out = new ArrayList<Ch>();
            if (others(Collections.<String>emptySet(), f).isEmpty()) return out;
            if (!(f.get("changes") instanceof List)) return null;
            boolean coreAdds = false;
            for (Ch ch : core) coreAdds |= "add".equals(ch.type);
            Map<String, Mod> made = new LinkedHashMap<String, Mod>();
            for (Object o : (List<Object>) f.get("changes")) {
                if (!(o instanceof Map) || !(((Map<String, Object>) o).get("change") instanceof Map)) return null;
                Map<String, Object> e = (Map<String, Object>) o;
                String id = String.valueOf(e.get("mod"));
                if (CORE.equals(id)) continue;
                Mod m = made.get(id);
                if (m == null) {
                    m = new Mod();
                    m.id = id;
                    m.dir = new File(data, "mods/" + id);
                    m.set = e.get("set") == null ? "" : String.valueOf(e.get("set"));
                    m.json = new LinkedHashMap<String, Object>();
                    m.patches = new LinkedHashMap<String, Object>();
                    made.put(id, m);
                }
                Ch ch = new Ch();
                ch.mod = m;
                ch.c = (Map<String, Object>) e.get("change");
                ch.type = String.valueOf(ch.c.get("type"));
                if (!RECORDED.contains(ch.type)) return null;
                if ("add".equals(ch.type) && (ch.src("src") == null || !new File(ch.src("src")).isFile())) {
                    if (coreAdds) continue;   // the same bytes as HMG-API's own (sameAdds)
                    return null;
                }
                out.add(ch);
            }
            return out;
        }

        /** the mods (not HMG-API's own) whose changes on this file now aren't the ones recorded at the last apply */
        @SuppressWarnings("unchecked")
        Set<String> differing(Target t, Map<String, Object> f) {
            Map<String, StringBuilder> now = new TreeMap<String, StringBuilder>(), was = new TreeMap<String, StringBuilder>();
            for (Ch ch : t.changes) if (!CORE.equals(ch.mod.id)) append(now, ch.mod.id, Json.write(ch.c));
            if (f != null && f.get("changes") instanceof List) {
                for (Object o : (List<Object>) f.get("changes")) {
                    Map<String, Object> e = o instanceof Map ? (Map<String, Object>) o : new LinkedHashMap<String, Object>();
                    if (!CORE.equals(String.valueOf(e.get("mod")))) append(was, String.valueOf(e.get("mod")), Json.write(e.get("change")));
                }
            } else for (String id : others(Collections.<String>emptySet(), f)) append(was, id, "(not recorded)");
            Set<String> out = new LinkedHashSet<String>();
            Set<String> all = new LinkedHashSet<String>(now.keySet());
            all.addAll(was.keySet());
            for (String id : all) {
                String a = now.containsKey(id) ? now.get(id).toString() : null, b = was.containsKey(id) ? was.get(id).toString() : null;
                if (a == null ? b != null : !a.equals(b)) out.add(id);
            }
            return out;
        }

        void append(Map<String, StringBuilder> m, String id, String s) {
            if (!m.containsKey(id)) m.put(id, new StringBuilder());
            m.get(id).append(s).append('\n');
        }

        /** "a,b" (a setting's mods) as ids */
        List<String> ids(Object s) {
            return s == null ? new ArrayList<String>() : java.util.Arrays.asList(String.valueOf(s).split(","));
        }

        /** what apply() writes on /system: a file that changes or goes back to stock, a folder's mode */
        boolean filesChange() throws IOException {
            if (!tight.isEmpty() || !back.isEmpty()) return true;
            for (Target t : targets.values()) {
                if (t.restore || !t.result.equals(owned(t.path)) || (force && !t.result.equals(md5(sys(t.path))))) return true;
            }
            return false;
        }

        @SuppressWarnings("unchecked")
        boolean isEmpty() throws IOException {
            if (!rebased.isEmpty() || !tight.isEmpty() || !back.isEmpty()) return false;
            Map<String, Object> files = (Map<String, Object>) state.get("files");
            for (Map.Entry<String, Object> f : files.entrySet()) {
                Object was = ((Map<String, Object>) f.getValue()).get("held");
                if (was == null ? held.containsKey(f.getKey()) : !was.equals(held.get(f.getKey()))) return false;
            }
            for (Target t : targets.values()) if (t.restore || t.result == null || !t.result.equals(owned(t.path))) return false;
            if (force) for (Target t : targets.values()) if (!t.result.equals(md5(sys(t.path)))) return false;
            for (String k : settings.keySet()) if (!String.valueOf(settings.get(k)[0]).equals(ownedSetting(k))) return false;
            return settingsRestore.isEmpty() && (keepBinds || bindsText(binds).equals(currentBinds()));
        }

        @SuppressWarnings("unchecked")
        String owned(String path) {
            Map<String, Object> f = (Map<String, Object>) ((Map<String, Object>) state.get("files")).get(path);
            return f == null ? null : half(f) ? "half" : (String) f.get("result");
        }

        @SuppressWarnings("unchecked")
        String ownedSetting(String k) {
            Map<String, Object> s = (Map<String, Object>) ((Map<String, Object>) state.get("settings")).get(k);
            return s == null ? null : String.valueOf(s.get("value"));
        }

        void report(Engine e) {
            // "change" and "restore", so the app counts them (PlanLines.changes); the / says it's a folder
            for (Map.Entry<String, Set<String>> d : tight.entrySet())
                e.out.add("change   " + d.getKey() + "/ " + d.getValue() + " (folder: some apps may not be able to read what's in it now, opened to every app)   [" + restart(d.getKey()) + "]");
            for (String d : back) e.out.add("restore  " + d + "/ (folder)");
            for (Target t : targets.values()) {
                String now = owned(t.path);
                if (t.result == null && !t.restore) e.out.add("problem  " + t.path + " " + t.mods);
                else if (t.restore) e.out.add("restore  " + t.path + (t.unvouched ? " (" + NOT_VOUCHED + ": " + FIRMWARE_BACK + ")" : " (stock)"));
                else if (t.result.equals(now)) e.out.add("same     " + t.path + " " + t.mods);
                else e.out.add((now == null ? "change   " : "update   ") + t.path + " " + t.mods + " -> " + t.result
                        + "   [" + restart(t.path) + "]");
            }
            for (Map.Entry<String, Object[]> s : settings.entrySet()) {
                String v = String.valueOf(s.getValue()[0]);
                e.out.add((v.equals(ownedSetting(s.getKey())) ? "same     setting " : "setting  ") + s.getKey() + " = "
                        + (v.isEmpty() ? "(unset)" : v) + " [" + s.getValue()[1] + "]");
            }
            for (String k : settingsRestore) e.out.add("setting  " + k + " back to stock");
            for (Map.Entry<String, String> h : held.entrySet())
                e.out.add("WARNING: " + h.getKey() + " is left as it is: " + h.getValue() + ". To fix: " + fix.get(h.getKey()));
            if (keepBinds) return;   // left as they are (only(), own()): nothing applied now
            String now = currentBinds();
            for (Map.Entry<String, String> b : binds.entrySet()) {
                String[] w = b.getKey().split(" ");
                e.out.add((now.contains(b.getKey() + "\n") ? "same     bind " : "bind     ") + w[0] + " over " + w[1]
                        + " (service " + w[2] + ") [" + b.getValue() + "]   [applied now, and at every start]");
            }
            for (String l : now.split("\n")) {
                if (!l.isEmpty() && !binds.containsKey(l)) e.out.add("unbind   " + l.split(" ")[1] + " (stock again)");
            }
        }
    }

    /** a built file's changes for files.json ("changes": RECORDED), or null when one isn't a kind it records */
    static List<Object> recordOf(Target t) {
        List<Object> rec = new ArrayList<Object>();
        for (Ch ch : t.changes) {
            if (!RECORDED.contains(ch.type)) return null;
            Map<String, Object> e = new LinkedHashMap<String, Object>();
            e.put("mod", ch.mod.id);
            if (ch.mod.set != null && !ch.mod.set.isEmpty()) e.put("set", ch.mod.set);
            e.put("change", ch.c);
            rec.add(e);
        }
        return rec;
    }

    /** What a change to this path needs before it is used. */
    static String restart(String path) {
        if (path.startsWith("/system/app/") || path.startsWith("/system/priv-app/")) return "restart the app";
        return "restart the head unit";
    }

    @SuppressWarnings("unchecked")
    Plan plan(boolean restoreAll, boolean force) throws Exception {
        Plan p = new Plan();
        p.force = force;
        p.state = takenOver != null ? takenOver : loadState();
        Map<String, Object> files = (Map<String, Object>) p.state.get("files");
        Map<String, Object> st = (Map<String, Object>) p.state.get("settings");
        ownedFiles = files;
        p.recorded = new TreeMap<String, Object>(files);

        // files HMG-API owns must still be what it wrote (changed outside: settled below, once the mods' changes are known)
        Map<String, String> outside = new TreeMap<String, String>();
        for (Map.Entry<String, Object> e : files.entrySet()) {
            Map<String, Object> f = (Map<String, Object>) e.getValue();
            String live = md5(sys(e.getKey()));
            if (!live.equals(f.get("result")) && !force && !half(f)) outside.put(e.getKey(), live);
        }

        List<Mod> mods = restoreAll ? new ArrayList<Mod>() : mods();
        for (Mod m : mods) {
            problems.ctx = "mod " + m.id;
            try {
                Object list = m.patches.get("changes");
                if (!(list instanceof List)) continue;
                for (Object o : (List<Object>) list) {
                    Map<String, Object> c = (Map<String, Object>) o;
                    String part = (String) c.get("part");
                    if (part != null && !m.activeParts.contains(part)) continue;
                    Ch ch = new Ch();
                    ch.mod = m;
                    ch.c = c;
                    ch.type = String.valueOf(c.get("type"));
                    if ("bind".equals(ch.type)) {
                        String rel = String.valueOf(c.get("src")), target = String.valueOf(c.get("target")),
                                svc = String.valueOf(c.get("service"));
                        // src: a file in the mod's own folder (as the head unit sees it)
                        String src = "/data/hmgapi/mods/" + m.id + "/" + rel;
                        if (!new File(m.dir, rel).isFile() && !rel.contains("..")) problems.add(m.id + ": bind: no " + rel + " in the mod");
                        String why = bindRefused(src, target, svc);
                        if (why != null) problems.add(m.id + ": bind " + target + ": " + why);
                        else p.binds.put(src + " " + target + " " + svc, m.id);
                        continue;
                    }
                    if ("prop".equals(ch.type)) {
                        String key = String.valueOf(c.get("key"));
                        if (!key.startsWith("persist.") || !key.matches("[A-Za-z0-9._-]+")) {
                            problems.add(m.id + ": prop " + key + ": only persist.* properties can be set (they're kept in /data/property;"
                                    + " ro.* can't change, and build.prop edits aren't used for properties)");
                            continue;
                        }
                        if (criticalProp(key) != null) {
                            if (!allowedCritical("prop:" + key)) {
                                problems.add(m.id + ": prop " + key + ": " + criticalProp(key) + ", so it's refused (hmgapi.json"
                                        + " overrides.allow_critical \"prop:" + key + "\" allows it, at your own risk)");
                                continue;
                            }
                            out.add("WARNING: prop " + key + " can keep the unit from booting; setting it because overrides.allow_critical lists it");
                        }
                    }
                    if ("setting".equals(ch.type) || "prop".equals(ch.type)) {
                        String why = afterRefused(c);
                        if (why != null) {
                            problems.add(m.id + ": " + ch.type + " " + c.get("key") + ": " + why + ", and only the owner does that, in P."
                                    + " Without it the change is used from the next restart of the head unit");
                            continue;
                        }
                    }
                    if ("setting".equals(ch.type) && c.get("add") instanceof List) {
                        // a list setting (enabled_input_methods "a:b"): every mod's entries on top of the stock value
                        String k = c.get("namespace") + "/" + c.get("key");
                        String sep = c.containsKey("separator") ? String.valueOf(c.get("separator")) : ":";
                        if (!sep.matches("[:;,|]")) {
                            problems.add(m.id + ": setting " + k + ": separator is one of : ; , |");
                            continue;
                        }
                        Object[] prev = p.settings.get(k);
                        if (prev != null && !(prev[2] instanceof Map && ((Map<String, Object>) prev[2]).get("add") instanceof List)) {
                            problems.add("conflict: setting " + k + ": " + prev[1] + " sets it to " + prev[0] + ", " + m.id + " adds to it", "setting " + k);
                            continue;
                        }
                        List<String> entries = new ArrayList<String>();
                        if (prev != null) entries.addAll(java.util.Arrays.asList(String.valueOf(prev[0]).split(java.util.regex.Pattern.quote(sep))));
                        else {
                            Map<String, Object> was = (Map<String, Object>) st.get(k);
                            String base;
                            try {
                                base = was != null ? (was.get("stock") == null ? "" : String.valueOf(was.get("stock"))) : settingGet(k);
                            } catch (Unreadable x) {
                                String l = "WARNING: setting " + k + " isn't changed: " + x.getMessage() + ". Apply again once Android is up";
                                if (!out.contains(l)) out.add(l);
                                continue;
                            }
                            if (base != null && !base.isEmpty() && !"null".equals(base)) entries.addAll(java.util.Arrays.asList(base.split(java.util.regex.Pattern.quote(sep))));
                        }
                        for (Object x : (List<Object>) c.get("add")) if (!entries.contains(String.valueOf(x))) entries.add(String.valueOf(x));
                        StringBuilder v = new StringBuilder();
                        for (String x : entries) if (!x.isEmpty()) v.append(v.length() == 0 ? "" : sep).append(x);
                        p.settings.put(k, new Object[] { v.toString(), prev == null ? m.id : prev[1] + "," + m.id, c });
                        continue;
                    }
                    if ("setting".equals(ch.type) || "prop".equals(ch.type)) {
                        String k = "prop".equals(ch.type) ? "prop/" + c.get("key") : c.get("namespace") + "/" + c.get("key");
                        Object[] prev = p.settings.get(k);
                        if ("setting".equals(ch.type) && prev != null && prev[2] instanceof Map && ((Map<String, Object>) prev[2]).get("add") instanceof List) {
                            problems.add("conflict: setting " + k + ": " + prev[1] + " adds to it, " + m.id + " sets it to " + c.get("value"), "setting " + k);
                            continue;
                        }
                        String v = String.valueOf(c.get("value"));
                        if (prev != null && !prev[0].equals(v) && !prev[1].equals(m.id)) {
                            problems.add("conflict: setting " + k + ": " + prev[1] + " wants " + prev[0] + ", " + m.id + " wants " + v, "setting " + k);
                        }
                        p.settings.put(k, new Object[] { v, m.id, c });
                        continue;
                    }
                    String path = String.valueOf(c.get("path")).replace("{onebin}", onebin == null ? "" : onebin);
                    if (!systemPath(path)) {
                        problems.add(m.id + ": \"" + c.get("path") + "\" isn't a plain /system file path (letters, digits, . _ + - and /;"
                                + " no .. or //): a change's path must say plainly which file it is");
                        continue;
                    }
                    Target t = p.targets.get(path);
                    if (t == null) {
                        t = new Target();
                        t.path = path;
                        p.targets.put(path, t);
                    }
                    t.changes.add(ch);
                    t.mods.add(m.id);
                }
            } catch (RuntimeException x) {   // a malformed change (apply --own: the mod's problem, waiting for Apply)
                if (!ownOnly) throw x;
                problems.add(m.id + ": a change can't be read (" + x + ")");
            }
        }
        for (Map.Entry<String, String> o : outside.entrySet()) {
            problems.ctx = "path " + o.getKey();
            String why = rebaseWhy(o.getKey(), o.getValue(), (Map<String, Object>) files.get(o.getKey()), p.targets.get(o.getKey()));
            if (why == null) {
                problems.add(o.getKey() + ": changed outside HMG-API (expected " + ((Map<String, Object>) files.get(o.getKey())).get("result")
                        + ", found " + o.getValue() + "); run `engine status`, or apply --force to rebuild it anyway");
                continue;
            }
            // taken as found: built on again as a file HMG-API hasn't changed yet (its old backup replaced at apply)
            if (why.startsWith("the mods' changes merge")) p.rebasedFrom.put(o.getKey(), String.valueOf(((Map<String, Object>) files.get(o.getKey())).get("result")));
            files.remove(o.getKey());
            p.rebased.put(o.getKey(), o.getValue());
            out.add("rebase   " + o.getKey() + ": changed outside HMG-API (now " + o.getValue() + ", " + why + ")"
                    + (p.targets.containsKey(o.getKey()) ? "; the mods' changes go on it" : "; no mod changes it now, so HMG-API lets it go"));
        }
        rebaseAccept = p.rebased;
        for (String path : files.keySet()) {
            if (!p.targets.containsKey(path)) {
                Target t = new Target();
                t.path = path;
                t.restore = true;
                p.targets.put(path, t);
            }
        }
        for (String k : st.keySet()) if (!p.settings.containsKey(k)) p.settingsRestore.add(k);

        rm(stageDir);
        stageDir.mkdirs();
        List<String> skipped = new ArrayList<String>();
        for (Target t : p.targets.values()) {
            if (t.restore) {
                problems.ctx = "build " + t.path;
                restoreFrom(t, (Map<String, Object>) files.get(t.path));
                continue;
            }
            int before = problems.size();
            problems.ctx = "build " + t.path;   // what own() drops when it builds the file again
            try {
                build(t, (Map<String, Object>) files.get(t.path));
            } catch (RuntimeException | IOException x) {   // a mod's file missing (apply --own: that file's problem)
                if (!ownOnly) throw x;
                t.result = null;
                problems.add(t.path + ": can't be built (" + x + ")");
            }
            boolean opt = !t.changes.isEmpty();
            for (Ch ch : t.changes) opt &= ch.optional();
            if (opt && problems.size() > before) {
                // optional (e.g. a fix only for some stock versions): left out, the rest goes on
                List<String> why = new ArrayList<String>(problems.subList(before, problems.size()));
                problems.subList(before, problems.size()).clear();
                out.add("skip     " + t.path + " (optional, " + t.mods + "): " + why.get(0));
                skipped.add(t.path);
            }
        }
        // a merge built on a file that changed outside: only if HMG-API's own edits are gone from it (the whole file
        // put back, as a NEMESIS uninstall does). If building changes nothing, they're still in it, and its stock
        // can't be told apart from them.
        for (Map.Entry<String, String> r : p.rebasedFrom.entrySet()) {
            problems.ctx = "path " + r.getKey();
            Target t = p.targets.get(r.getKey());
            if (t != null && p.rebased.get(r.getKey()).equals(t.result)) {
                for (java.util.Iterator<String> it = out.iterator(); it.hasNext(); ) if (it.next().startsWith("rebase   " + r.getKey() + ":")) it.remove();
                problems.add(r.getKey() + ": changed outside HMG-API (expected " + r.getValue() + ", found " + t.result
                        + "), and HMG-API's own changes are still in it; run `engine status`, or apply --force to rebuild it anyway");
            }
        }
        problems.ctx = null;
        for (String path : skipped) {
            Map<String, Object> f = (Map<String, Object>) files.get(path);
            if (f == null) p.targets.remove(path);
            else {   // owned before, can't be built now: back to stock
                Target t = p.targets.get(path);
                t.restore = true;
                problems.ctx = "build " + path;
                restoreFrom(t, f);
                problems.ctx = null;
            }
        }
        // a damaged stock backup with no NEMESIS copy that fits: only that file waits (as it is, never
        // written from the bad copy, named in `engine status`); the rest of the plan goes on
        for (java.util.Iterator<Target> it = p.targets.values().iterator(); it.hasNext(); ) {
            Target t = it.next();
            if (t.held == null) continue;
            p.held.put(t.path, t.held);
            p.fix.put(t.path, t.fix);
            it.remove();
        }
        p.tight = tight(p);
        if (restoreAll) {
            Set<String> known = onRecord(p.state);
            for (String d : known) if (ours(d, addedFiles(p.state).keySet(), known)) p.back.add(d);
        }
        return p;
    }

    /**
     * A file going back to stock: where its stock bytes (and an app's stock odex) come from.
     * Each backup is checked against the md5 recorded when it was taken; a damaged one is
     * never written back (a short odex under a stock apk with no classes.dex: the app
     * crashes at every launch). A NEMESIS copy with the recorded md5 stands in, else that file
     * is left as it is (Target.held), saying which backup and what it should be.
     */
    void restoreFrom(Target t, Map<String, Object> f) throws IOException {
        t.stock = (String) f.get("stock");
        t.result = t.stock;
        t.app = Boolean.TRUE.equals(f.get("app"));
        t.stockMeta = f.get("stockMeta") instanceof Map ? (Map<String, Object>) f.get("stockMeta") : null;
        if (!"absent".equals(t.stock)) {
            t.baseline = stockCopy(t, t.path, t.stock);
            if (t.baseline == null) return;
        }
        // its own bytes recorded as stock: the firmware's, or left by an HMG-API whose record was wiped
        t.unvouched = Boolean.TRUE.equals(f.get("unvouched")) || (t.baseline != null && ownFeature(t.path, t.baseline));
        if (t.app) {
            String odex = t.path.replaceAll("\\.apk$", ".odex");
            t.odexStock = (String) f.get("odex");
            t.odexSrc = t.odexStock != null ? stockCopy(t, odex, t.odexStock) : wholeOdex(t, odex);
        }
    }

    /**
     * HMG-API's backup of a stock file if it has the md5 recorded for it, else a NEMESIS copy
     * that does (noted; a rebuild backs it up again); null if neither, with t held and why.
     */
    File stockCopy(Target t, String path, String md5) throws IOException {
        File b = backup(path);
        String have = md5(b);
        if (have.equals(md5)) return b;
        File nem = nemesisStock(path, Collections.singleton(md5));
        if (nem != null) {
            out.add("note     " + path + ": HMG-API's stock backup is " + ("absent".equals(have) ? "missing" : "damaged (" + have + ")")
                    + "; using the stock copy NEMESIS kept (" + nem.getParentFile().getName() + "), which has the recorded md5 " + md5);
            return nem;
        }
        hold(t, "HMG-API's stock backup " + b.getPath().substring(root.length()) + " is "
                + ("absent".equals(have) ? "missing" : "damaged (md5 " + have + ")") + ", not the stock file recorded (md5 " + md5
                + "), and no NEMESIS copy has it, so it's never written from it", b, md5);
        return null;
    }

    /**
     * An app's odex backup from before HMG-API recorded its md5: a Dalvik odex ("dey\n" and
     * its header's opt section) must be as long as its header says; a short one (a cut-off
     * copy) is refused. Anything else can't be told apart, so it's used as before.
     */
    File wholeOdex(Target t, String odex) throws IOException {
        File b = backup(odex);
        if (!b.isFile()) {
            hold(t, "HMG-API's backup of the stock odex " + b.getPath().substring(root.length())
                    + " is missing, so the stock app (which has no code of its own) can't be put back", b, null);
            return null;
        }
        byte[] h = new byte[40];
        InputStream in = new FileInputStream(b);
        int n;
        try {
            n = in.read(h);
        } finally {
            in.close();
        }
        if (n == 40 && h[0] == 'd' && h[1] == 'e' && h[2] == 'y' && h[3] == '\n') {
            long optOff = le32(h, 24), optLen = le32(h, 28);
            if (b.length() < optOff + optLen) {
                hold(t, "HMG-API's backup of the stock odex " + b.getPath().substring(root.length()) + " is cut short ("
                        + b.length() + " bytes, its header says " + (optOff + optLen) + "), so the stock app can't be put back", b, null);
                return null;
            }
        }
        return b;
    }

    /**
     * A file left as it is (a damaged stock backup, no NEMESIS copy that fits): why, and what the
     * owner can do, shown by the apply's warning and by `engine status` until it's fixed.
     */
    void hold(Target t, String why, File backup, String md5) {
        t.held = why;
        t.fix = "copy " + (md5 != null ? "the stock file (md5 " + md5 + ")" : "the stock odex this app came with") + " to "
                + backup.getPath().substring(root.length()) + ", then run `engine apply`: it's checked before it's used, and the"
                + " file is built or put back. No copy at hand? Open an issue at https://github.com/Open-HMG/HMG-API/issues/new/choose"
                + " with this line, your car and its head unit software version. Until then the file stays as it is and works as"
                + " before, and an uninstall stops before removing HMG-API";
    }

    static long le32(byte[] b, int at) {
        return (b[at] & 0xffL) | (b[at + 1] & 0xffL) << 8 | (b[at + 2] & 0xffL) << 16 | (b[at + 3] & 0xffL) << 24;
    }

    /** live md5s taken as found this plan (Plan.rebased), for build() */
    Map<String, String> rebaseAccept = new TreeMap<String, String>();

    /**
     * change types files.json records per file ("changes": mod, its patch set, the change), so apply
     * --own can build a file it shares with the mods from the mods' changes as last applied (Plan.own).
     * Not the ones that need more of the mod than the change (deltas, recipes, apps, audio effects).
     */
    static final Set<String> RECORDED = new LinkedHashSet<String>(java.util.Arrays.asList("lines", "props", "codecs", "add"));

    /** change types that edit whatever file is there (merged, keeping every other line) */
    static final Set<String> MERGES = new LinkedHashSet<String>(java.util.Arrays.asList("lines", "props", "codecs", "effects"));

    /**
     * A file HMG-API changed was changed since by something else (a NEMESIS package
     * installed or uninstalled, an update): why it can be built on as found, or null.
     * Changes that merge onto any file ("stock": "any") always can; exact ones only if
     * the file is now a stock the mods accept, the stock HMG-API recorded, or a stock
     * copy NEMESIS keeps.
     */
    @SuppressWarnings("unchecked")
    String rebaseWhy(String path, String live, Map<String, Object> owned, Target t) throws IOException {
        // gone, as before HMG-API added it (another package's uninstall deleted it): stock again, safe to build on
        if ("absent".equals(live)) return "absent".equals(owned.get("stock")) ? "not there, as before HMG-API added it" : null;
        if (t != null && !t.changes.isEmpty()) {
            boolean merge = true;
            for (Ch ch : t.changes) merge &= MERGES.contains(ch.type) && "any".equals(ch.c.get("stock"));
            if (merge) return "the mods' changes merge onto any version of it";
        }
        if (live.equals(owned.get("stock"))) return "the stock HMG-API started from";
        if (t != null) {
            Set<String> accepted = new LinkedHashSet<String>();
            for (Ch ch : t.changes) {
                Object st = ch.c.get("stock");
                if (st instanceof String && !"any".equals(st)) accepted.add((String) st);
                else if (st instanceof List) for (Object o : (List<Object>) st) accepted.add(String.valueOf(o));
                accepted.addAll(setStock(ch.mod, path));
            }
            if (accepted.contains(live)) return "a stock version the mods accept";
        }
        if (nemesisStock(path, java.util.Collections.singleton(live)) != null) return "the stock copy a NEMESIS package keeps";
        return null;
    }

    /** the NEMESIS package that keeps a backup of this path (or marks it absent before it): its folder name, or null */
    String nemesisPackageOf(String path) {
        File[] pkgs = new File(root + "/data/nemesis/backup").listFiles();
        if (pkgs == null) return null;
        java.util.Arrays.sort(pkgs);
        for (File pkg : pkgs) if (pkg.isDirectory() && hasBackupOf(pkg, path, 4)) return pkg.getName();
        return null;
    }

    boolean hasBackupOf(File dir, String path, int depth) {
        File[] fs = dir.listFiles();
        if (fs == null || depth < 0) return false;
        for (File f : fs) {
            if (f.isDirectory() ? hasBackupOf(f, path, depth - 1) : backupName(f.getName(), path)) return true;
        }
        return false;
    }

    /**
     * Whether a file in a NEMESIS package's backup folder is (or marks) this path. Each
     * package names its own: x.so, x.so.absent (absent before), perm.<x>.xml,
     * featurexml.<onebin>.cfg for /system/onebin/<onebin>/featurexml.cfg.
     */
    static boolean backupName(String n, String path) {
        String name = new File(path).getName();
        if (n.endsWith(".absent")) n = n.substring(0, n.length() - 7);
        if (n.equals(name) || n.endsWith("." + name) || n.startsWith(name)) return true;
        int dot = name.lastIndexOf('.');
        String parent = new File(path).getParentFile() == null ? "" : new File(path).getParentFile().getName();
        return dot > 0 && !parent.isEmpty() && n.equals(name.substring(0, dot) + "." + parent + name.substring(dot));
    }

    // ------------------------------------------------------------------ build

    /** Files the unit can't boot (or HMG-API can't run) without. */
    static final String[] CRITICAL = {
        // the shell and the linker; the daemons init starts that Android can't come up without, most of
        // them before the zygote, where the boot guard can't see them: servicemanager (no binder service
        // resolves without it), surfaceflinger (no display, the boot never completes), vold, installd and
        // dexopt (apps), netd and mediaserver (system_server hangs without them, or without its audio);
        // e2fsck, which init's mount_all runs on every partition the fstab marks `check`, /data included
        // (on the US EV6 260507 also /cache, /storage/upgrade and the navi ones). logwrapper: that build's
        // fs_mgr runs e2fsck through the liblogwrap library, not this binary, and no .rc there names it;
        // kept for builds whose init.rc runs a command through it (harmless where none does). Not here:
        // keystore, drmserver, debuggerd, which Android 4.4 boots without.
        "/system/bin/linker", "/system/bin/sh", "/system/bin/mksh", "/system/bin/toolbox", "/system/bin/servicemanager",
        "/system/bin/vold", "/system/bin/surfaceflinger", "/system/bin/dexopt", "/system/bin/installd",
        "/system/bin/netd", "/system/bin/mediaserver", "/system/bin/logwrapper", "/system/bin/e2fsck",
        // what the zygote, system_server and surfaceflinger load
        "/system/lib/libc.so", "/system/lib/libdl.so", "/system/lib/libm.so", "/system/lib/libstdc++.so", "/system/lib/liblog.so",
        "/system/lib/libcutils.so", "/system/lib/libutils.so", "/system/lib/libbinder.so", "/system/lib/libdvm.so",
        "/system/lib/libandroid_runtime.so", "/system/lib/libnativehelper.so", "/system/lib/libselinux.so",
        "/system/lib/libz.so", "/system/lib/libcrypto.so", "/system/lib/libssl.so", "/system/lib/libicuuc.so",
        "/system/lib/libicui18n.so", "/system/usr/icu/icudt51l.dat", "/system/lib/libgui.so", "/system/lib/libui.so",
        "/system/lib/libEGL.so", "/system/lib/libGLESv2.so", "/system/lib/libhardware.so", "/system/lib/libsqlite.so",
        "/system/lib/libexpat.so",   // and what these and the programs above link: BootLibs
        "/system/framework/framework-res.apk",
        // system_server and the package manager: the settings provider, every app's permission groups
        "/system/priv-app/SettingsProvider.apk", "/system/priv-app/SettingsProvider.odex", "/system/etc/permissions/platform.xml",
        "/system/etc/init.sh", "/system/etc/mkshrc",
    };
    /** Folders whose every file is boot-critical: the hardware modules and the GPU's EGL drivers. */
    static final String[] CRITICAL_DIRS = { "/system/lib/hw/", "/system/lib/egl/" };
    /** Property prefixes a mod can't set (build.prop keys, live props) without overrides.allow_critical. */
    static final String[] CRITICAL_PROPS = { "ro.", "dalvik.", "persist.sys.dalvik." };

    /** A /system/vendor/lib path as the /system/lib one it stands in for: Android looks in /system/vendor/lib first. */
    static String asSystemLib(String path) {
        return path.startsWith("/system/vendor/lib/") ? "/system/lib/" + path.substring("/system/vendor/lib/".length()) : path;
    }

    /** Whether the unit needs this file to boot (CRITICAL, CRITICAL_DIRS, the boot class path); BootLibs has the rest of the libraries. */
    static boolean critical(String path) {
        path = asSystemLib(path);
        for (String x : CRITICAL) if (x.equals(path)) return true;
        for (String d : CRITICAL_DIRS) if (path.startsWith(d)) return true;
        for (String j : BOOT_JARS) {
            if (path.equals("/system/framework/" + j + ".jar") || path.equals("/system/framework/" + j + ".odex")) return true;
        }
        return false;
    }

    /** Why a property can keep the unit from booting, or null if it can't. */
    static String criticalProp(String key) {
        if (key.startsWith("ro.")) return "ro.* properties set how the firmware identifies and boots itself";
        if (key.startsWith("dalvik.") || key.startsWith("persist.sys.dalvik.")) {
            return "dalvik.* and persist.sys.dalvik.* properties set how Dalvik starts (persist.sys.dalvik.vm.lib picks the runtime;"
                    + " a wrong one and no app starts)";
        }
        return null;
    }
    /** Boot class path jars (and their odex): Dalvik won't start without them intact. */
    static final String[] BOOT_JARS = { "core", "conscrypt", "okhttp", "core-junit", "bouncycastle", "ext", "framework",
        "framework2", "telephony-common", "voip-common", "mms-common", "android.policy", "services", "apache-xml",
        "webviewchromium", "automotive" };
    /**
     * HMG-API's installer owns these; a mod changing them would fight it. app_process.real is
     * the zygote binary under NEMESIS 1.17's LivePatch script, where HMG-API's wrapper goes then.
     */
    static final String[] HMGAPI_OWNED = { "/system/bin/app_process", "/system/bin/app_process.real", "/system/bin/app_process.hmgapi-stock",
        "/system/bin/hmgapid", "/system/bin/lpatch", "/system/lib/libhmgapi_hook.so", "/system/framework/hmgapi-hook.jar",
        "/system/etc/install-recovery.sh", "/system/etc/qb_runtime.sh" };

    /** null if mods may change this file this way, else why not. */
    @SuppressWarnings("unchecked")
    /**
     * A mod's file path: a plain /system path, so the plan shows the real file and the
     * checks on HMG-API's own and boot-critical files (exact paths) can't be stepped
     * around (/system/bin/../bin/app_process), and nothing a shell would read specially.
     */
    static boolean systemPath(String path) {
        return path.matches("/system/[A-Za-z0-9._+-]+(/[A-Za-z0-9._+-]+)*") && !path.contains("/../") && !path.endsWith("/..")
                && !path.contains("/./") && !path.endsWith("/.");
    }

    String guard(Target t, Map<String, Object> owned) throws IOException {
        for (String x : HMGAPI_OWNED) if (x.equals(t.path)) return t.path + ": belongs to HMG-API's own install; mods can't change it";
        for (Ch ch : t.changes) {
            Object mode = ch.c.get("mode");
            if (mode == null) continue;
            String ms = String.valueOf(mode);
            if (!ms.matches("0?[0-7]{3}")) {
                return t.path + ": " + ch.mod.id + ": mode " + ms + " (only plain modes like 644 or 755: no setuid, setgid or sticky bits)";
            }
        }
        if (t.path.equals("/system/build.prop")) {
            for (Ch ch : t.changes) {
                if (!"props".equals(ch.type)) {
                    return t.path + ": " + ch.mod.id + " uses a \"" + ch.type + "\" change; build.prop only takes \"props\" (key edits),"
                            + " because a broken build.prop can keep the unit from booting";
                }
                List<String> keys = new ArrayList<String>();
                Object set = ch.c.get("set"), rm = ch.c.get("remove");
                if (set instanceof Map) keys.addAll(((Map<String, Object>) set).keySet());
                if (rm instanceof List) for (Object k : (List<Object>) rm) keys.add(String.valueOf(k));
                for (String k : keys) {
                    String why = criticalProp(k);
                    if (why != null && !allowedCritical(t.path + ":" + k)) {
                        return t.path + ": " + ch.mod.id + " changes " + k + "; " + why + ", so they're refused"
                                + " (hmgapi.json overrides.allow_critical \"" + t.path + ":" + k + "\" allows it, at your own risk)";
                    }
                    if (why != null) out.add("WARNING: " + t.path + ": " + k + " can keep the unit from booting; changing it because overrides.allow_critical lists it");
                    if (!k.matches("[A-Za-z0-9._-]+")) return t.path + ": " + ch.mod.id + ": \"" + k + "\" isn't a property name";
                }
                if (set instanceof Map) {
                    for (Object v : ((Map<String, Object>) set).values()) {
                        String sv = String.valueOf(v);
                        if (sv.indexOf('\n') >= 0 || sv.indexOf('\r') >= 0) return t.path + ": " + ch.mod.id + ": a value with a line break";
                    }
                }
            }
            return null;
        }
        boolean critical = critical(t.path), linked = !critical && linkedAtBoot(t.path, owned),
                hides = !critical && !linked && hidesSystemLib(t.path, owned);
        if (!critical && !linked && !hides) return null;
        if (allowedCritical(t.path)) {
            out.add("WARNING: " + t.path + " is boot-critical; changing it because overrides.allow_critical lists it");
            return null;
        }
        if (linked && patchesStock(t)) {
            out.add("WARNING: " + t.path + " is boot-critical; " + t.mods + " patches the exact stock file it was made for, so it may");
            return null;
        }
        String why = t.path + ": " + (hides ? "Android would use this new file instead of " + asSystemLib(t.path) : "the unit needs this file to boot")
                + ", so mods can't change it (hmgapi.json overrides.allow_critical lists paths allowed anyway, at your own risk)";
        if (owned != null && md5(sys(t.path)).equals(owned.get("result"))) {
            t.refused = why;   // already on the unit (from before this check, say), and it starts: only a new version is refused (build)
            return null;
        }
        return why;
    }

    Set<String> bootLibs;            // BootLibs.linked, read when a mod first changes a stock library
    Map<String, Object> ownedFiles;  // files.json's files, for hidesSystemLib

    /** Whether the zygote, system_server or a program init starts loads this library (BootLibs); never one HMG-API added. */
    boolean linkedAtBoot(String path, Map<String, Object> owned) {
        String lib = asSystemLib(path);
        if (BootLibs.FIXED.contains(lib)) return true;
        if (!lib.startsWith("/system/lib/") || lib.indexOf('/', 12) >= 0 || addedHere(path, owned)) return false;
        if (bootLibs == null) bootLibs = BootLibs.linked(root);
        return bootLibs.contains(lib);
    }

    /** Whether this is a new file in /system/vendor/lib with the name of a stock one in /system/lib. */
    @SuppressWarnings("unchecked")
    boolean hidesSystemLib(String path, Map<String, Object> owned) {
        String lib = asSystemLib(path);
        return !lib.equals(path) && lib.indexOf('/', 12) < 0 && addedHere(path, owned)
                && !addedHere(lib, ownedFiles == null ? null : (Map<String, Object>) ownedFiles.get(lib));
    }

    /** not a stock file of this unit: HMG-API added it, or it isn't there */
    boolean addedHere(String path, Map<String, Object> owned) {
        return owned != null ? "absent".equals(owned.get("stock")) : !sys(path).isFile();
    }

    /** Whether every change to this file is a patch made for stock bytes it names, not a whole new file, and all can still read it. */
    static boolean patchesStock(Target t) {
        for (Ch ch : t.changes) {
            if (!("recipe".equals(ch.type) || "delta".equals(ch.type)) || "any".equals(ch.c.get("stock"))) return false;
        }
        String mode = modeOf(t);
        return mode == null || (Integer.parseInt(mode, 8) & 0444) == 0444;
    }

    /** whether every change to it adds a file, and all the same bytes */
    static boolean sameAdds(Target t) throws IOException {
        String md5 = null;
        for (Ch ch : t.changes) {
            if (!"add".equals(ch.type)) return false;
            String m = md5(new File(ch.src("src")));
            if (md5 != null && !m.equals(md5)) return false;
            md5 = m;
        }
        return true;
    }

    /** the "mode" a target's changes give it (the first that gives one), or null */
    static String modeOf(Target t) {
        for (Ch ch : t.changes) if (ch.c.get("mode") != null) return String.valueOf(ch.c.get("mode"));
        return null;
    }

    @SuppressWarnings("unchecked")
    boolean allowedCritical(String what) {
        Object o = hmgapi.get("overrides");
        if (!(o instanceof Map)) return false;
        Object l = ((Map<String, Object>) o).get("allow_critical");
        return l instanceof List && ((List<Object>) l).contains(what);
    }

    @SuppressWarnings("unchecked")
    void build(Target t, Map<String, Object> owned) throws Exception {
        String refused = guard(t, owned);
        if (refused != null) {
            problems.add(refused);
            return;
        }
        File live = sys(t.path);
        // the stock original
        Set<String> accepted = new LinkedHashSet<String>();
        boolean any = false;
        for (Ch ch : t.changes) {
            Object s = ch.c.get("stock");
            if ("any".equals(s)) any = true;
            else if (s instanceof String) accepted.add((String) s);
            else if (s instanceof List) for (Object o : (List<Object>) s) accepted.add(String.valueOf(o));
            accepted.addAll(setStock(ch.mod, t.path));
            if ("app".equals(ch.type)) t.app = true;
        }
        if (owned != null) {
            t.stock = (String) owned.get("stock");
            t.stockMeta = owned.get("stockMeta") instanceof Map ? (Map<String, Object>) owned.get("stockMeta") : null;
            t.unvouched = Boolean.TRUE.equals(owned.get("unvouched"));
            if (!"absent".equals(t.stock)) {
                // rebuilt from the backup only if it's still the stock file recorded (a NEMESIS copy that is stands in)
                t.baseline = stockCopy(t, t.path, t.stock);
                if (t.baseline == null) return;
                t.newBackup = !t.baseline.equals(backup(t.path));
            }
        } else {
            String m = md5(live);
            if ("absent".equals(m)) {
                boolean allAdd = true;
                for (Ch ch : t.changes) if (!"add".equals(ch.type)) allAdd = false;
                if (!allAdd) {
                    problems.add(t.path + ": not on this head unit, but " + t.mods + " change it");
                    return;
                }
                t.stock = "absent";
            } else if (recordLost() && ownFeature(t.path, live)) {
                t.stock = "absent";   // HMG-API's own, from before /data was wiped: not there without it
                out.add("note     " + t.path + ": HMG-API's own feature file from before /data was wiped; an uninstall removes it");
            } else if (any || accepted.contains(m) || m.equals(rebaseAccept.get(t.path)) || overrideAccepts(t.path, m)) {
                t.stock = m;
                t.baseline = live;
                t.newBackup = true;
                t.unvouched = recordLost() && !accepted.contains(m);
                if (t.unvouched) out.add("WARNING: " + t.path + ": /data was wiped while HMG-API was on /system, so this file may still have"
                        + " changes from before. HMG-API builds on it as found; " + FIRMWARE_BACK);
            } else {
                File nem = nemesisStock(t.path, accepted);
                if (nem != null) {
                    t.stock = md5(nem);
                    t.baseline = nem;
                    t.newBackup = true;
                    out.add("note     " + t.path + ": live file isn't stock (" + m + "); using the stock copy NEMESIS kept ("
                            + nem.getParentFile().getName() + "). Uninstall that NEMESIS package, or HMG-API takes this file over.");
                } else {
                    // a mod installed anyway with no set for this unit: say so, not "a NEMESIS package"
                    Set<String> needSet = new LinkedHashSet<String>();
                    for (Ch ch : t.changes) if (noSet.contains(ch.mod.id) && ch.c.get("stock") == null) needSet.add(ch.mod.id);
                    if (!needSet.isEmpty()) {
                        String who = needSet.size() == 1 ? needSet.iterator().next() : needSet.toString();
                        problems.add(t.path + ": " + who + (needSet.size() == 1 ? " has" : " have") + " no patch set for this head unit ("
                                + product + "), and this change is made for another build's stock file; turn " + who
                                + " off, or install a version made for this car.");
                        return;
                    }
                    boolean allAdd = true;
                    for (Ch ch : t.changes) allAdd &= "add".equals(ch.type);
                    String pkg = nemesisPackageOf(t.path);
                    String from = pkg != null ? "the NEMESIS package " + pkg + " changed it: uninstall " + pkg + " in NEMESIS Manager first"
                            : "if a NEMESIS package put it there, uninstall that package first";
                    // /data wiped since: most likely the mods' own change from before, whose stock file is gone with it
                    if (pkg == null && recordLost()) {
                        problems.add(t.path + (allAdd ? ": already on the head unit (" + m + "), but " + t.mods + " add it"
                                : ": not the stock file " + t.mods + " expect (found " + m + ", accepted " + accepted + ")")
                                + "; /data was wiped (a factory reset?) while HMG-API was on /system, so a mod may have left it there: "
                                + FIRMWARE_BACK + ", then install HMG-API again. Or turn " + t.mods + " off so the other mods apply.");
                        return;
                    }
                    if (allAdd) {
                        problems.add(t.path + ": already on the head unit (" + m + "), but " + t.mods + " add it; " + from
                                + ", or turn " + t.mods + " off so the other mods apply.");
                    } else {
                        problems.add(t.path + ": not the stock file " + t.mods + " expect (found " + m + ", accepted "
                                + accepted + "); " + from + ". hmgapi.json overrides.accept_baseline can accept it at your own risk.");
                    }
                    return;
                }
            }
        }
        // a file with a stock copy keeps that copy's mode, owner and label (targetMeta); a new one in
        // /system/bin or /system/xbin would get 644 and not run, so its mod has to say the mode
        if ("absent".equals(t.stock) && (t.path.startsWith("/system/bin/") || t.path.startsWith("/system/xbin/")) && modeOf(t) == null) {
            problems.add(t.path + ": " + t.changes.get(0).mod.id + ": a new file in /system/bin or /system/xbin needs a \"mode\" (\"755\" for a program)");
            return;
        }
        // what may be combined: adds of the same bytes always (two mods asking the same feature), whatever is there now
        List<Ch> excl = new ArrayList<Ch>();
        boolean same = sameAdds(t);
        for (Ch ch : t.changes) {
            boolean replace = "add".equals(ch.type) && !"absent".equals(t.stock) && !same;
            if ("delta".equals(ch.type) || "app".equals(ch.type) || replace) excl.add(ch);
        }
        if (!excl.isEmpty()) {
            Mod owner = excl.get(excl.size() - 1).mod;   // within one mod the last active one wins
            for (Ch ch : t.changes) {
                if (ch.mod != owner) {
                    problems.add("conflict: " + t.path + ": " + owner.id + " replaces the whole file (" + excl.get(excl.size() - 1).type
                            + "), so " + ch.mod.id + " can't change it too");
                    return;
                }
            }
            Ch win = excl.get(excl.size() - 1);
            t.changes = new ArrayList<Ch>(Collections.singletonList(win));
        } else {
            // two mods adding the same new file: only if the bytes are the same
            String addMd5 = null;
            Ch first = null;
            for (Ch ch : t.changes) {
                if (!"add".equals(ch.type)) continue;
                String m = md5(new File(ch.src("src")));
                if (first == null) { first = ch; addMd5 = m; }
                else if (!m.equals(addMd5)) {
                    problems.add("conflict: " + t.path + ": " + first.mod.id + " and " + ch.mod.id + " add different files");
                    return;
                }
            }
        }

        File stage = new File(stageDir, t.path.replace('/', '_'));
        File work = new File(stageDir, t.path.replace('/', '_') + ".work");
        if (t.baseline == null) work.delete();
        else copy(t.baseline, work);
        Map<String, String[]> props = new LinkedHashMap<String, String[]>();   // key -> {value or null, mod}
        Map<String, String[]> lines = new LinkedHashMap<String, String[]>();   // line -> {op, mod}
        Map<String, Object[]> codecs = new LinkedHashMap<String, Object[]>();   // codec name -> {{kind, mime} or null (remove), mod}
        Map<String, String[]> effects = new LinkedHashMap<String, String[]>();   // "library <name>" / "effect <name>" -> {value, mod}
        Map<String, String> effectsOff = AudioEffects.off(this);
        for (Ch ch : t.changes) {
            String type = ch.type;
            if ("add".equals(type)) {
                File src = new File(ch.src("src"));
                String blank = src.isFile() ? Packages.blank(src) : null;
                if (blank != null && !Packages.asSigned(ch.mod.dir, src)) {
                    problems.add(t.path + ": " + ch.mod.id + "'s " + src.getName() + " is " + blank + " (a power cut after its install can do that):"
                            + " install the mod again, or turn it off or remove it so the other mods apply");
                    return;
                }
                copy(src, work);
            } else if ("props".equals(type)) {
                Map<String, Object> set = (Map<String, Object>) ch.c.get("set");
                if (set != null) for (Map.Entry<String, Object> e : set.entrySet()) mergeKey(props, t.path, e.getKey(), String.valueOf(e.getValue()), ch.mod.id);
                List<Object> rm = (List<Object>) ch.c.get("remove");
                if (rm != null) for (Object k : rm) mergeKey(props, t.path, String.valueOf(k), null, ch.mod.id);
            } else if ("codecs".equals(type)) {
                List<Object> rm = (List<Object>) ch.c.get("remove"), ad = (List<Object>) ch.c.get("add");
                if (rm != null) for (Object x : rm) mergeCodec(codecs, t.path, String.valueOf(x), null, ch.mod.id);
                if (ad != null) {
                    for (Object x : ad) {
                        Map<String, Object> e = x instanceof Map ? (Map<String, Object>) x : null;
                        String name = e == null ? null : (String) e.get("name"), mime = e == null ? null : (String) e.get("type");
                        String kind = e == null ? null : String.valueOf(e.containsKey("kind") ? e.get("kind") : "decoder");
                        if (name == null || mime == null || !name.matches(CODEC) || !mime.matches("[a-z0-9.+/-]+")
                                || !("decoder".equals(kind) || "encoder".equals(kind))) {
                            problems.add(t.path + ": " + ch.mod.id + ": a codec to add needs name, type (mime) and kind decoder|encoder");
                            return;
                        }
                        mergeCodec(codecs, t.path, name, new String[] { kind, mime }, ch.mod.id);
                    }
                }
            } else if ("effects".equals(type)) {
                if (effectsOff.containsKey(ch.mod.id)) {
                    out.add("note     " + t.path + ": " + ch.mod.id + "'s audio effects are off (" + effectsOff.get(ch.mod.id)
                            + "); `hmgapid engine audio-effects on` turns them back on");
                    continue;
                }
                Set<String> own = AudioEffects.adds(ch.mod.patches, ch.mod.activeParts);
                String bad = AudioEffects.declare(new LinkedHashMap<String, String[]>(), t.path, ch.c, ch.mod.id, own, problems);   // well-formed?
                if (bad != null) {
                    problems.add(t.path + ": " + ch.mod.id + ": " + bad);
                    return;
                }
                String missing = effectsInPlaceOnly ? AudioEffects.notInPlace(this, ch.mod, ch.c) : null;
                if (missing != null) {
                    out.add("note     " + t.path + ": " + ch.mod.id + "'s audio effects left out: " + missing + " isn't on the unit as the mod has it (not applied)");
                    continue;
                }
                // its libraries test-loaded first: one that crashes never reaches the audio server
                String crashed = AudioEffects.tryLoad(this, ch.mod, ch.c);
                if (crashed != null) {
                    out.add("warning  " + t.path + ": " + ch.mod.id + "'s audio effects left out and turned off" + (planOnly ? " at the apply: " : ": ") + crashed
                            + " (installing the mod again tries them again)");
                    continue;
                }
                AudioEffects.declare(effects, t.path, ch.c, ch.mod.id, own, problems);
            } else if ("lines".equals(type)) {
                for (String op : new String[] { "comment", "uncomment", "add", "remove" }) {
                    List<Object> l = (List<Object>) ch.c.get(op);
                    if (l != null) for (Object x : l) mergeLine(lines, t.path, String.valueOf(x), op, ch.mod.id);
                }
            } else if ("recipe".equals(type)) {
                File next = new File(work.getPath() + ".r");
                Run r = exec(lpatch, "apply", ch.src("recipe"), work.getPath(), next.getPath());
                if (r.code != 0 || !next.isFile()) {
                    problems.add((t.mods.size() > 1 ? "conflict: " : "") + t.path + ": " + ch.mod.id + "'s recipe doesn't fit"
                            + (t.mods.size() > 1 ? " (another mod changed the same bytes)" : "") + ": " + r.text.trim());
                    return;
                }
                if (!next.renameTo(work)) throw new IOException("rename " + next);
            } else if ("delta".equals(type)) {
                File next = new File(work.getPath() + ".d");
                String why = "";
                boolean fit = false;
                for (String d : ch.srcs("delta")) {
                    Run r = exec(lpatch, "delta", d, work.getPath(), next.getPath());
                    if (r.code == 0 && next.isFile()) { fit = true; break; }
                    why = r.text.trim();
                }
                if (!fit) {
                    problems.add(t.path + ": " + ch.mod.id + "'s delta doesn't fit: " + why);
                    return;
                }
                if (!next.renameTo(work)) throw new IOException("rename " + next);
            } else if ("app".equals(type)) {
                // delta from the stock odex -> classes.dex, added to the stock apk. The stock
                // odex: HMG-API's backup, else the live one, a staged copy, or a NEMESIS backup
                // (lpatch only builds from the exact stock bytes, so trying each is safe)
                String odexPath = t.path.replaceAll("\\.apk$", ".odex");
                List<File> odexes = new ArrayList<File>();
                String bad = null, rec = null;
                if (owned != null) {
                    // the live odex is HMG-API's dexopt output now, never stock. A backup that isn't the
                    // recorded md5 is left out; NEMESIS's copies stand in (backed up again at apply)
                    rec = (String) owned.get("odex");
                    String have = md5(backup(odexPath));
                    if (rec == null || rec.equals(have)) odexes.add(backup(odexPath));
                    else bad = "HMG-API's backup of the stock odex is " + ("absent".equals(have) ? "missing" : "damaged (" + have + ")")
                            + ", recorded " + rec;
                } else {
                    odexes.add(sys(odexPath));
                    odexes.add(new File(stockDir, odexPath));
                }
                odexes.addAll(nemesisCopies(odexPath));
                File dex = new File(stageDir, t.path.replace('/', '_') + ".dex");
                String why = bad != null ? bad + ", and no NEMESIS copy fits" : "no stock odex found";
                t.odexSrc = null;
                for (String d : ch.srcs("delta")) {
                    for (File odex : odexes) {
                        if (!odex.isFile()) continue;
                        Run r = exec(lpatch, "delta", d, odex.getPath(), dex.getPath());
                        if (r.code == 0 && dex.isFile()) { t.odexSrc = odex; break; }
                        if (bad == null) why = r.text.trim();
                    }
                    if (t.odexSrc != null) break;
                }
                if (t.odexSrc == null && bad != null) {
                    hold(t, bad + ", and no NEMESIS copy fits; " + ch.mod.id + "'s app delta needs the stock odex", backup(odexPath), rec);
                    return;
                }
                if (t.odexSrc == null) {
                    problems.add(t.path + ": " + ch.mod.id + "'s app delta doesn't fit this app's stock odex: " + why);
                    return;
                }
                t.odexStock = md5(t.odexSrc);   // lpatch built from it, so these are the stock bytes: recorded with the backup
                File next = new File(work.getPath() + ".a");
                Run r = exec(lpatch, "zipadd", work.getPath(), dex.getPath(), next.getPath());
                if (r.code != 0 || !next.isFile()) {
                    problems.add(t.path + ": can't add classes.dex to the stock apk: " + r.text.trim());
                    return;
                }
                if (!next.renameTo(work)) throw new IOException("rename " + next);
            } else {
                problems.add(t.path + ": " + ch.mod.id + ": unknown change type " + type);
                return;
            }
        }
        if (!props.isEmpty()) {
            List<String> before = work.isFile() ? lines(work) : new ArrayList<String>();
            editProps(work, props);
            String bad = propsKept(before, lines(work), props.keySet());
            if (bad != null) {
                problems.add(t.path + ": the props edit would lose other lines (" + bad + "); nothing changed");
                return;
            }
        }
        if (!lines.isEmpty()) if (!editLines(work, lines, t.path)) return;
        if (!codecs.isEmpty()) {
            if (!work.isFile()) {
                problems.add(t.path + ": codec changes need the file");
                return;
            }
            write(work, editCodecs(read(work), codecs));
        }
        if (!effects.isEmpty()) {
            if (!work.isFile()) {
                problems.add(t.path + ": audio effects need the file");
                return;
            }
            String[] r = AudioEffects.edit(read(work), effects);
            if (r[1] != null) {
                problems.add(t.path + ": " + r[1]);
                return;
            }
            write(work, r[0]);
        }
        if (!work.isFile()) {
            t.exists = false;
            t.result = "absent";
            return;
        }
        if (!work.renameTo(stage)) throw new IOException("rename " + work);
        t.stage = stage;
        t.exists = true;
        t.result = md5(stage);
        // a mod's expected results (patches.json "expect", per set): a rebuilt file
        // whose name is listed must come out as one of its md5s
        for (Ch ch : t.changes) {
            Set<String> want = listed(ch.mod, "expect", t.path);
            if (!want.isEmpty() && !want.contains(t.result)) {
                problems.add(t.path + ": " + ch.mod.id + " built " + t.result + ", not the expected result " + want + "; nothing changed");
                t.result = null;
                return;
            }
        }
        if (t.refused != null && !t.result.equals(owned.get("result"))) {
            problems.add(t.refused);
            t.result = null;
        } else if (t.refused != null) {
            out.add("WARNING: " + t.path + " is boot-critical; " + t.mods + "'s change is already on this unit, so it stays as it is");
        }
    }

    /** md5s that a mod's per-set list ("stock" or "expect" in patches.json) gives this file's name. */
    Set<String> listed(Mod m, String key, String path) throws IOException {
        Set<String> s = new LinkedHashSet<String>();
        Object sf = m.patches.get(key);
        if (sf == null) return s;
        File f = new File(m.dir, String.valueOf(sf).replace("{set}", m.set));
        if (!f.isFile()) return s;
        String name = new File(path).getName();
        for (String l : read(f).split("\n")) {
            String[] w = l.trim().split("\\s+");
            if (w.length >= 2 && w[0].equals(name)) s.add(w[1]);
        }
        return s;
    }

    void mergeKey(Map<String, String[]> props, String path, String key, String value, String mod) {
        String[] prev = props.get(key);
        if (prev != null && !eq(prev[0], value) && !prev[1].equals(mod)) {
            problems.add("conflict: " + path + ": " + key + ": " + prev[1] + " wants " + prev[0] + ", " + mod + " wants " + value);
        }
        props.put(key, new String[] { value, mod });
    }

    static final String CODEC = "[A-Za-z0-9_.-]{1,100}";

    /** media_codecs.xml by codec name: two mods may add or remove the same one; one adding what another removes is a conflict */
    void mergeCodec(Map<String, Object[]> codecs, String path, String name, String[] add, String mod) {
        if (!name.matches(CODEC)) {
            problems.add(path + ": " + mod + ": codec name \"" + name + "\"");
            return;
        }
        Object[] prev = codecs.get(name);
        if (prev != null && (prev[0] == null) != (add == null)) {
            problems.add("conflict: " + path + ": codec " + name + ": " + prev[1] + " " + (prev[0] == null ? "removes" : "adds")
                    + " it, " + mod + " " + (add == null ? "removes" : "adds") + " it");
        }
        if (prev != null && add != null && prev[0] != null && !java.util.Arrays.equals((String[]) prev[0], add)) {
            problems.add("conflict: " + path + ": codec " + name + ": " + prev[1] + " and " + mod + " add it differently");
        }
        codecs.put(name, new Object[] { add, mod });
    }

    /**
     * Removes the <MediaCodec> elements named (whole element, with its Quirks and
     * Types), adds new ones last in <Decoders>/<Encoders> (lowest priority) unless
     * one is there. Comments, and entries inside them, are never touched.
     */
    static String editCodecs(String xml, Map<String, Object[]> codecs) {
        StringBuilder out = new StringBuilder();
        java.util.Set<String> present = new LinkedHashSet<String>();
        int i = 0;
        while (i < xml.length()) {
            int c = xml.indexOf("<!--", i), m = xml.indexOf("<MediaCodec ", i);
            if (m < 0 && c < 0) { out.append(xml.substring(i)); break; }
            if (c >= 0 && (m < 0 || c < m)) {   // a comment: kept as is
                int e = xml.indexOf("-->", c);
                e = e < 0 ? xml.length() : e + 3;
                out.append(xml, i, e);
                i = e;
                continue;
            }
            int tagEnd = xml.indexOf('>', m);
            if (tagEnd < 0) { out.append(xml.substring(i)); break; }
            String tag = xml.substring(m, tagEnd + 1);
            java.util.regex.Matcher nm = java.util.regex.Pattern.compile("name=\"([^\"]*)\"").matcher(tag);
            String name = nm.find() ? nm.group(1) : "";
            int end = tag.endsWith("/>") ? tagEnd + 1 : xml.indexOf("</MediaCodec>", tagEnd) + "</MediaCodec>".length();
            if (end < tagEnd) end = tagEnd + 1;
            Object[] op = codecs.get(name);
            if (op != null && op[0] == null) {   // removed: with its line's indentation and line end
                int ls = m;
                while (ls > i && (xml.charAt(ls - 1) == ' ' || xml.charAt(ls - 1) == '\t')) ls--;
                out.append(xml, i, ls);
                int le = end;
                if (le < xml.length() && xml.charAt(le) == '\r') le++;
                if (le < xml.length() && xml.charAt(le) == '\n') le++;
                i = le;
                continue;
            }
            present.add(name);
            out.append(xml, i, end);
            i = end;
        }
        String s = out.toString();
        for (String kind : new String[] { "decoder", "encoder" }) {
            String close = "decoder".equals(kind) ? "</Decoders>" : "</Encoders>";
            StringBuilder add = new StringBuilder();
            for (Map.Entry<String, Object[]> e : codecs.entrySet()) {
                String[] a = (String[]) e.getValue()[0];
                if (a == null || !kind.equals(a[0]) || present.contains(e.getKey())) continue;
                add.append("        <MediaCodec name=\"").append(e.getKey()).append("\" type=\"").append(a[1]).append("\" />\n");
            }
            if (add.length() == 0) continue;
            int at = s.lastIndexOf(close);
            if (at < 0) continue;
            int ls = at;
            while (ls > 0 && (s.charAt(ls - 1) == ' ' || s.charAt(ls - 1) == '\t')) ls--;
            s = s.substring(0, ls) + add + s.substring(ls);
        }
        return s;
    }

    void mergeLine(Map<String, String[]> lines, String path, String line, String op, String mod) {
        String[] prev = lines.get(line);
        if (prev != null && !prev[0].equals(op) && !prev[1].equals(mod)) {
            problems.add("conflict: " + path + ": line \"" + line + "\": " + prev[1] + " wants " + prev[0] + ", " + mod + " wants " + op);
        }
        lines.put(line, new String[] { op, mod });
    }

    static boolean eq(String a, String b) { return a == null ? b == null : a.equals(b); }

    void editProps(File f, Map<String, String[]> props) throws IOException {
        List<String> ls = f.isFile() ? new ArrayList<String>(java.util.Arrays.asList(read(f).split("\n", -1))) : new ArrayList<String>();
        if (!ls.isEmpty() && ls.get(ls.size() - 1).isEmpty()) ls.remove(ls.size() - 1);
        Set<String> done = new LinkedHashSet<String>();
        List<String> outl = new ArrayList<String>();
        for (String l : ls) {
            int eq = l.indexOf('=');
            String k = eq > 0 && !l.trim().startsWith("#") ? l.substring(0, eq).trim() : null;
            if (k != null && props.containsKey(k)) {
                if (done.add(k) && props.get(k)[0] != null) outl.add(k + "=" + props.get(k)[0]);
                continue;   // replaced (first) or removed / duplicate
            }
            outl.add(l);
        }
        for (Map.Entry<String, String[]> e : props.entrySet()) {
            if (!done.contains(e.getKey()) && e.getValue()[0] != null) outl.add(e.getKey() + "=" + e.getValue()[0]);
        }
        write(f, join(outl));
    }

    List<String> lines(File f) throws IOException {
        List<String> ls = new ArrayList<String>(java.util.Arrays.asList(read(f).split("\n", -1)));
        if (!ls.isEmpty() && ls.get(ls.size() - 1).isEmpty()) ls.remove(ls.size() - 1);
        return ls;
    }

    /**
     * After a props edit: every line that isn't one of the edited keys is still
     * there, in order, and nothing else changed. null if so, else what's wrong.
     */
    static String propsKept(List<String> before, List<String> after, Set<String> keys) {
        List<String> a = new ArrayList<String>(), b = new ArrayList<String>();
        for (String l : before) if (!isKey(l, keys)) a.add(l);
        for (String l : after) if (!isKey(l, keys)) b.add(l);
        if (!a.equals(b)) return a.size() + " other lines before, " + b.size() + " after";
        int edited = 0;
        for (String l : after) if (isKey(l, keys)) edited++;
        if (edited > keys.size()) return "a key appears twice";
        return null;
    }

    static boolean isKey(String l, Set<String> keys) {
        int eq = l.indexOf('=');
        return eq > 0 && !l.trim().startsWith("#") && keys.contains(l.substring(0, eq).trim());
    }

    boolean editLines(File f, Map<String, String[]> ops, String path) throws IOException {
        List<String> ls = f.isFile() ? new ArrayList<String>(java.util.Arrays.asList(read(f).split("\n", -1))) : new ArrayList<String>();
        if (!ls.isEmpty() && ls.get(ls.size() - 1).isEmpty()) ls.remove(ls.size() - 1);
        List<String> outl = new ArrayList<String>();
        Set<String> seen = new LinkedHashSet<String>();
        for (String l : ls) {
            String bare = l.trim();
            String plain = bare.startsWith("#") ? bare.substring(1).trim() : bare;
            String[] op = ops.get(plain);
            if (op == null) { outl.add(l); continue; }
            seen.add(plain);
            if ("comment".equals(op[0])) outl.add(bare.startsWith("#") ? l : "#" + l);
            else if ("uncomment".equals(op[0])) outl.add(plain);
            else if ("add".equals(op[0])) outl.add(l);
            // remove: drop it
        }
        for (Map.Entry<String, String[]> e : ops.entrySet()) {
            if (seen.contains(e.getKey())) continue;
            if ("add".equals(e.getValue()[0])) outl.add(e.getKey());
            else if ("comment".equals(e.getValue()[0]) || "uncomment".equals(e.getValue()[0])) {
                out.add("note     " + path + ": line \"" + e.getKey() + "\" isn't there; nothing to " + e.getValue()[0] + " ["
                        + e.getValue()[1] + "]");
            }
        }
        write(f, join(outl));
        return true;
    }

    static String join(List<String> ls) {
        StringBuilder b = new StringBuilder();
        for (String l : ls) b.append(l).append('\n');
        return b.toString();
    }

    @SuppressWarnings("unchecked")
    boolean overrideAccepts(String path, String md5) {
        Object o = hmgapi.get("overrides");
        if (!(o instanceof Map)) return false;
        Object list = ((Map<String, Object>) o).get("accept_baseline");
        if (!(list instanceof List)) return false;
        for (Object x : (List<Object>) list) {
            Map<String, Object> a = (Map<String, Object>) x;
            if (path.equals(a.get("path")) && md5.equals(a.get("md5"))) {
                out.add("override " + path + ": accepting " + md5 + " as stock (hmgapi.json overrides.accept_baseline)");
                return true;
            }
        }
        return false;
    }

    /** {set}/stock lines "<file name> <md5>" that name this path's file. */
    Set<String> setStock(Mod m, String path) throws IOException {
        Set<String> s = new LinkedHashSet<String>();
        Object sf = m.patches.get("stock");
        File f = new File(m.dir, sf == null ? "patches/{set}/stock".replace("{set}", m.set) : String.valueOf(sf).replace("{set}", m.set));
        if (!f.isFile()) return s;
        String name = new File(path).getName();
        for (String l : read(f).split("\n")) {
            String[] w = l.trim().split("\\s+");
            if (w.length >= 2 && w[0].equals(name)) s.add(w[1]);
        }
        return s;
    }

    /** Every file with this name in NEMESIS's backups (lpatch picks the one that's stock). */
    List<File> nemesisCopies(String path) {
        List<File> out = new ArrayList<File>();
        File[] pkgs = new File(root + "/data/nemesis/backup").listFiles();
        if (pkgs == null) return out;
        String name = new File(path).getName();
        for (File pkg : pkgs) {
            File f = new File(pkg, name);
            if (f.isFile()) out.add(f);
        }
        return out;
    }

    File nemesisStock(String path, Set<String> accepted) {
        File[] pkgs = new File(root + "/data/nemesis/backup").listFiles();
        if (pkgs == null || accepted.isEmpty()) return null;
        for (File pkg : pkgs) {
            File hit = find(pkg, path, accepted, 4);
            if (hit != null) return hit;
        }
        return null;
    }

    File find(File dir, String path, Set<String> accepted, int depth) {
        File[] fs = dir.listFiles();
        if (fs == null || depth < 0) return null;
        for (File f : fs) {
            if (f.isDirectory()) {
                File h = find(f, path, accepted, depth - 1);
                if (h != null) return h;
            } else if (!f.getName().endsWith(".absent") && backupName(f.getName(), path)) {
                try {
                    if (accepted.contains(md5(f))) return f;
                } catch (IOException e) {
                    // unreadable: skip
                }
            }
        }
        return null;
    }

    // ------------------------------------------------------------------ apply

    /** this run is engine restore (back to stock): never undone by the boot guard (Undo) */
    boolean restoring;

    /** this run applies everything, so an undo that wasn't finished ends with it (Undo.takeOver); not AudioEffects.takeOut's one file */
    boolean endsUndo;

    /** engine plan over an undo that isn't finished: the record an apply would go by (Undo.takeOver), not written */
    Map<String, Object> takenOver;

    /** the staged updates this apply put in place (Catalog.stagedIn): its journal carries them */
    List<String> stagedNow = new ArrayList<String>();

    /**
     * A file or setting whose result stays the same: its record keeps up with the mods and changes
     * that make it now (files.json "mods" and "changes", a setting's "mod"), as apply --own reads
     * them at the next update (Plan.own). In every apply, "nothing to do" too.
     */
    @SuppressWarnings("unchecked")
    static void recordSame(Plan p, java.util.Collection<Target> changed) {
        Map<String, Object> files = (Map<String, Object>) p.state.get("files");
        Map<String, Object> st = (Map<String, Object>) p.state.get("settings");
        for (Target t : p.targets.values()) {
            Map<String, Object> f = (Map<String, Object>) files.get(t.path);
            if (t.restore || changed.contains(t) || f == null) continue;
            f.put("mods", new ArrayList<Object>(t.mods));
            List<Object> rec = recordOf(t);
            if (rec != null) f.put("changes", rec);
            else f.remove("changes");
        }
        for (Map.Entry<String, Object[]> e : p.settings.entrySet()) {
            Map<String, Object> s = (Map<String, Object>) st.get(e.getKey());
            if (s != null && String.valueOf(e.getValue()[0]).equals(String.valueOf(s.get("value")))) s.put("mod", e.getValue()[1]);
        }
    }

    /**
     * One transaction. The journal (what each file was, its bytes in prev/, its mode, owner and
     * label) goes down before anything changes, the apps holding changed files are written into
     * it before they're stopped, and any failure (a rename, a dexopt, a remount, a full disk)
     * puts every file and setting back in this same run, last changed first, then starts the
     * apps again. Only a cut-off run (a power cut, a killed engine) or a rollback that fails
     * too leaves the journal for the next start (boot.sh: engine recover). What the files were at
     * the last good start stays longer, for a finished apply Android then doesn't start with (Undo).
     */
    @SuppressWarnings("unchecked")
    int apply(Plan p, boolean trial) throws Exception {
        Map<String, Object> files = (Map<String, Object>) p.state.get("files");
        Map<String, Object> st = (Map<String, Object>) p.state.get("settings");
        List<Target> changed = new ArrayList<Target>();
        for (Target t : p.targets.values()) {
            // --force: also a file whose result is unchanged but which was deleted or changed outside HMG-API (#103)
            if (t.restore || !t.result.equals(p.owned(t.path)) || (p.force && !t.result.equals(md5(sys(t.path))))) changed.add(t);
        }
        String full = room(changed);
        if (full != null) {
            out.add("nothing changed: " + full);
            return 3;
        }

        // journal: what each file was before, so a lost apply or a trial can be rolled back. Each saved
        // copy is checked against the live file and its md5 kept, so recover never writes a short one back
        rm(prevDir);
        prevDir.mkdirs();
        // the same for the boot guard, kept until a good start (Undo): a file's first change since the last one
        // has its copy there, and the journal uses it too
        String bindsBefore = currentBinds(), bindsNow = p.keepBinds ? bindsBefore : bindsText(p.binds);
        Undo undo = restoring || (changed.isEmpty() && bindsNow.equals(bindsBefore)) ? null : Undo.open(this);
        // the folders this makes on /system: undone with it. made: on record as HMG-API's, to go with the last file in them.
        // opened: on record before one is opened, as it was then, so taking this apply back can leave it open and a restore still closes it
        Set<String> made = folders(p.state, MADE), makes = new TreeSet<String>(), own = new LinkedHashSet<String>();
        Map<String, Object> opened = folderRecords(p.state, OPENED);
        boolean newlyOpened = false;
        for (String d : p.tight.keySet()) {
            if (made.contains(d) || opened.containsKey(d)) continue;
            Map<String, Object> found = new LinkedHashMap<String, Object>();
            found.put("path", d);
            found.putAll(FileMeta.read(this, sys(d)).toMap());
            opened.put(d, found);
            newlyOpened = true;
        }
        setFolders(p.state, MADE, made);
        setFolders(p.state, OPENED, opened.values());
        for (Target t : changed) {
            if (t.restore ? "absent".equals(t.stock) : !t.exists) continue;
            List<String> missing = missingFolders(t.path);
            makes.addAll(missing);
            if (!t.restore && "absent".equals(t.stock)) own.addAll(missing);
        }
        if (undo != null) undo.folders.addAll(makes);
        List<Object> entries = new ArrayList<Object>();
        for (Target t : changed) {
            // a file HMG-API hasn't written yet: its mode, owner and label as found are its stock ones (restore puts them back)
            boolean first = !t.restore && t.stockMeta == null && p.owned(t.path) == null;
            Map<String, Object> sm = new LinkedHashMap<String, Object>();
            for (String path : withOdex(t)) {
                Map<String, Object> e = new LinkedHashMap<String, Object>();
                e.put("path", path);
                File live = sys(path);
                FileMeta fm = live.isFile() ? FileMeta.read(this, live) : null;
                String m = md5(live);
                File prev = undo == null ? null : undo.keep(path, live, m, fm, t.mods);
                if (fm != null) {
                    if (prev == null) checkedCopy(live, prev = new File(prevDir, path.replace('/', '_')), m);
                    e.put("md5", m);
                    e.put("prev", prev.getPath());
                    Map<String, Object> meta = fm.toMap();
                    e.putAll(meta);
                    if (first) sm.put(path, meta);
                }
                entries.add(e);
            }
            if (!sm.isEmpty()) t.stockMeta = sm;
        }
        // settings, live props and binds as they are now: recover writes them back too (a trial's
        // persist.* prop, or an apply cut off after the settings but before the state, stayed set and
        // was then taken as stock by the next apply)
        Map<String, Object> wasSet = new LinkedHashMap<String, Object>();
        Map<String, String> before = new LinkedHashMap<String, String>();
        for (Map.Entry<String, Object[]> e : p.settings.entrySet()) {
            Map<String, Object> s = (Map<String, Object>) st.get(e.getKey());
            if (s != null && String.valueOf(e.getValue()[0]).equals(String.valueOf(s.get("value")))) continue;   // not written
            journalSetting(wasSet, before, e.getKey(), (Map<String, Object>) e.getValue()[2], s);
        }
        for (String k : p.settingsRestore) journalSetting(wasSet, before, k, null, (Map<String, Object>) st.get(k));
        File bindsFile = new File(stateDir, "binds.txt"), bindsFailed = new File(stateDir, "binds.failed");
        Map<String, Object> j = new LinkedHashMap<String, Object>();
        j.put("trial", trial);
        j.put("committed", false);
        j.put("entries", entries);
        j.put(MADE, new ArrayList<Object>(makes));
        j.put("settings", wasSet);
        j.put("binds", bindsFile.isFile() ? read(bindsFile) : null);
        j.put("binds_failed", bindsFailed.isFile() ? read(bindsFailed) : null);
        j.put("held", new ArrayList<Object>());
        j.put("state", Json.parse(Json.write(p.state)));   // a copy: p.state changes below
        // the staged updates go on the journal: from here, deleting it makes them final with the /system
        // files in one step, and a recover puts them back with those files; their own record only covered
        // the moments before this
        j.put("staged", new ArrayList<Object>(stagedNow));
        if (undo != null) {
            if (!bindsNow.equals(bindsBefore)) undo.bindMods.addAll(p.binds.values());
            undo.write();
            if (endsUndo) j.put("undo", Undo.begun(this));
            String off = BootGuard.notWatching(this);
            if (off != null) out.add("WARNING: " + off);
        }
        if (newlyOpened) {   // in files.json from here: how they were found is nowhere else if the journal can't be read
            Map<String, Object> now = loadState();
            setFolders(now, OPENED, opened.values());
            write(stateFile, Json.write(now));
        }
        write(journalFile, Json.write(j));
        if (j.get("undo") != null) Undo.end(this);
        Catalog.swapFile(this).delete();

        Set<String> held = new LinkedHashSet<String>();
        List<String[]> settingsUndo = new ArrayList<String[]>();   // {key, live value before}, in the order set
        boolean rw = false, keepHeld = false;
        try {
            // files taken as found (changed outside HMG-API): their old backups no longer say what was there
            for (String path : p.rebased.keySet()) {
                Undo.keepStock(this, path, false);
                rm(backup(path));
                if (path.endsWith(".apk")) {
                    Undo.keepStock(this, path, true);
                    rm(backup(path.replaceAll("\\.apk$", ".odex")));
                }
            }
            // stock backups, as install.sh's backup() takes them: copied beside, checked against the stock md5,
            // then renamed, so a cut-off copy never sits under the backup's name. Taken once, and again only
            // when the one there isn't the stock file (a damaged one, replaced from a NEMESIS copy)
            for (Target t : changed) {
                if (t.restore) continue;
                if (t.newBackup) {
                    Undo.keepStock(this, t.path, false);
                    checkedCopy(t.baseline, backup(t.path), t.stock);
                }
                if (t.app && t.odexSrc != null && t.odexStock != null) {
                    File ob = backup(t.path.replaceAll("\\.apk$", ".odex"));
                    if (!t.odexStock.equals(md5(ob))) {
                        Undo.keepStock(this, t.path, true);
                        checkedCopy(t.odexSrc, ob, t.odexStock);
                    }
                }
            }

            hold(changed, j, held);
            if (!host) exec("/system/bin/sync");   // the journal's and Undo's renames too, before a file they name changes
            remount("rw");
            rw = true;
            for (String d : p.tight.keySet()) setFolder(d, null, onRecord(p.state));
            for (Target t : changed) swap(t);
            made.addAll(own);
            removeEmpty(made);
            setFolders(p.state, MADE, made);
            if (restoring) for (String d : new ArrayList<String>(opened.keySet())) {
                if (!bare(sys(d))) continue;   // someone else's file is in it, or one left as it is
                FileMeta m = FileMeta.from(opened.get(d));   // as found
                if (setFolder(d, m != null ? m : new FileMeta(0700, 0, 0, null), opened.keySet())) opened.remove(d);   // else the next restore tries again
            }
            setFolders(p.state, OPENED, opened.values());
            rw = false;
            remount("ro");

            // settings
            for (Map.Entry<String, Object[]> e : p.settings.entrySet()) {
                String k = e.getKey();
                String v = String.valueOf(e.getValue()[0]);
                Map<String, Object> s = (Map<String, Object>) st.get(k);
                if (s != null && v.equals(String.valueOf(s.get("value")))) continue;
                String was;
                if (s == null) {
                    s = new LinkedHashMap<String, Object>();
                    s.put("stock", before.get(k));   // read once, for the journal
                    st.put(k, s);
                    was = s.get("stock") == null ? "" : String.valueOf(s.get("stock"));
                } else {
                    was = String.valueOf(s.get("value"));
                }
                boolean live = !v.equals(was);   // mirror/restart only when the value really changes
                // already the wanted value: only take it over. Setting it again isn't harmless:
                // init re-runs its triggers (persist.sys.usb.config re-enumerated USB and dropped adb)
                if (live) {
                    settingsUndo.add(new String[] { k, settingGet(k) });
                    settingPut(k, v);
                }
                s.put("value", v);
                s.put("mod", e.getValue()[1]);
                Map<String, Object> c = (Map<String, Object>) e.getValue()[2];
                if (c != null && c.get("mirror") != null) s.put("mirror", c.get("mirror"));
                else s.remove("mirror");
                if (c != null && c.get("restart") != null) s.put("restart", c.get("restart"));
                else s.remove("restart");
                if (live) after(s, v);
                out.add("set      " + k + " = " + (v.isEmpty() ? "(unset)" : v));
            }
            for (String k : p.settingsRestore) {
                Map<String, Object> s = (Map<String, Object>) st.remove(k);
                settingsUndo.add(new String[] { k, settingGet(k) });
                settingPut(k, s.get("stock") == null ? null : String.valueOf(s.get("stock")));
                String back = s.get("stock") == null ? "" : String.valueOf(s.get("stock"));
                if (!back.equals(String.valueOf(s.get("value")))) after(s, back);
                out.add("set      " + k + " back to " + s.get("stock"));
            }
            cut("settings");

            // binds: hmgapid does them after the output is printed (restarting a service like adbd
            // may cut the link that asked); a new list clears earlier failures
            if (!bindsNow.equals(bindsBefore)) {
                write(bindsFile, bindsNow);
                bindsFailed.delete();
                bindsChanged = true;
            }
            cut("binds");
            testFail("state", "files.json");

            // state
            for (Target t : changed) {
                if (t.restore) {
                    files.remove(t.path);
                    continue;
                }
                Map<String, Object> f = new LinkedHashMap<String, Object>();
                f.put("stock", t.stock);
                f.put("result", t.result);
                f.put("mods", new ArrayList<Object>(t.mods));
                if (t.app) f.put("app", true);
                if (t.app && t.odexStock != null) f.put("odex", t.odexStock);
                if (t.stockMeta != null) f.put("stockMeta", t.stockMeta);
                if (t.unvouched) f.put("unvouched", true);
                List<Object> rec = recordOf(t);
                if (rec != null) f.put("changes", rec);
                files.put(t.path, f);
            }
            recordSame(p, changed);
            for (Map.Entry<String, Object> e : files.entrySet()) {   // left as it is: named until it can be built or put back
                Map<String, Object> f = (Map<String, Object>) e.getValue();
                if (p.held.containsKey(e.getKey())) {
                    f.put("held", p.held.get(e.getKey()));
                    f.put("fix", p.fix.get(e.getKey()));
                } else {
                    f.remove("held");
                    f.remove("fix");
                }
            }
            write(stateFile, Json.write(p.state));
            if (trial) {
                j.put("committed", true);
                write(journalFile, Json.write(j));
                out.add("trial: undone at the next start unless you run `engine keep`");
            } else {
                journalFile.delete();
                if (restoring) Undo.drop(this);   // here too: whatever fails or is cut off after this, stock stays
                rm(prevDir);
            }
        } catch (Throwable failure) {
            out.add("apply failed: " + failure);
            // settings and binds as they were, nothing left to run after the output
            for (int i = settingsUndo.size() - 1; i >= 0; i--) {
                try {
                    settingPut(settingsUndo.get(i)[0], settingsUndo.get(i)[1]);
                } catch (Exception x) {
                    out.add("WARNING: couldn't put " + settingsUndo.get(i)[0] + " back to " + settingsUndo.get(i)[1] + ": " + x);
                }
            }
            mirrors.clear();
            restarts.clear();
            boolean bindsLeft = false;
            if (bindsChanged) {
                bindsChanged = false;
                try {
                    testFail("undo", "binds.txt");
                    write(bindsFile, bindsBefore);
                    if (j.get("binds_failed") != null) write(bindsFailed, (String) j.get("binds_failed"));
                } catch (Exception x) {   // a full /data, say: the files go back all the same
                    bindsLeft = true;
                    out.add("WARNING: couldn't put the binds list back: " + x);
                }
            }
            if (rw) {
                rw = false;
                try {
                    remount("ro");
                } catch (Exception ignored) {
                    // the rollback remounts for itself
                }
            }
            List<String> lost = new ArrayList<String>();
            List<String> left = rollback(j, lost);
            if (left.isEmpty()) {
                out.add(lost.isEmpty() ? "rolled back: every file is as it was before this apply"
                        : "rolled back, but " + lost + " are left as they are; `engine status` shows them (CHANGED)");
                // the staged updates' code back too, before the finally starts the held apps again (a
                // restarted app must never load a staged mod's code on the /system files before it), and
                // before the journal goes: it's their only record now, so a power cut in between leaves
                // the next start a recover that puts them back (review #423)
                List<String> notBack = Catalog.stagedBack(this, stagedNow);
                stagedNow = new ArrayList<String>();
                if (!notBack.isEmpty()) {
                    keepHeld = true;   // their files are back, but not all the mod code: no app starts on that mix
                    out.add((held.isEmpty() ? "" : held + " stay off until ") + "`engine recover` puts the staged updates back");
                    // the journal stays (with their own record): recover puts them back, then lets it go
                } else if (!lost.isEmpty()) {
                    setAside(lost.size() + " file(s) couldn't be put back");
                } else if (bindsLeft) {
                    out.add("the binds list goes back at the next start (`engine recover`); other engine commands wait for it");
                } else {
                    journalFile.delete();
                    rm(prevDir);
                }
            } else {
                keepHeld = true;
                out.add("NOT rolled back: " + left);
                out.add("the next start tries again (`engine recover`); " + (held.isEmpty() ? "" : held + " stay off until then; ")
                        + "other engine commands wait for it");
            }
            rm(stageDir);
            throw failure;
        } finally {
            try {
                if (rw) remount("ro");
            } finally {   // held apps start again even if that throws
                if (!keepHeld && !held.isEmpty()) {
                    List<Object> still = new ArrayList<Object>(release(held));
                    if (journalFile.exists()) {   // a trial waiting: what recover would still turn on
                        j.put("held", still);
                        try {
                            write(journalFile, Json.write(j));
                        } catch (Exception x) {
                            out.add("WARNING: couldn't update the journal's held apps: " + x);
                        }
                    }
                }
            }
        }
        rm(stageDir);
        Set<String> needs = new LinkedHashSet<String>();
        for (Target t : changed) needs.add(restart(t.path));
        for (String d : p.tight.keySet()) needs.add(restart(d));
        if (!p.settings.isEmpty() || !p.settingsRestore.isEmpty()) needs.add("settings applied now");
        out.add("done: " + changed.size() + " file(s); " + needs);
        return 0;
    }

    /** a setting, live prop or list setting's value before this apply, with what undoing it needs (mirror, restart) */
    void journalSetting(Map<String, Object> was, Map<String, String> before, String k, Map<String, Object> c, Map<String, Object> s)
            throws Exception {
        String v = settingGet(k);
        before.put(k, v);
        Map<String, Object> e = new LinkedHashMap<String, Object>();
        e.put("value", v);
        for (String x : new String[] { "mirror", "restart" }) {
            Object o = c != null && c.get(x) != null ? c.get(x) : s != null ? s.get(x) : null;
            if (o != null) e.put(x, o);
        }
        was.put(k, e);
    }

    /**
     * Off-car tests only (HMGAPI_TEST_CUT=<point>): the engine stops dead here, as when the
     * unit loses power mid-apply, so recover can be tested on what that leaves.
     */
    void cut(String point) {
        if (host && point.equals(env("HMGAPI_TEST_CUT", null))) {
            System.out.flush();
            Runtime.getRuntime().halt(137);
        }
    }

    /**
     * Room for this apply, checked before anything is written. On /system: each new file is
     * written beside the old one, then renamed over it. An app's old apk and odex are freed
     * then (the app is stopped while its files change), so only the growth counts, plus the
     * largest old one while both are there; any other file counts whole (a running process
     * may still map the old one until the restart). On /data: the journal's copies, new
     * backups and the Dalvik cache. A /system that filled mid-apply left a half-done apply
     * that recover couldn't put back either. null, or why not.
     */
    String room(List<Target> changed) throws IOException {
        long sys = 0, both = 0, dat = 0;
        for (Target t : changed) {
            File src = t.restore ? t.baseline : t.exists ? t.stage : null;
            long nw = src == null ? 0 : src.length(), old = sys(t.path).length();
            for (String path : withOdex(t)) dat += sys(path).length();   // the journal's copies
            if (t.newBackup && t.baseline != null) dat += t.baseline.length();
            if (t.app) {
                long odex = t.odexSrc != null ? t.odexSrc.length() : 0, oldOdex = sys(t.path.replaceAll("\\.apk$", ".odex")).length();
                File dex = new File(stageDir, t.path.replace('/', '_') + ".dex");
                long est = t.restore ? odex : Math.max(odex, dex.length() + dex.length() / 4);   // dexopt's odex: about the dex and a quarter
                sys += Math.max(0, nw - old) + Math.max(0, est - oldOdex);
                both = Math.max(both, Math.max(old, oldOdex));
                dat += est + odex;   // the Dalvik cache copy, and the odex backup
            } else {
                sys += nw;
            }
        }
        if (sys == 0 && dat == 0) return null;
        long sysFree = free("system", sys(SYSTEM)), datFree = free("data", data);
        long sysNeed = sys + both + SYSTEM_SPARE, datNeed = dat + DATA_SPARE;
        if (sysFree < sysNeed) return "not enough room on /system: this apply needs about " + mb(sysNeed) + ", " + mb(sysFree) + " free";
        if (datFree < datNeed) return "not enough room on /data: this apply needs about " + mb(datNeed) + ", " + mb(datFree)
                + " free (HMG-API keeps a copy of each file it changes, and its stock backup)";
        return null;
    }

    static final String SYSTEM = "/system";
    static final long SYSTEM_SPARE = 512 * 1024, DATA_SPARE = 16 * 1024 * 1024;

    static String mb(long n) {
        return String.format(java.util.Locale.US, "%.1f MB", n / 1048576.0);
    }

    /**
     * Free bytes on the filesystem holding f, as root sees it on /system (root may use its
     * reserved blocks; the engine runs as root) and as apps do on /data (Android needs its
     * reserve there). Off-car tests: HMGAPI_TEST_FREE="system=<bytes> data=<bytes>".
     */
    long free(String which, File f) {
        if (host) {
            for (String kv : env("HMGAPI_TEST_FREE", "").split(" ")) if (kv.startsWith(which + "=")) return Long.parseLong(kv.substring(which.length() + 1));
        }
        while (f != null && !f.exists()) f = f.getParentFile();
        if (f == null) return Long.MAX_VALUE;
        return "system".equals(which) ? f.getFreeSpace() : f.getUsableSpace();
    }

    /**
     * Copied beside dst, checked against the md5 it must have, then renamed onto dst: a copy
     * that fails or is cut off never leaves a short file under dst's name. Returns the md5.
     */
    static String checkedCopy(File src, File dst, String want) throws IOException {
        File tmp = new File(dst.getPath() + ".hmgapi-new");
        try {
            copy(src, tmp);
            String got = md5(tmp);
            if (!got.equals(want)) throw new IOException("copy of " + src + " to " + dst + " came out " + got + ", not " + want);
            if (!tmp.renameTo(dst)) throw new IOException("rename onto " + dst);
            return got;
        } finally {
            tmp.delete();
        }
    }

    /**
     * Puts the journaled files back as they were, last changed first, with their modes, owners
     * and labels, and the state with them. A file already as it was is left alone, so a run
     * cut off before the swap writes nothing. Each saved copy is checked first: one that's gone
     * or isn't what was saved is never written back. HMG-API's stock backup goes back instead when
     * it's the very bytes the journal names (a file's first change); else the file is added to
     * lost and left as it is. A cut-off write's leftover copy beside a file goes first, for its
     * room. Returns what couldn't be put back (then the journal must stay).
     */
    @SuppressWarnings("unchecked")
    List<String> rollback(Map<String, Object> j, List<String> lost) throws Exception {
        List<Object> entries = new ArrayList<Object>((List<Object>) j.get("entries"));
        Collections.reverse(entries);
        List<Map<String, Object>> todo = new ArrayList<Map<String, Object>>();
        List<File> strays = new ArrayList<File>();
        Set<String> apks = new LinkedHashSet<String>();
        Map<String, File> from = new LinkedHashMap<String, File>();   // what each file goes back from, checked
        for (Object o : entries) {
            Map<String, Object> e = (Map<String, Object>) o;
            String path = (String) e.get("path");
            File dst = sys(path), prev = e.get("prev") == null ? null : new File((String) e.get("prev"));
            File stray = new File(dst.getPath() + ".hmgapi-new");
            if (stray.exists()) strays.add(stray);
            if (prev != null) {
                String have = md5(prev);
                Object want = e.get("md5");
                if ("absent".equals(have) || (want != null && !have.equals(want))) {
                    String bad = "its saved copy is " + ("absent".equals(have) ? "gone" : "damaged");
                    if (want != null && md5(dst).equals(want) && FileMeta.read(this, dst).same(journalMeta(e, path))) continue;   // never changed
                    if (want == null || !md5(backup(path)).equals(want)) {
                        lost.add(path);
                        out.add("can't put back " + path + ": " + bad + "; left as it is");
                        continue;
                    }
                    out.add("note     " + path + ": " + bad + "; HMG-API's stock backup has the same bytes, so that goes back");
                    prev = backup(path);
                }
                from.put(path, prev);
            }
            boolean same = prev == null ? !dst.exists()
                    : dst.isFile() && md5(dst).equals(md5(prev)) && FileMeta.read(this, dst).same(journalMeta(e, path));
            if (!same) {
                todo.add(e);
                if (path.endsWith(".apk")) apks.add(path);
            }
        }
        // an app's odex as it was, but its apk not: its dalvik-cache copy needs filling again
        for (Object o : entries) {
            Map<String, Object> e = (Map<String, Object>) o;
            String path = (String) e.get("path");
            if (path.endsWith(".odex") && apks.contains(path.replaceAll("\\.odex$", ".apk"))
                    && !todo.contains(e) && !lost.contains(path)) todo.add(e);
        }
        Map<String, Object> state = (Map<String, Object>) j.get("state");
        Set<String> dirs = folders(j, MADE);   // what that apply made: gone again, once empty
        List<String> left = new ArrayList<String>();
        if (!todo.isEmpty() || !strays.isEmpty() || !dirs.isEmpty()) {
            boolean rw = false;
            try {
                remount("rw");
                rw = true;
            } catch (Exception x) {
                for (Map<String, Object> e : todo) left.add(e.get("path") + " (" + x.getMessage() + ")");
                if (!left.isEmpty()) return left;
                // only empty folders to take away: nothing waits for that. They go on record below, for a later apply
                for (String d : dirs) out.add("note     " + d + ": a folder that apply made stays for now (" + x.getMessage() + ")");
            }
            if (rw) try {
                for (File f : strays) f.delete();
                for (Map<String, Object> e : todo) {
                    String path = (String) e.get("path");
                    File dst = sys(path);
                    try {
                        testFail("rollback", path);
                        if (e.get("prev") == null) {
                            if (dst.exists() && !dst.delete()) throw new IOException("delete " + dst);
                            FileMeta.gone(this, dst);
                        } else if (from.containsKey(path)) {   // else it's as it was already
                            putBack(from.get(path), dst, journalMeta(e, path));
                        }
                        if (path.endsWith(".odex")) dalvik(path.replaceAll("\\.odex$", ".apk"), dst, false);
                        out.add("rolled back " + path);
                    } catch (Exception x) {
                        left.add(path + " (" + x.getMessage() + ")");
                    }
                }
                removeEmpty(dirs);
                // a restore had made these root's only again: the files that are back in them need them open
                Set<String> known = onRecord(state);
                for (String d : folders(state, OPENED)) if (closed(d, known) && !bare(sys(d))) setFolder(d, null, known);
            } finally {
                remount("ro");
            }
        }
        if (left.isEmpty()) {
            dirs.addAll(folders(state, MADE));
            setFolders(state, MADE, dirs);
            setFolders(state, OPENED, folderRecords(state, OPENED).values());
            write(stateFile, Json.write(state));
            Undo.goOn(this, j.get("undo"));
        }
        return left;
    }

    /** a journal entry's mode, owner and label (a journal from before they were read: the /system defaults) */
    static FileMeta journalMeta(Map<String, Object> e, String path) {
        FileMeta m = FileMeta.from(e);
        return m != null ? m : FileMeta.defaults(path);
    }

    /** the stock mode, owner and label of path (an app's apk or odex), as recorded before HMG-API's first write */
    static FileMeta stockMeta(Target t, String path) {
        FileMeta m = t.stockMeta == null ? null : FileMeta.from(t.stockMeta.get(path));
        return m != null ? m : FileMeta.defaults(path);   // recorded by an HMG-API before this: the /system defaults
    }

    /** what a built file is written with: its stock owner and label (else the live file's, else the defaults), the mod's mode if it gives one */
    FileMeta targetMeta(Target t) throws IOException {
        FileMeta m = t.stockMeta == null ? null : FileMeta.from(t.stockMeta.get(t.path));
        File live = sys(t.path);
        if (m == null) m = live.isFile() ? FileMeta.read(this, live) : FileMeta.defaults(t.path);
        m = m.copy();
        String mode = modeOf(t);
        if (mode != null) m.mode = Integer.parseInt(mode, 8);
        return m;
    }

    List<String> withOdex(Target t) {
        List<String> l = new ArrayList<String>();
        l.add(t.path);
        if (t.app) l.add(t.path.replaceAll("\\.apk$", ".odex"));
        return l;
    }

    void swap(Target t) throws Exception {
        testFail("swap", t.path);
        File dst = sys(t.path);
        if (t.restore) {
            if ("absent".equals(t.stock)) {
                if (dst.exists() && !dst.delete()) throw new IOException("delete " + dst);
                FileMeta.gone(this, dst);
            } else {
                put(t.baseline, dst, stockMeta(t, t.path));   // checked against its recorded md5 in the plan (restoreFrom)
            }
            if (t.app) {
                String odex = t.path.replaceAll("\\.apk$", ".odex");
                if (t.odexSrc != null) put(t.odexSrc, sys(odex), stockMeta(t, odex));
                dalvik(t.path, sys(odex), false);
            }
            out.add("restored " + t.path);
            return;
        }
        if (!t.exists) {
            if (dst.exists() && !dst.delete()) throw new IOException("delete " + dst);
            FileMeta.gone(this, dst);
            return;
        }
        put(t.stage, dst, targetMeta(t));
        if (t.app) {
            File odex = sys(t.path.replaceAll("\\.apk$", ".odex"));
            odex.delete();   // dexopt --preopt opens its output O_EXCL; the journal has the old one
            dalvik(t.path, odex, true);
        }
        out.add("wrote    " + t.path);
    }

    /**
     * The Dalvik cache entry of an app on /system: its path without the leading /, each /
     * an @, then @classes.dex (system@app@X.apk@classes.dex, system@priv-app@X.apk@classes.dex).
     */
    static String dalvikName(String apkPath) {
        return apkPath.substring(1).replace('/', '@') + "@classes.dex";
    }

    /**
     * dexopt a rebuilt app and fill its Dalvik cache entry, as the 1.x package did. Only this
     * app's own entry goes (a *X.apk* glob also took MyX.apk's). Off the unit: no dexopt, and
     * the cache under HMGAPI_ROOT when the test made one.
     */
    void dalvik(String apkPath, File odex, boolean dexopt) throws Exception {
        if (dexopt) testFail("dexopt", apkPath);
        String name = dalvikName(apkPath);
        File cache = new File(root + "/data/dalvik-cache/" + name);
        cache.delete();
        new File(root + "/cache/dalvik-cache/" + name).delete();
        if (dexopt && !host) {
            Run r = exec("/system/bin/dexopt", "--preopt", sys(apkPath).getPath(), odex.getPath(), "m=y,u=n");
            if (r.code != 0 || !odex.isFile()) throw new IOException("dexopt " + apkPath + ": " + r.text);
            exec("/system/bin/chmod", "644", odex.getPath());
            exec("/system/bin/chown", "1000:1000", odex.getPath());
        }
        if (odex.isFile() && cache.getParentFile().isDirectory()) {
            File tmp = new File(cache.getPath() + ".tmp");
            copy(odex, tmp);
            if (!host) {
                exec("/system/bin/chmod", "644", tmp.getPath());
                exec("/system/bin/chown", "1000:1000", tmp.getPath());
            }
            if (!tmp.renameTo(cache)) tmp.delete();
        }
    }

    /**
     * Write next to the target with its mode, owner and label, then rename, so a reader never
     * sees half a file or one that can't run. Nothing is left behind when it fails.
     */
    void put(File src, File dst, FileMeta meta) throws Exception {
        File tmp = new File(dst.getPath() + ".hmgapi-new");
        for (String d : missingFolders(devicePath(dst))) {
            if (!sys(d).mkdir()) throw new IOException("make the folder " + sys(d));
            setFolder(d, null, new TreeSet<String>());
        }
        try {
            testFail("put", devicePath(dst));
            copy(src, tmp);
            FileMeta.set(this, tmp, meta);
            if (!md5(tmp).equals(md5(src))) throw new IOException("copy to " + dst + " came out different");
            if (!tmp.renameTo(dst)) throw new IOException("rename onto " + dst);
            FileMeta.moved(this, tmp, dst);
        } catch (Exception e) {
            tmp.delete();
            FileMeta.gone(this, tmp);
            throw e;
        }
    }

    // ------------------------------------------------------------------ folders on /system
    // hmgapid's umask (077) would leave a new one for root only, and no app could read the file in it.
    // files.json has the ones HMG-API made (MADE), which go with the last file in them, and the ones it found
    // for root only and opened (OPENED: an earlier HMG-API's, or an empty stock one, which look the same),
    // which stay and are as found again after a restore. No other is touched. OPENED has a map per folder, its
    // "path" and its mode, owner and label as found (FileMeta.toMap); a plain path is one recorded without them.
    // A list, as uninstall.sh takes a "/system/...": { line in files.json for a file that's still changed.

    static final String MADE = "folders", OPENED = "opened";

    /**
     * An open /system folder's mode, owner and label: as the stock ones', the label its parent's. Not that of one on
     * record (known), which may not have taken: the first above those.
     */
    FileMeta folderMeta(String d, Set<String> known) throws IOException {
        String up = d.substring(0, d.lastIndexOf('/'));
        while (known.contains(up)) up = up.substring(0, up.lastIndexOf('/'));
        return new FileMeta(0755, 0, 0, FileMeta.read(this, sys(up)).context);
    }

    /**
     * Gives a folder this mode, owner and label (null: open to every app, folderMeta()). One that can't be set is only noted
     * (false): the files matter more, and a restore or a recover that stopped here would at every try.
     */
    boolean setFolder(String d, FileMeta m, Set<String> known) {
        try {
            testFail("folder", d);
            FileMeta.set(this, sys(d), m != null ? m : folderMeta(d, known));
            return true;
        } catch (Exception x) {
            out.add("note     " + d + ": couldn't set all of the folder's mode, owner and label; the next apply or restore tries again (" + x.getMessage() + ")");
            return false;
        }
    }

    /** the folders path needs that aren't there, outermost first */
    List<String> missingFolders(String path) {
        List<String> l = new ArrayList<String>();
        for (int i = path.lastIndexOf('/'); i > 0 && !sys(path.substring(0, i)).exists(); i = path.lastIndexOf('/', i - 1)) l.add(0, path.substring(0, i));
        return l;
    }

    /** a record or journal's folders (key: MADE, OPENED) that are there */
    TreeSet<String> folders(Map<?, ?> m, String key) { return new TreeSet<String>(folderRecords(m, key).keySet()); }

    /** both keys' */
    Set<String> onRecord(Map<?, ?> state) {
        Set<String> s = folders(state, MADE);
        s.addAll(folders(state, OPENED));
        return s;
    }

    /** a key's, each with what's on record for it: its path, or a map (OPENED) */
    Map<String, Object> folderRecords(Map<?, ?> m, String key) {
        Map<String, Object> s = new TreeMap<String, Object>();
        if (m.get(key) instanceof List) for (Object o : (List<?>) m.get(key)) {
            String d = String.valueOf(o instanceof Map ? ((Map<?, ?>) o).get("path") : o);
            if (systemPath(d) && sys(d).isDirectory() && !link(sys(d))) s.put(d, o);
        }
        return s;
    }

    static void setFolders(Map<String, Object> state, String key, java.util.Collection<?> folders) {
        if (folders.isEmpty()) state.remove(key);
        else state.put(key, new ArrayList<Object>(folders));
    }

    /** the files on record that HMG-API added (stock has none there), and the mods they're from */
    @SuppressWarnings("unchecked")
    static Map<String, Set<String>> addedFiles(Map<String, Object> state) {
        Map<String, Set<String>> added = new TreeMap<String, Set<String>>();
        for (Map.Entry<String, Object> e : ((Map<String, Object>) state.get("files")).entrySet()) {
            Map<String, Object> f = (Map<String, Object>) e.getValue();
            if (!"absent".equals(f.get("stock"))) continue;
            Set<String> mods = new LinkedHashSet<String>();
            if (f.get("mods") instanceof List) for (Object o : (List<?>) f.get("mods")) mods.add(String.valueOf(o));
            added.put(e.getKey(), mods);
            if (Boolean.TRUE.equals(f.get("app"))) added.put(e.getKey().replaceAll("\\.apk$", ".odex"), mods);
        }
        return added;
    }

    /**
     * The folders a file HMG-API adds is in, now or with this plan, that not every app can enter and list (closed()):
     * the ones on record, and those an HMG-API before that record left for root only (700 root root). Only
     * with nothing in them that isn't HMG-API's. The mods: those with a file in it.
     */
    Map<String, Set<String>> tight(Plan p) throws IOException {
        Map<String, Set<String>> added = addedFiles(p.state), stay = new TreeMap<String, Set<String>>(added), l = new TreeMap<String, Set<String>>();
        for (Target t : p.targets.values()) {
            if (t.restore) {
                for (String path : withOdex(t)) stay.remove(path);
            } else if (t.exists && "absent".equals(t.stock)) stay.put(t.path, t.mods);
        }
        Set<String> known = onRecord(p.state);
        for (Map.Entry<String, Set<String>> f : stay.entrySet()) {
            String path = f.getKey();
            for (String d = path.substring(0, path.lastIndexOf('/')); d.length() > SYSTEM.length(); d = d.substring(0, d.lastIndexOf('/'))) {
                if (!l.containsKey(d)) {
                    if (!sys(d).isDirectory() || !closed(d, known) || !ours(d, added.keySet(), known)) continue;
                    l.put(d, new LinkedHashSet<String>());
                }
                l.get(d).addAll(f.getValue());
            }
        }
        return l;
    }

    /**
     * Not every app can enter and list this folder, or it's on record (known) and its label isn't folderMeta()'s:
     * opening it stopped after the mode. (One that can't be read stays as it is.)
     */
    boolean closed(String d, Set<String> known) {
        try {
            FileMeta m = FileMeta.read(this, sys(d));
            if ((m.mode & 055) != 055) return true;
            if (m.context == null || !known.contains(d)) return false;
            String label = folderMeta(d, known).context;
            return label != null && !label.equals(m.context);
        } catch (IOException x) {
            return false;
        }
    }

    /** d is on record (known) or for root only, and has nothing in it but files HMG-API added and such folders */
    private boolean ours(String d, Set<String> added, Set<String> known) throws IOException {
        String[] in = link(sys(d)) || d.endsWith("/lost+found") ? null : sys(d).list();
        if (in == null || !known.contains(d) && !FileMeta.read(this, sys(d)).same(new FileMeta(0700, 0, 0, null))) return false;
        for (String n : in) if (!added.contains(d + "/" + n) && !ours(d + "/" + n, added, known)) return false;
        return true;
    }

    /** no file in it, nor in a folder in it */
    private static boolean bare(File d) {
        File[] in = d.listFiles();
        if (in == null) return false;
        for (File f : in) if (link(f) || !bare(f)) return false;
        return true;
    }

    /** removes the empty ones, innermost first (delete() leaves a folder with anything in it), from the set too */
    void removeEmpty(Set<String> folders) throws IOException {
        for (String d : new TreeSet<String>(folders).descendingSet()) {
            if (!sys(d).delete()) continue;
            FileMeta.gone(this, sys(d));
            folders.remove(d);
        }
    }

    /**
     * Off the unit only, for the tests: HMGAPI_TEST_FAIL="<step>:<path> ..." makes that step fail
     * there (swap, put, folder, label, dexopt, rollback, state:files.json, undo:binds.txt, pending:settings-pending.json); "halt:<path>" ends the engine at once in swap,
     * as a power cut would (no rollback, no finally).
     */
    void testFail(String step, String path) throws IOException {
        if (!host) return;
        for (String s : env("HMGAPI_TEST_FAIL", "").split(" ")) {
            if (("swap".equals(step) && s.equals("halt:" + path)) || s.equals("halt-" + step + ":" + path)) {   // a power cut there
                System.out.flush();
                Runtime.getRuntime().halt(9);
            }
            if (s.equals(step + ":" + path)) throw new IOException("test: " + step + " fails at " + path);
        }
    }

    /** f's path on the unit (without HMGAPI_ROOT) */
    String devicePath(File f) {
        String p = f.getPath();
        return !root.isEmpty() && p.startsWith(root) ? p.substring(root.length()) : p;
    }

    // ------------------------------------------------------------------ apps held while their files change

    /** The package manager, or null where there's none (off the unit, unless a test gives one). */
    String pm() { return env("HMGAPI_PM", host ? null : "/system/bin/pm"); }

    /** never stopped: Android itself, and what HMG-API's USB install path needs */
    static final String[] NEVER_HOLD = { "android", "com.hkmc.system.app.OTAClient" };
    static final int FLAG_PERSISTENT = 1 << 3;   // ApplicationInfo.FLAG_PERSISTENT

    /**
     * Stops (pm disable) the apps whose apk changes, so none runs on a half-changed file (DiPO
     * and iAP2 crash-looped, SIGBUS). Android keeps an app disabled across restarts, so the
     * list goes into the journal and state/held.txt first: a power cut or a killed engine
     * before release leaves it for recover and boot.sh. Never Android itself, a persistent
     * app (Android starts those on its own; off, it may not come up at all), OTAClient, or an
     * app that was off already (it stays off). Each app goes into the caller's held set before
     * its pm disable, so one that stopped is started again even if a later one throws; one
     * whose disable failed is dropped from it (it kept running, as before this change). Only
     * in P: run() checked the gear first (ParkGate).
     */
    void hold(List<Target> changed, Map<String, Object> j, Set<String> held) throws Exception {
        String pm = pm();
        if (pm == null || !"1".equals(getprop("sys.boot_completed"))) return;
        Map<String, String> pkgs = new LinkedHashMap<String, String>();
        for (String l : exec(pm, "list", "packages", "-f").text.split("\n")) {
            l = l.trim();
            int eq = l.lastIndexOf('=');
            if (l.startsWith("package:") && eq > 0) pkgs.put(l.substring(8, eq), l.substring(eq + 1));
        }
        Set<String> off = new LinkedHashSet<String>();
        for (String l : exec(pm, "list", "packages", "-d").text.split("\n")) if (l.trim().startsWith("package:")) off.add(l.trim().substring(8));
        Map<String, Long> flags = packageFlags();
        Set<String> want = new LinkedHashSet<String>();
        for (Target t : changed) {
            String pkg = pkgs.get(t.path);
            if (pkg == null || off.contains(pkg)) continue;
            String why = null;
            for (String n : NEVER_HOLD) if (n.equals(pkg)) why = "never stopped";
            if (why == null && t.path.startsWith("/system/framework/")) why = "part of Android itself";
            if (why == null && flags.get(pkg) == null) why = "not in packages.xml, so it can't be told whether it's persistent";
            if (why == null && (flags.get(pkg) & FLAG_PERSISTENT) != 0) why = "persistent";
            if (why != null) out.add("note     " + pkg + " keeps running while " + t.path + " changes (" + why + ")");
            else want.add(pkg);
        }
        if (want.isEmpty()) return;
        // written down before any is stopped: a power cut from here on leaves them for recover and boot.sh
        j.put("held", new ArrayList<Object>(want));
        write(journalFile, Json.write(j));
        Set<String> all = readHeld();
        all.addAll(want);
        writeHeld(all);
        Set<String> failed = new LinkedHashSet<String>();
        for (String pkg : want) {
            held.add(pkg);   // before the call: if it throws, the finally still starts this one again
            testFail("disable", pkg);
            Run r = exec(pm, "disable", pkg);
            if (r.code != 0 || !r.text.contains("new state")) {
                held.remove(pkg);
                failed.add(pkg);
                out.add("WARNING: couldn't stop " + pkg + " (" + r.text.trim() + "); it keeps running while its files change");
            }
        }
        if (!failed.isEmpty()) {   // never stopped: nothing to start again later
            j.put("held", new ArrayList<Object>(held));
            write(journalFile, Json.write(j));
            all = readHeld();
            all.removeAll(failed);
            writeHeld(all);
        }
        if (!held.isEmpty()) out.add("stopped  " + held + " while their files change");
    }

    /**
     * Starts held apps again (pm enable). Returns those it couldn't; they stay in held.txt for the
     * next try. Never throws: it runs from apply's finally, where an exception would hide the
     * apply's own result and skip the apps after it.
     */
    List<String> release(Set<String> held) {
        List<String> left = new ArrayList<String>();
        String pm = pm();
        Set<String> done = new LinkedHashSet<String>();
        for (String pkg : held) {
            try {
                testFail("enable", pkg);
                Run r = pm == null ? null : exec(pm, "enable", pkg);
                if (r != null && r.code == 0 && r.text.contains("new state")) done.add(pkg);
                else left.add(pkg);
            } catch (Exception x) {
                left.add(pkg);
            }
        }
        try {
            Set<String> all = readHeld();
            all.removeAll(done);
            writeHeld(all);
        } catch (Exception x) {
            out.add("WARNING: couldn't update state/held.txt: " + x);
        }
        if (!done.isEmpty()) out.add("started  " + done + " again");
        if (!left.isEmpty()) out.add("WARNING: couldn't start " + left + " again; the next start tries again (state/held.txt)");
        return left;
    }

    /** Held apps left over (a cut-off apply, or a release that failed): started again once Android is up and no apply is waiting. */
    @SuppressWarnings("unchecked")
    int releaseHeld() throws Exception {
        if (!journalFile.exists()) finishSettings();
        // boot.sh retries a nonzero exit once. Still release any apps we can.
        boolean waiting = settingsPendingFile.exists();
        if (waiting) out.add("settings still waiting for Android, retry release-held");
        Set<String> held = readHeld();
        if (held.isEmpty()) {
            out.add("no apps held");
            return waiting ? 1 : 0;
        }
        Map<String, Object> pending = journalFile.exists() ? journal() : null;
        if (journalFile.exists() && (pending == null || !Boolean.TRUE.equals(pending.get("committed")))) {
            out.add("held     " + held + " stay off: an apply didn't finish, and their files are as it left them; `engine recover` puts them back and starts them");
            return 1;
        }
        if (Catalog.swapFile(this).exists()) {
            out.add("held     " + held + " stay off: staged mod updates aren't back in place yet; `engine recover` puts them back and starts them");
            return 1;
        }
        if (!"1".equals(getprop("sys.boot_completed"))) {
            out.add("held     " + held + ": Android isn't up yet");
            return 1;
        }
        return release(held).isEmpty() && !waiting ? 0 : 1;
    }

    File heldFile() { return new File(stateDir, "held.txt"); }

    Set<String> readHeld() throws IOException {
        Set<String> s = new LinkedHashSet<String>();
        if (!heldFile().isFile()) return s;
        for (String l : read(heldFile()).split("\n")) if (l.trim().matches("[A-Za-z0-9_.]+")) s.add(l.trim());
        return s;
    }

    void writeHeld(Set<String> s) throws IOException {
        if (s.isEmpty()) {
            heldFile().delete();
            return;
        }
        StringBuilder b = new StringBuilder();
        for (String p : s) b.append(p).append('\n');
        write(heldFile(), b.toString());
    }

    /** Each package's ApplicationInfo flags, from /data/system/packages.xml (what PackageManager wrote at its last scan). */
    Map<String, Long> packageFlags() {
        Map<String, Long> m = new LinkedHashMap<String, Long>();
        try {
            java.util.regex.Matcher pk = java.util.regex.Pattern.compile("<package\\s[^>]*>").matcher(read(new File(root + "/data/system/packages.xml")));
            while (pk.find()) {
                java.util.regex.Matcher n = java.util.regex.Pattern.compile("\\sname=\"([^\"]+)\"").matcher(pk.group());
                java.util.regex.Matcher f = java.util.regex.Pattern.compile("\\sflags=\"(-?[0-9]+)\"").matcher(pk.group());
                if (n.find() && f.find()) m.put(n.group(1), Long.parseLong(f.group(1)));
            }
        } catch (Exception e) {
            // unreadable: no app counts as known, so none is held
        }
        return m;
    }

    void remount(String mode) throws Exception {
        if (host) {
            if ("rw".equals(mode)) testFail("remount", "rw");
            return;
        }
        Run r = exec(env("HMGAPI_HMGAPID", "/system/bin/hmgapid"), "remount", mode);
        if (r.code != 0 && "rw".equals(mode)) throw new IOException("remount rw: " + r.text);
    }

    // ------------------------------------------------------------------ other commands

    @SuppressWarnings("unchecked")
    int status() throws Exception {
        Map<String, Object> state = loadState();
        Map<String, Object> files = (Map<String, Object>) state.get("files");
        if (files.isEmpty() && ((Map<String, Object>) state.get("settings")).isEmpty()) out.add("HMG-API owns no files");
        int bad = 0;
        for (Map.Entry<String, Object> e : files.entrySet()) {
            Map<String, Object> f = (Map<String, Object>) e.getValue();
            String live = md5(sys(e.getKey()));
            boolean ok = live.equals(f.get("result")) && f.get("held") == null;
            if (!ok) bad++;
            out.add((ok ? "ok       " : "CHANGED  ") + e.getKey() + " " + f.get("mods") + " stock " + f.get("stock")
                    + (Boolean.TRUE.equals(f.get("unvouched")) ? " (" + NOT_VOUCHED + ")" : "") + ", expected "
                    + f.get("result") + (live.equals(f.get("result")) ? "" : ", found " + live)
                    + (f.get("held") == null ? "" : "; left as it is: " + f.get("held")));
            if (f.get("held") != null) out.add("         to fix: " + f.get("fix"));
        }
        for (Map.Entry<String, Object> e : ((Map<String, Object>) state.get("settings")).entrySet()) {
            Map<String, Object> s = (Map<String, Object>) e.getValue();
            out.add("setting  " + e.getKey() + " = " + s.get("value") + " [" + s.get("mod") + "], stock " + s.get("stock"));
        }
        Set<String> on = new LinkedHashSet<String>();
        adbTcpWarning(LiveState.mods(this, on), on);
        UsbPort.warning(this, on);
        if (Safe.on(data)) out.add("safe mode on (" + Safe.describe(data) + "): " + Safe.WHAT);
        if (journalFile.exists()) {
            Map<String, Object> j = journal();
            out.add(j == null ? "an apply didn't finish, and its journal (state/journal.json) is damaged: the next start puts back what it can (`engine recover`)"
                    : Boolean.TRUE.equals(j.get("trial")) && Boolean.TRUE.equals(j.get("committed"))
                    ? "trial apply in place: `engine keep` keeps it, the next start undoes it"
                    : "an apply didn't finish: the next start rolls it back (`engine recover`)");
        }
        Undo.describe(this);
        Set<String> held = readHeld();
        if (!held.isEmpty()) out.add("held     " + held + " stopped (pm disable) by an apply that didn't start them again; `engine recover` starts them");
        return bad == 0 ? 0 : 4;
    }

    /** every file HMG-API changed is what it wrote */
    @SuppressWarnings("unchecked")
    boolean asRecorded() throws IOException {
        for (Map.Entry<String, Object> f : ((Map<String, Object>) loadState().get("files")).entrySet()) {
            if (!md5(sys(f.getKey())).equals(((Map<String, Object>) f.getValue()).get("result"))) return false;
        }
        return true;
    }

    /** the journal, or null if it can't be read or isn't whole (entries, each with a path, and the state) */
    Map<String, Object> journal() { return journal(journalFile); }

    @SuppressWarnings("unchecked")
    static Map<String, Object> journal(File f) {
        try {
            Map<String, Object> j = Json.object(read(f));
            if (!(j.get("entries") instanceof List) || !(j.get("state") instanceof Map)) return null;
            for (Object o : (List<Object>) j.get("entries")) {
                if (!(o instanceof Map) || !(((Map<String, Object>) o).get("path") instanceof String)) return null;
                String path = (String) ((Map<String, Object>) o).get("path");
                if (!systemPath(path)) return null;
            }
            if (j.get("settings") != null && !(j.get("settings") instanceof Map)) return null;
            return j;
        } catch (Exception e) {
            return null;
        }
    }

    /**
     * A journal that can't be used, set aside (state/journal.bad.json, its saved copies in
     * state/prev.bad/) so apply, restore and uninstall aren't refused for good. What it would
     * have put back stays as it is: `engine status` shows what isn't HMG-API's result.
     */
    void setAside(String why) {
        File bad = new File(stateDir, "journal.bad.json"), prevBad = new File(stateDir, "prev.bad");
        bad.delete();
        rm(prevBad);
        boolean moved = journalFile.renameTo(bad);
        if (!moved) journalFile.delete();
        if (prevDir.exists() && !prevDir.renameTo(prevBad)) rm(prevDir);
        String[] own = prevBad.list();
        String copies = own != null && own.length > 0 ? prevBad.getName() + "/"
                : new File(Undo.dir(this), "files").isDirectory() ? "undo/files/ (until the next good start)" : null;
        out.add("journal  " + why + "; set aside as state/" + (moved ? bad.getName() : "(deleted: couldn't be moved)")
                + (copies != null ? ", its saved copies in state/" + copies : ""));
    }

    /**
     * After a restore: a journal set aside earlier goes once every file it names is stock again
     * (as recorded, or as it was before that apply when HMG-API hadn't changed it yet). Else it
     * stays, and uninstall.sh doesn't call that uninstall clean or delete the stock backups.
     */
    @SuppressWarnings("unchecked")
    void dropSettled() throws IOException {
        File bad = new File(stateDir, "journal.bad.json");
        if (!bad.isFile()) return;
        Map<String, Object> j = journal(bad);
        if (j == null) return;   // no telling what it changed
        Object files = ((Map<String, Object>) j.get("state")).get("files");
        for (Object o : (List<Object>) j.get("entries")) {
            Map<String, Object> e = (Map<String, Object>) o;
            String path = (String) e.get("path"), live = md5(sys(path));
            boolean odex = path.endsWith(".odex");
            Object f = files instanceof Map ? ((Map<String, Object>) files).get(odex ? path.replaceAll("\\.odex$", ".apk") : path) : null;
            Object stock = f instanceof Map ? ((Map<String, Object>) f).get(odex ? "odex" : "stock") : e.get("prev") == null ? "absent" : e.get("md5");
            if (odex && f != null && stock == null) continue;   // a record from before the odex md5 was kept: the restore checked it
            if (!live.equals(stock)) {
                out.add("WARNING: " + path + " may not be stock: an apply that didn't finish changed it, and its saved copy was lost; " + FIRMWARE_BACK);
                return;
            }
        }
        bad.delete();
        rm(new File(stateDir, "prev.bad"));
    }

    /**
     * The car's ADB TCP switch (persist.service.adb.tcp.enable=1: Engineering Mode, or
     * NEMESIS's Enable ADB) also runs `ifconfig eth0 192.168.0.123` (init.daudio.rc),
     * in the hotspot's 192.168.0.0/24: the hotspot's DHCP offers then leave by eth0 and
     * phones get no address, so wireless CarPlay and Android Auto never start. Turning the
     * switch off doesn't take the address away, a restart does (#453). Said when a mod on
     * wants wireless projection: the switch, unless the adb mod (which holds it at 0) is on,
     * and the address itself, whatever the switch says. Only said: someone may be using adb
     * over that very address.
     */
    void adbTcpWarning(Map<String, Map<String, Object>> all, Set<String> on) {
        // ap2 mode this boot: the hotspot is on its own interface (tether), on a subnet clear of every address on the unit, eth0's too
        if (ap2Now()) return;
        for (String id : on) {
            Map<String, Object> m = all.get(id);
            Object f = m == null ? null : m.get("feature_flags");
            if (!(f != null && String.valueOf(f).contains("_wireless")) && !HomeWifi.asksProjection(m)) continue;
            if ("1".equals(getprop("persist.service.adb.tcp.enable")) && !on.contains("adb")) {
                out.add("WARNING: the car's ADB TCP switch is on (persist.service.adb.tcp.enable=1). It puts the internal eth0 on "
                        + "192.168.0.123, in the hotspot's range, so phones get no address and wireless CarPlay/Android Auto "
                        + "(" + id + ") can't connect. Turn on the adb mod: it holds that switch off and has its own adb over "
                        + "Wi-Fi switch that leaves eth0 alone (a restart clears eth0)");
                return;
            }
            String a = eth0InHotspot();
            if (a != null) {
                out.add("WARNING: the internal eth0 has the address " + a.replaceFirst("/.*", "") + ", in the hotspot's range, so phones get no "
                        + "address and wireless CarPlay/Android Auto (" + id + ") can't connect. The car's ADB TCP switch puts 192.168.0.123 there, "
                        + "and it stays after that switch is off: restart the head unit to clear it. Without a restart: "
                        + "hmgapid sh 'ip addr del " + a + " dev eth0' (this ends adb over that address)");
            }
            return;
        }
    }

    /** ap2 mode on this boot, as the keeper says it (public/ap2.json; a file from an earlier boot or a fall back: off) */
    boolean ap2Now() {
        try {
            File f = new File(data, "public/ap2.json");
            if (!f.isFile()) return false;
            String boot = read(new File(root + "/proc/sys/kernel/random/boot_id")).trim();
            return Boolean.TRUE.equals(Ap2State.parse(read(f), boot)[0]);
        } catch (Exception e) {
            return false;
        }
    }

    /** eth0's address in the hotspot's 192.168.0.0/24 (wlan0 is 192.168.0.1 on stock) with its prefix length, or null */
    private String eth0InHotspot() {
        String t;
        try {   // tests: HMGAPI_TEST_ETH0, what ip prints
            t = host ? env("HMGAPI_TEST_ETH0", "") : exec("/system/bin/ip", "addr", "show", "dev", "eth0").text;
        } catch (Exception e) {
            return null;
        }
        for (String l : t.split("\n")) {
            String[] w = l.trim().split(" +");
            if (w.length > 1 && "inet".equals(w[0]) && w[1].startsWith("192.168.0.")) return w[1];
        }
        return null;
    }

    int keep() throws Exception {
        if (!journalFile.exists()) {
            out.add("no trial to keep");
            did = "";
            return 0;
        }
        Map<String, Object> j = journal();
        if (j == null) {
            out.add("the last apply's journal (state/journal.json) is damaged; `engine recover` sets it aside");
            return 1;
        }
        if (!Boolean.TRUE.equals(j.get("trial")) || !Boolean.TRUE.equals(j.get("committed"))) {
            out.add("the last apply didn't finish; it can only be rolled back (`engine recover`)");
            return 1;
        }
        List<String> staged = new ArrayList<String>();
        if (j.get("staged") instanceof List) for (Object o : (List<?>) j.get("staged")) staged.add(String.valueOf(o));
        journalFile.delete();
        rm(prevDir);
        Catalog.stagedDone(this, staged);
        out.add("kept");
        return 0;
    }

    /**
     * An apply cut off (a power cut, a killed engine) or a waiting trial: every journaled file
     * back as it was (bytes, mode, owner, label), then the apps it held started again. The
     * output says "rolled back" or "trial undone" only when files changed (boot.sh restarts
     * the unit on those words). Left over held apps alone: started again too.
     */
    @SuppressWarnings("unchecked")
    int recover() throws Exception {
        if (!journalFile.exists()) {
            if (Catalog.swapFile(this).exists()) {   // cut off after staged updates went in, before its journal: those go back
                if (!Catalog.stagedRecover(this, new ArrayList<String>()).isEmpty()) {
                    out.add("recover didn't finish: the staged updates above aren't back yet; the next start tries again");
                    return 1;
                }
                return startHeld(readHeld());
            }
            out.add("nothing to recover");
            return startHeld(readHeld());
        }
        Map<String, Object> j = journal();
        boolean damaged = j == null;
        if (damaged && (j = Undo.journal(this)) != null) {
            out.add("journal  state/journal.json is damaged (an apply was cut off while writing it?): every file changed since the last"
                    + " good start goes back as it was then (state/undo); settings that apply changed stay as they are");
        }
        if (j == null) {
            // no way to tell what it would put back; kept as it is, it refuses every apply, restore and uninstall
            setAside("state/journal.json is damaged (an apply was cut off while writing it?), so nothing could be put back from it");
            out.add("the files and settings that apply changed stay as they are; `engine status` shows them, and `engine apply`"
                    + " (or apply --force) builds them again");
            return startHeld(readHeld());
        }
        int before = out.size();
        List<String> lost = new ArrayList<String>();
        List<String> left = rollback(j, lost);
        if (!left.isEmpty()) {
            out.add("recover didn't finish, the journal stays: couldn't put back " + left);
            Set<String> held = readHeld();
            if (j.get("held") instanceof List) for (Object o : (List<Object>) j.get("held")) held.add(String.valueOf(o));
            writeHeld(held);
            if (!held.isEmpty()) out.add("held     " + held + " stay off until it does");
            return 1;
        }
        recoverSettings(j);
        if (j.containsKey("binds")) {
            File bf = new File(stateDir, "binds.txt"), ff = new File(stateDir, "binds.failed");
            String was = (String) j.get("binds"), now = bf.isFile() ? read(bf) : null;
            if (!eq(was, now)) {
                if (was == null) bf.delete();
                else write(bf, was);
                bindsChanged = true;
                out.add("rolled back binds");
            }
            String wasFailed = (String) j.get("binds_failed");
            if (wasFailed == null) ff.delete();
            else write(ff, wasFailed);
        }
        // the mod code that went in with it goes too; if some can't, the journal and its record stay and
        // the held apps wait: the next recover runs again
        List<String> staged = new ArrayList<String>();
        if (j.get("staged") instanceof List) for (Object o : (List<Object>) j.get("staged")) staged.add(String.valueOf(o));
        List<String> notBack = Catalog.stagedRecover(this, staged);
        if (!notBack.isEmpty()) {
            Set<String> held = readHeld();
            if (j.get("held") instanceof List) for (Object o : (List<Object>) j.get("held")) held.add(String.valueOf(o));
            writeHeld(held);
            out.add("recover didn't finish: the staged updates of " + notBack + " aren't back yet; the next start tries again"
                    + (held.isEmpty() ? "" : "; " + held + " stay off until then"));
            return 1;
        }
        boolean any = false;   // boot.sh restarts the unit on "rolled back" / "trial undone": only when something changed
        for (String l : out.subList(before, out.size())) any |= l.startsWith("rolled back");
        if (lost.isEmpty() && damaged && !asRecorded()) {   // it was a restore's (those aren't in the undo's list)
            setAside("state/journal.json is damaged, and other files aren't as HMG-API recorded them (`engine status`)");
        } else if (lost.isEmpty()) {
            journalFile.delete();
            rm(prevDir);
        } else {
            setAside(lost.size() + " file(s) couldn't be put back");
            // with a record (changed by an earlier apply too) the engine can still rebuild it; without one nothing knows it
            Object files = ((Map<String, Object>) j.get("state")).get("files");
            List<String> unknown = new ArrayList<String>();
            for (String path : lost) {
                if (!(files instanceof Map) || !((Map<String, Object>) files).containsKey(path.replaceAll("\\.odex$", ".apk"))) unknown.add(path);
            }
            if (unknown.size() < lost.size()) out.add("`engine status` shows them (CHANGED); `engine apply --force` builds them again");
            if (!unknown.isEmpty()) out.add("WARNING: " + unknown + " may stay changed: HMG-API has no good copy of the stock bytes; " + FIRMWARE_BACK);
        }
        boolean trial = Boolean.TRUE.equals(j.get("trial"));
        if (!any && !lost.isEmpty()) out.add((trial ? "trial" : "unfinished apply") + " dropped: nothing put back, " + lost + " left as they are");
        else if (trial) out.add(any ? "trial undone" : "trial dropped: its files were as before it already");
        else out.add(any ? "unfinished apply rolled back" : "unfinished apply dropped: no file had changed yet");
        did = "engine recover: " + (trial ? "trial" : "unfinished apply") + (any ? " undone" : " dropped")
                + (!lost.isEmpty() ? ", but " + lost.size() + " file(s) couldn't be put back" : any ? ", what it changed put back" : ", no file put back");
        didFail = !lost.isEmpty();
        Set<String> held = readHeld();
        if (j.get("held") instanceof List) for (Object o : (List<Object>) j.get("held")) held.add(String.valueOf(o));
        return startHeld(held);
    }

    /** held apps started again now if Android is up, else left in held.txt for boot.sh (engine release-held) */
    int startHeld(Set<String> held) throws Exception {
        if (held.isEmpty()) return 0;
        writeHeld(held);
        if (!"1".equals(getprop("sys.boot_completed"))) {
            out.add("held     " + held + " start again once Android is up (boot.sh: engine release-held)");
            return 0;
        }
        release(held);
        return 0;
    }

    /** the settings and live props an apply changed, back to what the journal says they were */
    @SuppressWarnings("unchecked")
    void recoverSettings(Map<String, Object> j) throws Exception {
        Object so = j.get("settings");
        if (!(so instanceof Map)) return;   // a journal from an older engine: files only
        for (Map.Entry<String, Object> e : ((Map<String, Object>) so).entrySet()) {
            String k = e.getKey();
            if (!(e.getValue() instanceof Map)) continue;
            Map<String, Object> s = (Map<String, Object>) e.getValue();
            String was = s.get("value") == null ? null : String.valueOf(s.get("value"));
            String now;
            try {
                now = settingGet(k);
            } catch (Unreadable x) {
                Map<String, Object> p = settingsPending();
                p.put(k, s);
                write(settingsPendingFile, Json.write(p));
                out.add("setting " + k + " goes back to " + (was == null ? "(unset)" : was) + " once Android is up: " + x.getMessage());
                continue;
            }
            if (eq(was == null || was.isEmpty() ? null : was, now == null || now.isEmpty() ? null : now)) continue;
            settingPut(k, was);
            afterRecover(s, was == null ? "" : was);
            out.add("rolled back setting " + k + " = " + (was == null ? "(unset)" : was));
        }
    }

    /**
     * Android settings recover couldn't put back, as at boot (their provider runs in Android, which isn't
     * up yet then): {key: {value, mirror, restart}}, as in the journal. finishSettings does it: release-held
     * (boot.sh, once Android is up), or the next apply or restore.
     */
    final File settingsPendingFile = new File(stateDir, "settings-pending.json");

    Map<String, Object> settingsPending() {
        try {
            if (settingsPendingFile.isFile()) return Json.object(read(settingsPendingFile));
        } catch (Exception e) {
            out.add("WARNING: state/settings-pending.json can't be read: " + e.getMessage());
        }
        return new LinkedHashMap<String, Object>();
    }

    /** Never throws: an apply, an uninstall's restore and the held apps' start all go through it. */
    @SuppressWarnings("unchecked")
    void finishSettings() {
        if (!settingsPendingFile.isFile()) return;
        try {
            Map<String, Object> p = settingsPending();
            for (String k : new ArrayList<String>(p.keySet())) {
                if (p.get(k) instanceof Map) {
                    Map<String, Object> s = (Map<String, Object>) p.get(k);
                    String was = s.get("value") == null ? null : String.valueOf(s.get("value"));
                    try {
                        if (!eq(was, settingGet(k))) {
                            settingPut(k, was);
                            afterRecover(s, was == null ? "" : was);
                        }
                    } catch (Unreadable x) {
                        continue;
                    }
                    out.add("setting " + k + " back to " + (was == null ? "(unset)" : was) + ", as before the apply that was cut off or undone");
                }
                p.remove(k);
            }
            if (p.isEmpty()) settingsPendingFile.delete();
            else {
                testFail("pending", "settings-pending.json");
                write(settingsPendingFile, Json.write(p));
            }
        } catch (Exception x) {   // no memory for the command, a full /data: tried again the next time
            out.add("WARNING: the settings in state/settings-pending.json aren't all back yet: " + x);
        }
    }

    /**
     * The Android settings this plan changes that can't be read now stay as they are, said, and the rest
     * goes on: one written blind would have no stock value to go back to. Their records stay too, so the
     * next apply or restore with Android up does them.
     */
    @SuppressWarnings("unchecked")
    void leaveUnreadable(Plan p) throws Exception {
        Map<String, Object> st = (Map<String, Object>) p.state.get("settings"), pending = settingsPending();
        Set<String> keys = new LinkedHashSet<String>(p.settings.keySet());
        keys.addAll(p.settingsRestore);
        for (String k : keys) {
            Map<String, Object> s = (Map<String, Object>) st.get(k);
            Object[] want = p.settings.get(k);
            if (k.startsWith("prop/") || (want != null && s != null && want[0].equals(String.valueOf(s.get("value"))))) continue;
            try {
                if (pending.containsKey(k)) throw new Unreadable();
                settingGet(k);
            } catch (Unreadable x) {
                p.settings.remove(k);
                p.settingsRestore.remove(k);
                out.add("WARNING: setting " + k + (want != null ? " isn't changed: " + x.getMessage() + ". Apply again once Android is up"
                        : " stays " + s.get("value") + " for now, not its stock value (" + (s.get("stock") == null ? "unset" : s.get("stock")) + "): "
                        + x.getMessage() + ". The next apply or restore with Android up puts it back"));
            }
        }
    }

    /**
     * put() for recover. A /system that filled up mid-apply may have no room for the copy
     * beside the file (put writes there, then renames): then the file goes first and its
     * saved copy takes its place. The saved copy and the journal stay until recover finishes,
     * so a cut here is put right at the next start.
     */
    void putBack(File src, File dst, FileMeta meta) throws Exception {
        if (dst.isFile() && free("system", dst.getParentFile()) < src.length() + SYSTEM_SPARE) {
            if (!dst.delete()) throw new IOException("delete " + dst);
            out.add("room     /system is short of room: " + dst.getPath().substring(root.length()) + " removed before its saved copy goes back");
        }
        put(src, dst, meta);
    }

    /**
     * A firmware update put /system back to stock under HMG-API (install.sh finds its wrapper
     * gone): every file HMG-API changed that isn't its result any more is the new firmware's
     * stock now. Its record and backup go (they hold the old firmware's bytes, which must never
     * be written back), and so does an unfinished apply or trial (rolling it back would write
     * old files too). Settings stay recorded: an update keeps them. The next apply builds the
     * mods' changes on the new files, each against its own stock check.
     */
    @SuppressWarnings("unchecked")
    int firmwareReset() throws Exception {
        if (journalFile.exists()) {
            journalFile.delete();
            out.add("dropped an unfinished apply or trial from before the firmware update");
        }
        rm(prevDir);
        Undo.drop(this);
        new File(stateDir, "journal.bad.json").delete();   // one set aside: its files are the new firmware's too
        rm(new File(stateDir, "prev.bad"));
        Map<String, Object> state = loadState();
        Map<String, Object> files = (Map<String, Object>) state.get("files");
        int n = 0;
        for (java.util.Iterator<Map.Entry<String, Object>> it = files.entrySet().iterator(); it.hasNext(); ) {
            Map.Entry<String, Object> e = it.next();
            String path = e.getKey();
            String live = md5(sys(path));
            if (live.equals(((Map<String, Object>) e.getValue()).get("result"))) continue;   // the update didn't touch it
            it.remove();
            backup(path).delete();
            new File(backup(path).getPath() + ".absent").delete();
            if (Boolean.TRUE.equals(((Map<String, Object>) e.getValue()).get("app"))) {   // an app: its odex beside it, and the dalvik-cache copy
                String odex = path.replaceAll("\\.apk$", ".odex");
                backup(odex).delete();
                if (sys(odex).isFile()) dalvik(path, sys(odex), false);
            }
            out.add("firmware  " + path + ": replaced by the update (now " + live + "), HMG-API's record and backup of it dropped");
            n++;
        }
        for (String key : new String[] { MADE, OPENED }) {   // the new firmware's own by now, unless the update left our file in it
            Map<String, Object> still = new TreeMap<String, Object>();
            for (Map.Entry<String, Object> d : folderRecords(state, key).entrySet())
                for (String path : files.keySet()) if (path.startsWith(d.getKey() + "/")) still.put(d.getKey(), d.getValue());
            setFolders(state, key, still.values());
        }
        write(stateFile, Json.write(state));
        out.add(n == 0 ? "firmware update: no file HMG-API changed needed dropping"
                : "firmware update: " + n + " file(s) are the new firmware's stock now; the next apply puts the mods' changes on them");
        return 0;
    }

    // ------------------------------------------------------------------ helpers

    @SuppressWarnings("unchecked")
    Map<String, Object> loadState() throws IOException {
        Map<String, Object> s = stateFile.isFile() ? Json.object(read(stateFile)) : new LinkedHashMap<String, Object>();
        if (!(s.get("files") instanceof Map)) s.put("files", new LinkedHashMap<String, Object>());
        if (!(s.get("settings") instanceof Map)) s.put("settings", new LinkedHashMap<String, Object>());
        return s;
    }

    File sys(String path) { return new File(root + path); }

    File backup(String path) {
        File kept = keptStock.get(path);
        return kept != null ? kept : new File(stockDir, path);
    }

    /** engine plan, with takenOver: that record's stock backups, still where the undo keeps them (Undo.stockBack) */
    final Map<String, File> keptStock = new HashMap<String, File>();


    /** Android's settings can't be read: their provider runs in Android, so not before it's up */
    static final class Unreadable extends IOException {
        Unreadable() { super("Android's settings can't be read (Android isn't up?)"); }
    }

    /** the unit's settings and content commands; off the unit null (settings.txt), unless a test gives stand-ins */
    final String settingsCmd = env("HMGAPI_SETTINGS", host ? null : "/system/bin/settings"),
            contentCmd = env("HMGAPI_CONTENT", host ? null : "/system/bin/content");

    /** a setting's or live prop's value, null when it's unset */
    String settingGet(String k) throws Exception {
        if (k.startsWith("prop/") && !host) return getprop(k.substring(5));
        if (k.startsWith("prop/") || settingsCmd == null) return hostSettings().get(k);
        String[] nk = k.split("/", 2);
        // its errors go to stderr, with exit code 0; stdout always has the value's line, or "null"
        String v = exec(host ? "sh" : "/system/bin/sh", "-c", "exec \"$0\" \"$@\" 2>/dev/null", settingsCmd, "get", nk[0], nk[1]).text;
        if (v.isEmpty()) throw new Unreadable();
        v = v.trim();
        return "null".equals(v) ? null : v;
    }

    void settingPut(String k, String v) throws Exception {
        if (host && (settingsCmd == null || k.startsWith("prop/"))) {
            Map<String, String> m = hostSettings();
            if (v == null || (k.startsWith("prop/") && v.isEmpty())) m.remove(k);
            else m.put(k, v);
            StringBuilder b = new StringBuilder();
            for (Map.Entry<String, String> e : m.entrySet()) b.append(e.getKey()).append('=').append(e.getValue()).append('\n');
            write(new File(root + "/settings.txt"), b.toString());
            File log = new File(root + "/settings.log");   // every write, for tests
            write(log, (log.isFile() ? read(log) : "") + k + "=" + (v == null ? "" : v) + "\n");
            return;
        }
        if (k.startsWith("prop/")) {
            String key = k.substring(5);
            if (v == null || v.isEmpty()) {
                exec("/system/bin/setprop", key, "");   // live value gone now (this writes an empty saved value...)
                // unset before HMG-API: drop the saved value (an empty setprop would save ""); stock again at the next start
                new File("/data/property/" + key).delete();   // ...which goes too: unset again
            } else {
                exec("/system/bin/setprop", key, v);
            }
            return;
        }
        String[] nk = k.split("/", 2);
        if (v != null) {
            exec(settingsCmd, "put", nk[0], nk[1], v);
            return;
        }
        // Android 4.4's settings command has only get and put
        exec(contentCmd, "delete", "--uri", "content://settings/" + nk[0], "--where", "name='" + nk[1].replace("'", "''") + "'");
        String now;
        try {
            now = settingGet(k);
        } catch (Unreadable x) {
            now = "?";
        }
        if (now != null) out.add("WARNING: setting " + k + " wasn't set before, and couldn't be unset: it's still " + now);
    }

    Map<String, String> hostSettings() throws IOException {
        Map<String, String> m = new TreeMap<String, String>();
        File f = new File(root + "/settings.txt");
        if (f.isFile()) for (String l : read(f).split("\n")) if (l.indexOf('=') > 0) m.put(l.substring(0, l.indexOf('=')), l.substring(l.indexOf('=') + 1));
        return m;
    }

    String getprop(String k) {
        if (host) {   // tests: HMGAPI_PROPS="key=value key=value"
            for (String kv : env("HMGAPI_PROPS", "").split(" ")) if (kv.startsWith(k + "=")) return kv.substring(k.length() + 1);
            return null;
        }
        try {
            String v = exec("/system/bin/getprop", k).text.trim();
            return v.isEmpty() ? null : v;
        } catch (Exception e) {
            return null;
        }
    }

    static final class Run {
        int code;
        String text;
    }

    static Run exec(String... cmd) throws IOException, InterruptedException {
        ProcessBuilder pb = child(new ProcessBuilder(cmd));
        pb.redirectErrorStream(true);
        Process pr;
        try {
            pr = pb.start();
        } catch (IOException e) {
            throw startFailed(cmd[0], e);
        }
        Run r = new Run();
        r.text = new String(readAll(pr.getInputStream()), "UTF-8");
        r.code = pr.waitFor();
        return r;
    }

    /** A process that couldn't start at all (no memory, too many open files): Android 4.4's message
     *  quotes the whole command (Error running exec(). Command: [/system/bin/settings, put, global,
     *  key, value] ...), so this names only the program and the cause underneath, and keeps no link
     *  to the original, whose message would reach engine-error.txt and the Car Report. */
    static IOException startFailed(String program, IOException e) {
        Throwable c = e.getCause() != null ? e.getCause() : e;
        String why = c.getMessage();
        if (why == null || why.contains("Command:") || why.contains("Cannot run program")) why = c.getClass().getSimpleName();
        return new IOException("couldn't start " + program + ": " + why);
    }

    static String md5(File f) throws IOException {
        if (!f.isFile()) return "absent";
        try {
            MessageDigest d = MessageDigest.getInstance("MD5");
            InputStream in = new FileInputStream(f);
            try {
                byte[] b = new byte[65536];
                int n;
                while ((n = in.read(b)) > 0) d.update(b, 0, n);
            } finally {
                in.close();
            }
            StringBuilder s = new StringBuilder();
            for (byte x : d.digest()) s.append(String.format("%02x", x & 0xff));
            return s.toString();
        } catch (java.security.NoSuchAlgorithmException e) {
            throw new IOException(e);
        }
    }

    static byte[] readAll(InputStream in) throws IOException {
        try {
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            byte[] b = new byte[65536];
            int n;
            while ((n = in.read(b)) > 0) o.write(b, 0, n);
            return o.toByteArray();
        } finally {
            in.close();
        }
    }

    public static String read(File f) throws IOException { return new String(readAll(new FileInputStream(f)), "UTF-8"); }

    static void write(File f, String s) throws IOException {
        f.getParentFile().mkdirs();
        File tmp = new File(f.getPath() + "." + pid() + ".tmp");   // its own: never another run's
        OutputStream o = new FileOutputStream(tmp);
        try {
            o.write(s.getBytes("UTF-8"));
            ((FileOutputStream) o).getFD().sync();
        } finally {
            o.close();
        }
        if (!tmp.renameTo(f)) {
            tmp.delete();
            throw new IOException("rename " + tmp);
        }
    }

    static void copy(File src, File dst) throws IOException {
        dst.getParentFile().mkdirs();
        InputStream in = new FileInputStream(src);
        FileOutputStream o = new FileOutputStream(dst);
        try {
            byte[] b = new byte[65536];
            int n;
            while ((n = in.read(b)) > 0) o.write(b, 0, n);
            o.getFD().sync();
        } finally {
            in.close();
            o.close();
        }
    }

    /** Mod files: root only (the NEMESIS daemon's umask 0 would leave them world-writable). */
    void chmodTree(File f) {
        if (host) return;
        try {
            exec("/system/bin/chmod", "-R", "700", f.getPath());
        } catch (Exception ignored) {
            // best effort: hmgapid keeps /data/hmgapi itself 0700
        }
    }

    /**
     * Removes a file or a folder with all that's in it. A symlink is removed as the link it
     * is, never followed: a link to a folder in a mod's folder (to a USB stick, to another
     * place under /data) would otherwise have everything it points at deleted with the mod.
     */
    static void rm(File f) {
        if (!link(f)) {
            File[] fs = f.listFiles();
            if (fs != null) for (File c : fs) rm(c);
        }
        f.delete();
    }

    /** is this name a symlink (its folder's real path plus its name isn't its own real path)? */
    static boolean link(File f) {
        try {
            File abs = f.getAbsoluteFile(), parent = abs.getParentFile();
            File here = parent == null ? abs : new File(parent.getCanonicalFile(), abs.getName());
            return !here.equals(here.getCanonicalFile());
        } catch (java.io.IOException e) {
            return true;   // can't tell: don't go in
        }
    }
}
