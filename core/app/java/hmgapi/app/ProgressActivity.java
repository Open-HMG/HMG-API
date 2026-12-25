package hmgapi.app;

import android.app.Activity;
import android.content.Intent;
import android.graphics.drawable.ClipDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.LayerDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.graphics.Color;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStreamReader;
import java.util.HashMap;
import java.util.Map;

/**
 * The progress screen of an HMG-API install, update or uninstall, on every route (the USB
 * stick, the app's Updates, adb). install.sh and uninstall.sh write /data/hmgapi/public/progress
 * at each step (lib.sh, progress_begin) and start this screen with the car in P; the app's
 * Updates opens it too. It only reads that file: leaving the screen never stops the installer.
 *
 * File: key=value lines. op install|update|uninstall, version, step, steps, text, state
 * running|done|failed, result, restart no|owner|auto, source usb|usbentry|app|adb, pid, shown;
 * from the USB-entry agent (install/usbentry/matagent, progress_set): rescue=1 (it waits for the
 * stick, for the recovery copy), then rescue=done or rescue=none; recovery=armed (a recovery boot
 * someone else set is waiting: no restart; from the first line when the agent found it first).
 */
public class ProgressActivity extends Activity {
    static final String FILE = "/data/hmgapi/public/progress";
    /** extra: only a file written at or after this time (ms) counts; an older one is the last run's */
    static final String SINCE = "since";

    private final Handler tick = new Handler();
    private TextView title, stepLine, stepText, note, result;
    private ProgressBar bar;
    private LinearLayout buttons, list;
    private android.widget.ScrollView scroll;
    private Rail.Mark mark;
    private String listKey = "";
    private long since;
    private int gone;   // polls in a row that found the installer's pid gone
    private String said;   // what Restart now answered: in the note's place, which each poll writes again
    private int saidColor;
    private String shownEnd = "";

    /** open the screen for a run that's about to start (the app's own update) */
    static void openFor(Activity a) {
        openFor(a, System.currentTimeMillis() - 2000);
    }

    /** since: only a progress file written at or after this time (ms) is this run's */
    static void openFor(Activity a, long since) {
        a.startActivity(new Intent(a, ProgressActivity.class).putExtra(SINCE, since));
    }

    /** whether an installer started its progress file at or after since (else it stopped before its first step) */
    static boolean startedSince(long since) {
        File f = new File(FILE);
        return f.isFile() && f.lastModified() >= since;
    }

    /** a run in progress right now (for the app's status light): the file says running and its installer is alive */
    static boolean running() {
        java.util.Map<String, String> m = readFile(0);
        if (m == null || !"running".equals(m.get("state"))) return false;
        int pid = num(m, "pid");
        // no pid (an installer from before it was written): running only while the file is fresh
        // (each step rewrites it); a file cut off by a power loss is marked failed at boot (#564)
        if (pid <= 0) return System.currentTimeMillis() - new File(FILE).lastModified() < 10 * 60 * 1000L;
        return new File("/proc/" + pid).exists();
    }

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        since = getIntent().getLongExtra(SINCE, 0);
        // the glow, one panel in the middle: HMG-API's mark (its light shows the state), the title,
        // the bar, the steps (each a square: done, now, to come), what to do, the buttons
        LinearLayout outer = Ui.row(this);
        outer.setGravity(Gravity.CENTER);
        outer.setBackground(Ui.glow());
        outer.setPadding(0, Ui.dp(this, 16), 0, Ui.dp(this, 16));
        LinearLayout panel = Ui.panel(Ui.row(this), 40);
        panel.setGravity(Gravity.TOP);
        mark = new Rail.Mark(this);
        LinearLayout.LayoutParams ml = new LinearLayout.LayoutParams(Ui.dp(this, 150), Ui.dp(this, 150));
        ml.rightMargin = Ui.dp(this, 40);
        panel.addView(mark, ml);
        // the panel's right side: a scrolling middle (steps, a wrapped result, the note) with the
        // buttons pinned below it. Six steps, a wrapped result and a three-line note are about a
        // 720-pixel screen's height: the middle scrolls and the buttons stay on screen.
        // the full-screen parent already limits the height (outer, panel): no more taken off here
        Ui.FitColumn side = new Ui.FitColumn(this, 0);
        panel.addView(side, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        scroll = new android.widget.ScrollView(this);
        scroll.setVerticalFadingEdgeEnabled(false);
        scroll.setScrollbarFadingEnabled(false);
        LinearLayout page = Ui.column(this);
        scroll.addView(page);
        side.addView(scroll, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        outer.addView(panel, new LinearLayout.LayoutParams(Ui.wide(this, 1240, 0.9f), LinearLayout.LayoutParams.WRAP_CONTENT));
        setContentView(outer);
        Ui.text(page, "HMG-API", 18, true, Ui.GREY).setPadding(0, 0, 0, 0);
        title = Ui.text(page, "", 34, true, Ui.TEXT);
        Ui.gap(page, 12);
        bar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        Drawable back = Ui.box(this, Color.rgb(36, 50, 42), 0, 7);
        Drawable front = new ClipDrawable(Ui.box(this, Ui.ACCENT, 0, 7), Gravity.LEFT, ClipDrawable.HORIZONTAL);
        LayerDrawable layers = new LayerDrawable(new Drawable[] {back, front});
        layers.setId(0, android.R.id.background);
        layers.setId(1, android.R.id.progress);
        bar.setProgressDrawable(layers);
        page.addView(bar, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Ui.dp(this, 14)));
        Ui.gap(page, 8);
        stepLine = Ui.text(page, "", 19, false, Ui.GREY);
        list = Ui.column(this);
        page.addView(list);
        stepText = Ui.text(page, "", 24, false, Ui.TEXT);
        Ui.gap(page, 8);
        result = Ui.text(page, "", 22, true, Ui.TEXT);
        note = Ui.text(page, "", 20, false, Ui.WARN);
        // the buttons are pinned below the scroll (side), not in the scrolling page, so a tall
        // panel or a re-layout can't push them off the screen
        buttons = Ui.row(this);
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        bl.topMargin = Ui.dp(this, 8);
        side.addView(buttons, bl);
        show(read());   // filled in at once, not first at the next poll
    }

    /**
     * The step list: each step a square, green with a tick when done, the logo's green outline
     * for the one running (yellow when it stopped there, red when it failed there), dim to come.
     * names null (an installer this app doesn't know): only the current step, in stepText.
     */
    private void steps(String[] names, int step, String state) {
        String key = (names == null ? "-" : names.length) + "/" + step + "/" + state;
        if (key.equals(listKey)) return;
        listKey = key;
        list.removeAllViews();
        stepText.setVisibility(names == null ? View.VISIBLE : View.GONE);
        if (names == null) return;
        boolean done = "done".equals(state);
        for (int i = 1; i <= names.length; i++) {
            boolean past = done || i < step, now = !done && i == step;
            int c = past ? Ui.ACCENT : now ? ("running".equals(state) ? Ui.GREEN : "failed".equals(state) ? Ui.ERROR : Ui.WARN)
                    : Color.rgb(58, 72, 64);
            LinearLayout r = Ui.row(this);
            r.setPadding(0, Ui.dp(this, 5), 0, Ui.dp(this, 5));
            TextView sq = new TextView(this);
            Ui.size(sq, 18);
            sq.setGravity(Gravity.CENTER);
            sq.setTypeface(Ui.bold());
            sq.setText(past || now ? "" : String.valueOf(i));
            sq.setTextColor(past ? Ui.ON_ACCENT : Ui.GREY);
            sq.setBackground(past ? Ui.tickBox(this, c, Ui.ON_ACCENT, 9, -1) : Ui.box(this, now ? Color.argb(40, Color.red(c), Color.green(c), Color.blue(c)) : 0, c, 9));
            LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(Ui.dp(this, 36), Ui.dp(this, 36));
            sl.rightMargin = Ui.dp(this, 18);
            r.addView(sq, sl);
            TextView t = new TextView(this);
            t.setText(names[i - 1]);
            Ui.size(t, now ? 22 : 20);
            t.setTextColor(now ? Ui.TEXT : past ? Ui.GREY : Ui.OFF);
            if (now) t.setTypeface(Ui.bold());
            r.addView(t);
            list.addView(r);
        }
    }

    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        setIntent(i);
        since = i.getLongExtra(SINCE, 0);
        shownEnd = "";
        said = null;
        show(read());
    }

    // polled while it can be seen, not only while it's in front: the car's popups (an agent's
    // message, the car's own update program reading a stick) pause it while it still shows, and a
    // screen rebuilt under one (its process restarted) then showed only its frame and HMG-API's
    // mark, which draws itself: no title, bar, steps or restart buttons (alpha.1, a US Ioniq 5)
    @Override
    protected void onStart() {
        super.onStart();
        tick.removeCallbacks(poll);
        tick.post(poll);
    }

    @Override
    protected void onStop() {
        super.onStop();
        tick.removeCallbacks(poll);
    }

    private final Runnable poll = new Runnable() {
        @Override
        public void run() {
            show(read());
            tick.postDelayed(this, 500);
        }
    };

    /** the file's lines, or null when there's none (or only an older run's) */
    private Map<String, String> read() {
        return readFile(since);
    }

    private static Map<String, String> readFile(long since) {
        File f = new File(FILE);
        if (!f.isFile() || (since > 0 && f.lastModified() < since)) return null;
        Map<String, String> m = new HashMap<String, String>();
        BufferedReader r = null;
        try {
            r = new BufferedReader(new InputStreamReader(new FileInputStream(f), "UTF-8"));
            for (String l; (l = r.readLine()) != null; ) {
                int e = l.indexOf('=');
                if (e > 0) m.put(l.substring(0, e), l.substring(e + 1));
            }
        } catch (Exception e) {
            return null;
        } finally {
            try {
                if (r != null) r.close();
            } catch (Exception ignored) {
            }
        }
        return m;
    }

    private static int num(Map<String, String> m, String k) {
        try {
            return Integer.parseInt(m.get(k));
        } catch (Exception e) {
            return 0;
        }
    }

    private static String get(Map<String, String> m, String k) {
        String v = m.get(k);
        return v == null ? "" : v;
    }

    /** both USB routes: the DSP stick ("usb") and the USB entry one ("usbentry"). */
    private static boolean fromStick(String source) {
        return "usb".equals(source) || "usbentry".equals(source);
    }

    private void show(Map<String, String> m) {
        if (m == null) {
            mark.status(since > 0 ? Rail.UPDATING : Rail.OK);
            steps(null, 0, "");
            title.setText(since > 0 ? "Starting…" : "Nothing is being installed");
            bar.setVisibility(since > 0 ? View.VISIBLE : View.GONE);
            bar.setMax(1);
            bar.setProgress(0);
            stepLine.setText("");
            stepText.setText("");
            result.setText("");
            note.setText("");
            if (since == 0) end("none", "no");
            return;
        }
        String op = get(m, "op"), v = get(m, "version"), state = get(m, "state"), source = get(m, "source");
        if (!"done".equals(state)) said = null;   // another run since: its own words
        String noun = "update".equals(op) ? "update" : "uninstall".equals(op) ? "uninstall" : "install";
        String name = v.isEmpty() ? "HMG-API" : "HMG-API " + v;
        int step = num(m, "step"), steps = Math.max(1, num(m, "steps"));
        bar.setVisibility(View.VISIBLE);
        bar.setMax(steps);
        bar.setProgress(Math.min(step, steps));
        if ("running".equals(state)) {
            int pid = num(m, "pid");
            gone = pid > 0 && !new File("/proc/" + pid).exists() ? gone + 1 : 0;
        }
        String[] names = Steps.of(op, steps, step, "running".equals(state) ? get(m, "text") : null);
        boolean alive = "running".equals(state) && gone < 3;
        steps(names, step, alive ? "running" : "running".equals(state) ? "stopped" : state);
        mark.status(alive ? Rail.UPDATING : "done".equals(state) ? Rail.OK : "running".equals(state) ? Rail.APPLY : Rail.PROBLEM);
        if (alive) {
            title.setText("update".equals(op) ? "Updating HMG-API" + (v.isEmpty() ? "" : " to " + v)
                    : "uninstall".equals(op) ? "Uninstalling HMG-API" : "Installing " + name);
            stepLine.setText(step > 0 ? "Step " + step + " of " + steps : "");
            stepText.setText(get(m, "text"));
            result.setText("");
            note.setTextColor(Ui.WARN);
            note.setText("Keep the car in P and switched on" + ("usb".equals(source) ? ", and leave the USB stick in." : ".")
                    + "\nYou can leave this screen: the " + noun + " goes on.");
            end("running", "no");
        } else if ("running".equals(state)) {
            title.setText("The " + noun + " stopped before it finished");
            stepLine.setText("At step " + step + " of " + steps);
            stepText.setText(get(m, "text"));
            result.setTextColor(Ui.WARN);
            result.setText("The head unit may have restarted or lost power while it ran.");
            note.setTextColor(Ui.GREY);
            note.setText("Open HMG-API to see its status, and run the " + noun
                    + (fromStick(source) ? " again from the USB stick." : " again."));
            end("stopped", "no");
        } else if ("done".equals(state)) {
            title.setText("uninstall".equals(op) ? "HMG-API uninstalled" : "update".equals(op) ? name + " updated" : name + " installed");
            stepLine.setText("");
            stepText.setText("");
            result.setTextColor(Ui.GREEN);
            result.setText(get(m, "result"));
            String restart = get(m, "restart");
            if (!get(m, "lost").isEmpty()) {
                // the next start would run no zygote (lib.sh progress_end, zygote_lost: #397's window):
                // a restart is what would lose the unit, so no restart button here
                note.setTextColor(Ui.WARN);
                note.setText(Park.LOST_TEXT);
                end("done", "no");
                return;
            }
            if ("armed".equals(get(m, "recovery"))) {
                // the next restart would go into a recovery someone else set and look like HMG-API's
                // doing: the agent's toast says the same, so no restart button here
                note.setTextColor(Ui.WARN);
                note.setText("This head unit has a recovery boot waiting that HMG-API didn't set. Don't restart it yet: ask for help at github.com/Open-HMG/HMG-API.");
                end("done", "no");
                return;
            }
            note.setTextColor(Ui.TEXT);
            // usbentry: the stick is out while it installs; with rescue=1 its agent waits 10 minutes for
            // it to come back and puts the recovery copy on it (install/usbentry/matagent, rescue_to_stick),
            // then says done (on the stick) or none (no stick came, or the copy failed)
            String rescue = get(m, "rescue");
            note.setText("auto".equals(restart) ? "The head unit restarts by itself in a few seconds. Take the USB stick out once it has."
                    : "owner".equals(restart) && "1".equals(rescue)
                        ? "Before restarting, put the USB stick back in for a minute: HMG-API keeps a recovery copy on it and says when it's done. Then take it out, keep it, and restart the head unit to finish."
                    : "owner".equals(restart) && "done".equals(rescue)
                        ? "The recovery copy is on the USB stick. Take the stick out and keep it, then restart the head unit to finish."
                    : "owner".equals(restart) && "none".equals(rescue)
                        ? "No recovery copy was made: HMG-API's Settings can make a recovery stick later. Restart the head unit to finish."
                    : "owner".equals(restart) ? "Restart the head unit to finish." : "");
            if (said != null) say(said, saidColor);
            end("done", restart);
        } else {
            title.setText("HMG-API wasn't " + ("update".equals(op) ? "updated" : "uninstall".equals(op) ? "uninstalled" : "installed"));
            stepLine.setText(step > 0 ? "At step " + step + " of " + steps : "");
            stepText.setText(get(m, "text"));
            result.setTextColor(Ui.ERROR);
            result.setText(get(m, "result"));
            note.setTextColor(Ui.GREY);
            note.setText("usb".equals(source) ? "The full log is HMGAPI/install.log on the USB stick."
                    : "usbentry".equals(source) ? "Within 10 minutes, put a USB stick in: HMG-API copies its log there (HMGAPI-usbentry.log). After that, the log is /data/hmgapi/usbentry.log on the head unit."
                    : "Its FAIL and warning lines are in HMG-API's Logs; the full log is /data/hmgapi/install.log on the head unit.");
            end("failed", "no");
        }
    }

    /** the buttons for a state, made once per state */
    private void end(String state, String restart) {
        String key = state + "/" + restart;
        if (key.equals(shownEnd)) return;
        shownEnd = key;
        buttons.removeAllViews();
        if ("running".equals(state)) {
            Ui.button(buttons, "Leave this screen", new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    finish();
                }
            });
            return;
        }
        if ("owner".equals(restart)) {
            Ui.button(buttons, "Restart now", true, new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    restart();
                }
            });
        }
        if ("failed".equals(state) || "stopped".equals(state)) {
            Ui.button(buttons, "Open HMG-API", true, new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    startActivity(new Intent(ProgressActivity.this, MainActivity.class));
                    finish();
                }
            });
        }
        if (!"auto".equals(restart)) {
            Ui.button(buttons, "owner".equals(restart) ? "Later" : "Close", new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    finish();
                }
            });
        }
        // the buttons are pinned below the scroll; the middle shows its end, the result and what to
        // do next (put the stick back in, restart), which sit at the bottom of a tall page
        scroll.post(new Runnable() {
            @Override
            public void run() {
                scroll.fullScroll(View.FOCUS_DOWN);
            }
        });
    }

    /** the note, until another run starts (not only until the next poll, half a second later) */
    private void say(String text, int color) {
        said = text;
        saidColor = color;
        note.setTextColor(color);
        note.setText(text);
    }

    private void restart() {
        say("Restarting…", Ui.TEXT);
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                Hmgapid.Result r = Hmgapid.call("reboot");
                // the installer says it's done a moment before it ends, and hmgapid waits for its end
                for (int i = 0; i < 10 && r.code == UpdatesActivity.LOCK_HELD; i++) {
                    Thread.sleep(1000);
                    r = Hmgapid.call("reboot");
                }
                return r;
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                if (e == null && r.code == Park.LOST) {   // hmgapid's own check (#397): never "restart it yourself"
                    say(Park.LOST_TEXT, Ui.WARN);
                } else if (e == null && r.code == UpdatesActivity.LOCK_HELD) {   // never "restart it yourself": that cuts it off
                    say("An HMG-API install or uninstall is still running. Tap Restart now again once it has finished.", Ui.WARN);
                } else if (e != null || r.code != 0) {
                    say("Couldn't restart: " + (e != null ? e.getMessage() : r.output.trim())
                            + ". Restart the head unit yourself.", Ui.WARN);
                }
            }
        }.start(this);
    }
}
