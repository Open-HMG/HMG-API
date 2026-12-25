package hmgapi.entry;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileWriter;
import java.io.InputStreamReader;
import java.security.MessageDigest;

/**
 * HMG-API's USB entry: the setup app (install/usbentry/README.txt).
 *
 * The USB stick dropped this app in /data/app beside the agent, and the package manager
 * installs it at the next boot. On its one BOOT_COMPLETED it asks the car's own system
 * service to set persist.sys.swverify, the factory "SW VERIFY TEST" slot, and init then
 * starts the agent as root. The agent takes this app off the unit afterwards.
 *
 * Transaction 6 of com.hkmc.misc reads the LENGTH of its s16 argument and calls
 * MiscService.setSystem(int) with it, so a 9-character argument selects setSystem(9),
 * which sets persist.sys.swverify=mat. The trigger shape is NEMESIS's (NOTICE.md); the
 * other slot takes a 10-character argument.
 *
 * This app does nothing else: no root, nothing on /system, nothing kept. It refuses to
 * arm unless the agent is on the unit and whole, no NEMESIS is installed, and the stick
 * is out.
 */
public class Boot extends BroadcastReceiver {
    static final String TAG = "HMG-API";

    /** exactly 9 characters: the length is the argument, the text is never read */
    static final String ARG_SET_MAT = "HMGAPI-ON";

    /** the agent the stick should have staged; fixed by the unit's init.daudio.rc */
    static final String AGENT = "/data/local/tmp/MAT/matagent";

    /** its md5, written beside it by the stick builder (tools/mkusbentry.py) */
    static final String AGENT_MD5 = AGENT + ".md5";

    /** HMG-API and NEMESIS are never installed together (install/common/lib.sh) */
    static final String NEMESIS = "/system/xbin/nemesis";

    /** /storage/upgrade is 0777, so this app's own uid can write here */
    static final String DONE = "/storage/upgrade/HMGAPI-usbentry.done";
    static final String LOG = "/storage/upgrade/HMGAPI-usbentry.setup.log";

    /** the kernel's id for this boot (world-readable): tells the mark's boot from this one */
    static final String BOOT_ID = "/proc/sys/kernel/random/boot_id";

    @Override
    public void onReceive(Context c, Intent i) {
        // the broadcast is ordered and slow; do the work off the main thread.
        // A named class, not an anonymous one: d8 refuses to dex Boot$1 for API 19.
        new Thread(new Work(goAsync())).start();
    }

    static class Work implements Runnable {
        final PendingResult pr;

        Work(PendingResult pr) {
            this.pr = pr;
        }

        public void run() {
            try {
                arm();
            } catch (Throwable t) {
                note("failed: " + t);
            } finally {
                pr.finish();
            }
        }
    }

    static void arm() throws Exception {
        // armed once for this staging: the agent takes DONE away when its run ends, so a stick
        // staged again (a retry, the next version) arms again. A mark from an earlier boot with
        // no trigger set is a run cut off before the agent removed this app (Mark): armed again.
        // The trigger already set, mark or not, means the agent runs this boot: not armed on top.
        String mark = new File(DONE).exists() ? line(DONE) : null;
        if (mark == null && new File(DONE).exists()) mark = "";   // there but unreadable or empty
        String bootId = line(BOOT_ID);
        String why = Mark.refuse(mark, bootId, sh("/system/bin/getprop", "persist.sys.swverify").contains("mat"));
        if (why != null) {
            note(why);
            return;
        }
        if (mark != null) {
            note("armed on an earlier boot, but the unit restarted before the agent removed this app: arming again ("
                    + (Mark.arms(mark) + 1) + " of at most " + Mark.MAX_ARMS + ")");
        }
        // Without the agent staged, arming would still run the stock set_adb_ip and
        // leave eth0 on 192.168.0.123 -- which breaks wireless CarPlay and Android
        // Auto -- with nothing there to undo it. So: no agent, no trigger.
        if (!new File(AGENT).exists()) {
            note("no agent at " + AGENT + " -- refusing to arm");
            return;
        }
        // The stick's write has no check of its own, so a half-written agent is possible
        // (the updater writes a staged file in pieces). An agent that will not run leaves
        // the owner with silence and eth0 on 192.168.0.123, so compare it against the md5
        // the stick builder wrote beside it. DONE stays unwritten: the next boot retries,
        // and a re-plugged stick writes both files again.
        String want = firstLine(AGENT_MD5), have = md5(AGENT);
        if (want == null || have == null) {
            note("can't check the agent (md5 file " + want + ", agent " + have + ") -- refusing to arm");
            return;
        }
        if (!want.equalsIgnoreCase(have)) {
            note("the agent arrived damaged (md5 " + have + ", want " + want + ") -- refusing to arm.");
            note("Copy the stick's files again and repeat the steps.");
            return;
        }
        // HMG-API and NEMESIS are never installed together: both take over app_process and
        // install-recovery.sh, and running the two is what #397 came out of. install.sh
        // would refuse anyway, but then the trigger is already spent and eth0 is set, so
        // stop here instead and say what to do.
        if (new File(NEMESIS).exists()) {
            note("NEMESIS is installed on this unit -- not arming. Nothing has been changed.");
            note("If HMG-API older than 1.1.0 is on this unit, update it to 1.1.0 first: an older one's uninstall, "
                    + "which the wipe runs, can stop the head unit from starting (github.com/Open-HMG/HMG-API/issues/397).");
            note("Then uninstall NEMESIS (NEMESIS Manager: Wipe NEMESIS), restart, and use the stick again.");
            return;
        }
        // If the stick is still in, the updater has re-extracted the staged files this
        // boot and still holds them open, so init cannot execute the agent:
        //   init: cannot execve('/data/local/tmp/MAT/matagent'): Text file busy
        // Arming anyway would burn the one trigger and leave the owner with silence, so
        // say what to do instead. DONE is not written, so the next boot tries again.
        if (Boolean.TRUE.equals(stickStillIn())) {
            note("a stick with update packages is still in the port -- not arming.");
            note("Remove the stick and restart the unit; nothing has been changed.");
            return;
        }
        note("uid=" + android.os.Process.myUid() + ", agent present, arming");
        note("call: " + sh("/system/bin/service", "call", "com.hkmc.misc", "6", "s16", ARG_SET_MAT));
        Thread.sleep(2000);
        String now = sh("/system/bin/getprop", "persist.sys.swverify");
        note("persist.sys.swverify = " + now);
        if (now.contains("mat")) {
            try {
                new FileWriter(DONE, false).append(Mark.next(mark, bootId) + "\n").close();
            } catch (Throwable ignored) {
            }
            // init's property triggers are live, not only read at boot: the agent
            // starts within seconds of this, on this boot. (It could not have run on
            // the boot that staged it -- the updater still held the files open.)
            note("armed: the agent starts now, on this boot");
        } else {
            note("the property did not take; not marking as done so a later boot retries");
        }
    }

    /**
     * Is a stick carrying update packages still in a USB port?
     *
     * TRUE yes, FALSE no, null could not tell -- and only TRUE stops us, so a car that
     * does not let this app read the stick still follows the normal path.
     */
    static Boolean stickStillIn() {
        boolean looked = false;
        for (String mount : new String[] {"/storage/usb0", "/storage/usb1", "/storage/usb2"}) {
            String[] names = new File(mount).list();
            if (names == null) continue;  // not mounted, or not ours to read
            looked = true;
            for (String n : names) {
                if (n.startsWith("new_system_package_")) return Boolean.TRUE;
            }
        }
        return looked ? Boolean.FALSE : null;
    }

    /** the md5 the stick builder wrote beside the agent, or null */
    static String firstLine(String path) {
        String l = line(path);
        return l == null || l.length() == 0 ? null : l.split("\\s+")[0];
    }

    /** a file's first line, trimmed, or null */
    static String line(String path) {
        try {
            BufferedReader r = new BufferedReader(new InputStreamReader(new FileInputStream(path)));
            try {
                String l = r.readLine();
                return l == null ? null : l.trim();
            } finally {
                r.close();
            }
        } catch (Throwable t) {
            return null;
        }
    }

    /** md5 of a file, lower-case hex, or null. In Java, not through the unit's `md5`: this
     *  app is a plain uid, and it only works because the updater leaves what it extracts
     *  world-readable (the agent tightens its own files to root-only once it runs). */
    static String md5(String path) {
        try {
            MessageDigest d = MessageDigest.getInstance("MD5");
            FileInputStream in = new FileInputStream(path);
            try {
                byte[] b = new byte[8192];
                for (int n; (n = in.read(b)) > 0; ) d.update(b, 0, n);
            } finally {
                in.close();
            }
            StringBuilder sb = new StringBuilder();
            for (byte x : d.digest()) sb.append(Character.forDigit((x >> 4) & 0xf, 16)).append(Character.forDigit(x & 0xf, 16));
            return sb.toString();
        } catch (Throwable t) {
            return null;
        }
    }

    /** logcat on these units holds only seconds, so write it down as well */
    static synchronized void note(String m) {
        Log.i(TAG, m);
        try {
            FileWriter w = new FileWriter(LOG, true);
            w.append(System.currentTimeMillis() + " " + m + "\n");
            w.close();
        } catch (Throwable ignored) {
        }
    }

    static String sh(String... cmd) throws Exception {
        Process p = Runtime.getRuntime().exec(cmd);
        StringBuilder sb = new StringBuilder();
        BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()));
        for (String l; (l = r.readLine()) != null; ) sb.append(l).append(' ');
        BufferedReader e = new BufferedReader(new InputStreamReader(p.getErrorStream()));
        for (String l; (l = e.readLine()) != null; ) sb.append("[err] ").append(l).append(' ');
        return "[" + sb.toString().trim() + "] exit=" + p.waitFor();
    }
}
