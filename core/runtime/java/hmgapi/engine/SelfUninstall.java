package hmgapi.engine;

import java.io.File;

/**
 * engine uninstall-hmgapi [--purge]: the app's Uninstall button. Runs the installed
 * uninstaller, /data/hmgapi/uninstall.sh, as the adb and USB routes do, and passes its
 * output on. The uninstaller writes the progress screen's file, warns out of P and goes on
 * (the way back to stock is never refused), and removes the app at its last step: the
 * app's connection goes then, and hmgapid lets an engine run finish without its client.
 *
 * The uninstaller runs `hmgapid engine recover` and `engine restore` itself, through the
 * daemon, which doesn't pass this run's lock on (HMGAPI_ENGINE_LOCKED): this run lets go
 * of the lock first, or those would wait on it and fail. uninstall.sh's own install lock
 * keeps a second install or uninstall out (exit 77).
 */
final class SelfUninstall {
    private SelfUninstall() {
    }

    static int run(Engine e, String[] args) throws Exception {
        boolean purge = false;
        for (int i = 1; i < args.length; i++) {
            if ("--purge".equals(args[i])) purge = true;
            else {
                e.out.add("usage: engine uninstall-hmgapi [--purge]");
                return 2;
            }
        }
        File script = new File(e.data, "uninstall.sh");
        if (!script.isFile()) {
            e.out.add("refused: no uninstaller at /data/hmgapi/uninstall.sh. Uninstall with the USB stick instead "
                    + "(an empty file named UNINSTALL in its HMGAPI folder).");
            return 1;
        }
        Engine.unlock();
        ProcessBuilder pb = purge ? new ProcessBuilder("/system/bin/sh", script.getPath(), "--purge")
                : new ProcessBuilder("/system/bin/sh", script.getPath());
        if (e.host) {
            pb.command().set(0, "sh");
            pb.environment().put("ROOT", e.root);
            pb.environment().put("CAPCHECK", "0");
        }
        pb.environment().remove(Engine.LOCKED_ENV);
        pb.environment().put("HMGAPI_SOURCE", "app");   // the progress screen: the owner restarts
        pb.redirectErrorStream(true);
        Process pr = pb.start();
        pr.getOutputStream().close();
        String text = new String(Engine.readAll(pr.getInputStream()), "UTF-8");
        int rc = pr.waitFor();
        for (String l : text.split("\n")) if (!l.isEmpty()) e.out.add(l);
        return rc;
    }
}
