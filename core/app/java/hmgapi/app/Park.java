package hmgapi.app;

import android.app.Activity;
import android.content.DialogInterface;

/**
 * Steps that only start with the car in P: a restart (it takes the reverse camera's picture
 * away for about a minute), and anything that changes /system or stops system apps for a
 * while (an apply, an install, an HMG-API update), which a shift into reverse can cut off half
 * done. The gear comes from HMG-API's vehicle reading (hmgapid `vehicle gear.park`). Not in P:
 * the owner is told to shift to P, and nothing starts. No reading on this car: the warning
 * plus override (the owner says the car is in P, and the step runs with --gear-unknown-ok).
 * hmgapid's reboot and the engine check again (hmgapi.engine.ParkGate: exit codes 75 and 76), so
 * a shift between the check here and the step still stops it. Both also refuse while an HMG-API
 * install or uninstall runs (77, UpdatesActivity.LOCK_HELD).
 */
final class Park {
    private Park() {}

    static final int NOT_PARKED = 75;
    static final int UNKNOWN = 76;
    /** hmgapid reboot: the next start would run no zygote (#397), so it doesn't restart */
    static final int LOST = 78;
    static final String LOST_TEXT = "Don't restart the head unit: Android may not start again as it is now. "
            + "Ask for help at github.com/Open-HMG/HMG-API before any restart.";
    static final String OVERRIDE = "--gear-unknown-ok";
    static final String STAY = "Keep the car in P until it's done.";

    interface Go {
        /** the step itself; unknownOk: add OVERRIDE (no gear reading, the owner said go on) */
        void go(boolean unknownOk);
    }

    /** what: the step, for the messages ("Restarting the head unit") */
    static void then(final Activity a, final String what, final Go go) {
        new Ui.Job<Integer>() {
            @Override
            Integer work() throws Exception {
                Hmgapid.Result r = Hmgapid.call("vehicle", "gear.park");
                return r.code == 0 ? parse(r.output) : -1;
            }

            @Override
            void done(Integer g, Exception e) {
                int v = e != null || g == null ? -1 : g;
                if (v == 1) go.go(false);
                else if (v == 0) notParked(a, what);
                else unknown(a, what, go);
            }
        }.start(a);
    }

    /** hmgapid's answer, "gear.park 1" ("-" when the car didn't answer): 1, 0, or -1 */
    static int parse(String out) {
        for (String l : out.split("\n")) {
            l = l.trim();
            if (l.equals("gear.park 1")) return 1;
            if (l.equals("gear.park 0")) return 0;
        }
        return -1;
    }

    /**
     * The gear as squares, P R N D: P outlined yellow, and "?" in it when the car gives no reading.
     * HMG-API reads only whether the car is in P (gear.park), so no other letter is lit.
     */
    static android.view.View gears(android.content.Context c, boolean unknown) {
        android.widget.LinearLayout row = Ui.row(c);
        for (String g : new String[] { "P", "R", "N", "D" }) {
            android.widget.TextView t = new android.widget.TextView(c);
            boolean p = g.equals("P");
            t.setText(p && unknown ? "?" : g);
            Ui.size(t, p ? 30 : 26);
            t.setTypeface(Ui.bold());
            t.setGravity(android.view.Gravity.CENTER);
            t.setTextColor(p ? Ui.WARN : android.graphics.Color.rgb(111, 122, 116));
            if (p) {
                // where to go, not where the car is: a dashed outline, nothing lit
                android.graphics.drawable.GradientDrawable d = new android.graphics.drawable.GradientDrawable();
                d.setCornerRadius(Ui.dp(c, 16));
                d.setStroke(Math.max(2, Ui.dp(c, 3)), Ui.WARN, Ui.dp(c, 10), Ui.dp(c, 7));
                t.setBackground(d);
            } else {
                t.setBackground(Ui.box(c, android.graphics.Color.rgb(38, 48, 43), 0, 16));
            }
            android.widget.LinearLayout.LayoutParams lp = new android.widget.LinearLayout.LayoutParams(Ui.dp(c, 70), Ui.dp(c, 70));
            lp.rightMargin = Ui.dp(c, 10);
            row.addView(t, lp);
        }
        android.widget.TextView to = Ui.text(row, unknown ? "Is it in P?" : "Shift to P", 20, true, Ui.WARN);
        to.setPadding(Ui.dp(c, 8), 0, 0, 0);
        return row;
    }

    /**
     * Typing (a Wi-Fi password): only in P, as it's the driver's screen. what: "a Wi-Fi password". No
     * reading on this car: the owner says it's in P, as for the steps above. read: run once the gear is read.
     */
    static void toType(final Activity a, final String what, final Runnable read, final Runnable go) {
        new Ui.Job<Integer>() {
            @Override
            Integer work() throws Exception {
                Hmgapid.Result r = Hmgapid.call("vehicle", "gear.park");
                return r.code == 0 ? parse(r.output) : -1;
            }

            @Override
            void done(Integer g, Exception e) {
                read.run();
                int v = e != null || g == null ? -1 : g;
                if (v == 1) {
                    go.run();
                } else if (v == 0) {
                    new Ui.Ask(a).setTitle("Shift to P first").setLead(gears(a, false))
                            .setMessage("You can type " + what + " with the car in P.").setPositiveButton("OK", null).show();
                } else {
                    new Ui.Ask(a).setTitle("Is the car in P?").setLead(gears(a, true))
                            .setMessage("HMG-API can't read the gear on this car. Type " + what + " only with the car in P.")
                            .setNegativeButton("Cancel", null)
                            .setPositiveButton("It's in P: go on", new DialogInterface.OnClickListener() {
                                @Override
                                public void onClick(DialogInterface d, int which) {
                                    go.run();
                                }
                            }).show();
                }
            }
        }.start(a);
    }

    static void notParked(Activity a, String what) {
        new Ui.Ask(a).setTitle("Shift to P first").setLead(gears(a, false))
                .setMessage(what + " only starts with the car in P: shifting into reverse while it runs can cut it off "
                        + "half done, and a restart takes the reverse camera's picture away for about a minute. Nothing was changed.")
                .setPositiveButton("OK", null).show();
    }

    static void unknown(Activity a, final String what, final Go go) {
        new Ui.Ask(a).setTitle("Is the car in P?").setLead(gears(a, true))
                .setMessage("HMG-API can't read the gear on this car, so it can't check that it's in P. " + what
                        + " should only run in P: shifting into reverse while it runs can cut it off half done, and a "
                        + "restart takes the reverse camera's picture away for about a minute.\n\nPut the car in P. " + STAY)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("It's in P: go on", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int which) {
                        go.go(true);
                    }
                }).show();
    }

    /**
     * An op the engine or hmgapid refused for the gear (75, 76), or a restart hmgapid refused
     * because the next start would run no zygote (78), or either because an install or uninstall
     * is running (77): said here, true. For 76 the owner may go on: retry runs the step again with
     * OVERRIDE.
     */
    static boolean refused(Activity a, Hmgapid.Result r, String what, Go retry) {
        if (r == null) return false;
        if (r.code == NOT_PARKED) {
            notParked(a, what);
            return true;
        }
        if (r.code == UNKNOWN) {
            unknown(a, what, retry);
            return true;
        }
        if (r.code == UpdatesActivity.LOCK_HELD) {
            new Ui.Ask(a).setTitle("An install or uninstall is running")
                    .setMessage(what + " waits until HMG-API's install, update or uninstall is done: now, it could leave "
                            + "the head unit half changed. Nothing was changed: try again once it has finished.")
                    .setPositiveButton("OK", null).show();
            return true;
        }
        if (r.code == LOST) {
            new Ui.Ask(a).setTitle("Don't restart the head unit").setMessage(LOST_TEXT + "\n\n" + r.output.trim())
                    .setPositiveButton("OK", null).show();
            return true;
        }
        return false;
    }

    /** a command with OVERRIDE added when asked */
    static String[] with(boolean unknownOk, String... cmd) {
        if (!unknownOk) return cmd;
        String[] c = new String[cmd.length + 1];
        System.arraycopy(cmd, 0, c, 0, cmd.length);
        c[cmd.length] = OVERRIDE;
        return c;
    }

    /** Restart the head unit: asked first, then only in P (every restart button: Main, Updates) */
    static void confirmRestart(final Activity a) {
        new Ui.Ask(a)
                .setTitle("Restart the head unit?")
                .setMessage("The screen goes dark for about a minute, and the reverse camera's picture with it, so this "
                        + "only runs with the car in P. Don't use it with navigation or a call active.")
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Restart", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int which) {
                        restart(a);
                    }
                })
                .show();
    }

    /** the restart itself, after the owner's yes: the gear, then hmgapid reboot */
    static void restart(final Activity a) {
        then(a, RESTART, new Go() {
            @Override
            public void go(boolean unknownOk) {
                restartNow(a, unknownOk);
            }
        });
    }

    static final String RESTART = "Restarting the head unit";

    /** hmgapid reboot, which checks the gear again (a shift since the check here: said, nothing done) */
    static void restartNow(final Activity a, final boolean unknownOk) {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call(with(unknownOk, "reboot"));
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                if (e == null && r.code == 0) return;
                if (e == null && refused(a, r, RESTART, new Go() {
                    @Override
                    public void go(boolean ok) {
                        restartNow(a, ok);
                    }
                })) return;
                new Ui.Ask(a).setTitle("Couldn't restart")
                        .setMessage(e != null ? "hmgapid isn't running (" + e.getMessage() + ")" : r.output.trim())
                        .setPositiveButton("OK", null).show();
            }
        }.start(a);
    }
}
