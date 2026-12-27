package hmgapi.app;

/**
 * What the USB stick screen (UpdatesActivity) says on a zip's card, from one entry of
 * `engine usb-scan`: its status line, its button (null: none), and the line saying why it can't
 * be installed (null: it can, or the status line says so, "older than the installed"). Every zip
 * the scan lists gets a card, so the screen never counts zips it doesn't show: a status this app
 * doesn't know (a newer engine) says so instead of passing for an older version. Plain Java, no
 * Android: core/app/stick-test.sh runs it on the host against the engine's own scan.
 */
final class StickCard {
    /** the status line's tone */
    static final int GOOD = 0, PLAIN = 1, BAD = 2;

    final String what, button, why;
    final int tone;
    /** the button is the main action (filled), not a reinstall */
    final boolean primary;

    private StickCard(String what, int tone, String button, boolean primary, String why) {
        this.what = what;
        this.tone = tone;
        this.button = button;
        this.primary = primary;
        this.why = why;
    }

    /** strings as the scan gives them ("" for none); anyCar: what "Install anyway" would do, or "" */
    static StickCard of(String kind, String status, String version, String installed, String reason, String anyCar) {
        boolean hmgapi = "hmgapi".equals(kind);
        if ("refused".equals(status)) {
            String why = reason.replaceFirst("\\. To install it anyway.*$", "");
            return new StickCard("Can't install", BAD, anyCar.isEmpty() ? null : "Install anyway\u2026", false,
                    why.isEmpty() ? "HMG-API didn't say why: check the stick again." : why);
        }
        if ("new".equals(status)) {
            return new StickCard((hmgapi ? "HMG-API " : "New mod  \u00b7  ") + version, GOOD, hmgapi ? "Update HMG-API" : "Install", true, null);
        }
        if ("update".equals(status)) {
            return new StickCard("Update " + installed + "  \u2192  " + version, GOOD, hmgapi ? "Update HMG-API" : "Update", true, null);
        }
        if ("same".equals(status)) {
            return new StickCard(version + ", installed", PLAIN, hmgapi ? "Reinstall HMG-API" : "Reinstall", false, null);
        }
        if ("older".equals(status)) {
            return new StickCard(version + ", older than the installed " + installed, PLAIN, null, false, null);
        }
        return new StickCard("Can't tell what installing it would do", BAD, null, false,
                "The scan gave it no status this app knows (" + (status.isEmpty() ? "none" : status)
                        + "): check the stick again, or update HMG-API.");
    }

    /** a card for a zip whose entry this screen couldn't draw */
    static StickCard broken(String error) {
        return new StickCard("Can't show this zip", BAD, null, false,
                "Couldn't read its entry in the scan (" + error + "): check the stick again.");
    }

    /**
     * For the test: one zip per line on stdin, tab-separated (file, kind, status, version,
     * installed, reason, any_car); prints "file: what | button | why" (UTF-8) for each.
     */
    public static void main(String[] args) throws Exception {
        java.io.BufferedReader in = new java.io.BufferedReader(new java.io.InputStreamReader(System.in, "UTF-8"));
        java.io.PrintStream out = new java.io.PrintStream(System.out, true, "UTF-8");
        for (String l; (l = in.readLine()) != null;) {
            String[] f = (l + "\t\t\t\t\t\t\t").split("\t", -1);
            StickCard c = of(f[1], f[2], f[3], f[4], f[5], f[6]);
            out.println(f[0] + ": " + c.what + " | " + (c.button == null ? "-" : c.button) + " | " + (c.why == null ? "-" : c.why));
        }
    }
}
