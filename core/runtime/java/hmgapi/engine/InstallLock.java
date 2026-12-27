package hmgapi.engine;

import java.io.File;
import java.io.IOException;

/**
 * No apply while an HMG-API install or uninstall runs: they change the same files, and an apply
 * between an uninstall's restore and its last step would leave changed files on /system with their
 * stock copies gone. install.sh and uninstall.sh hold /dev/.hmgapi-install (install/common/lib.sh,
 * install_lock), with their pid in it. install.sh runs an apply of its own at its end: a holder
 * this run descends from doesn't stop it.
 *
 * Only a live holder counts, by lib.sh's own test (lock_live: its command line names one of the
 * two scripts; hmgapid's install_running and boot.sh have the same). A lock left by a script that
 * was killed, or whose pid is another process now, stops nothing, and /dev is empty after a restart.
 *
 * Only apply asks. uninstall.sh runs recover and restore through hmgapid's daemon, so they don't
 * descend from it, and nothing may keep a unit from stock.
 */
final class InstallLock {
    private InstallLock() {}

    /** lib.sh's LOCK_HELD: install.sh, uninstall.sh and hmgapid's reboot answer with it too */
    static final int HELD = 77;

    /** 0 to go on, else HELD with the reason in the engine's output */
    static int check(Engine e) throws InterruptedException {
        String pid = holder(e);
        if (pid == null || descends(e, pid)) return 0;
        e.out.add("refused: an HMG-API install or uninstall is running (pid " + pid + "), and an apply would change files "
                + "under it. Nothing was changed. Wait for it to finish, then apply again.");
        return HELD;
    }

    /** the running install's or uninstall's pid, or null */
    private static String holder(Engine e) throws InterruptedException {
        File lock = new File(e.root + "/dev/.hmgapi-install");
        if (!lock.isDirectory()) return null;
        String pid = text(new File(lock, "pid"));
        if (pid.isEmpty()) {   // just taken, or cut off before its pid was written: asked once more, as install_lock does
            Thread.sleep(1000);
            pid = text(new File(lock, "pid"));
        }
        return pid.matches("[0-9]+") && text(new File(e.root + "/proc/" + pid + "/cmdline")).contains("install.sh") ? pid : null;
    }

    /** this run was started by that process, or by one it started (or it can't be told: then nothing is refused) */
    private static boolean descends(Engine e, String pid) {
        String p = "self";
        for (int i = 0; i < 64; i++) {
            String stat = text(new File(e.root + "/proc/" + p + "/stat"));   // "pid (name) S ppid ...": the name may hold ") "
            String[] f = stat.substring(stat.lastIndexOf(')') + 1).trim().split(" ");
            if (f.length < 2) return i == 0;
            p = f[1];
            if (p.equals(pid)) return true;
            if ("0".equals(p)) return false;
        }
        return false;
    }

    private static String text(File f) {
        try {
            return Engine.read(f).trim();
        } catch (IOException x) {
            return "";
        }
    }
}
