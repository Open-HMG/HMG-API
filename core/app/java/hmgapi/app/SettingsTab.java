package hmgapi.app;

import android.content.DialogInterface;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.Switch;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;

/**
 * HMG-API's own settings, by category: Vehicle (the owner's switches for mods'
 * commands), Wi-Fi (the car's Wi-Fi and home Wi-Fi), Phone projection (what mods set), Hook map (this car's map,
 * checks, mapping it from its own files), Safety (every mod off: engine safe; what no mod may touch), Recovery
 * stick (engine rescue-stick), About. Updates (the catalogue's, USB, the car's own over-the-air ones) are
 * Get mods' (Updates). The switches are kept by hmgapid (allow <name>).
 */
final class SettingsTab {
    static final String[] CATS = { "Vehicle", "Wi-Fi", "Phone projection", "Hook map", "Safety", "Recovery stick", "About" };
    final MainActivity a;
    LinearLayout cats, page;
    static final int SAFE = 4;   // CATS: Safety (safe mode, what no mod may touch)
    static int current;   // the category shown last, kept while the app runs

    SettingsTab(MainActivity a) {
        this.a = a;
    }

    View view() {
        LinearLayout root = Ui.row(a);
        root.setGravity(0);
        LinearLayout side = Ui.panel(Ui.column(a), 16);
        cats = Ui.scrolling(side, 1, LinearLayout.LayoutParams.MATCH_PARENT);
        ((View) cats.getParent()).setVerticalScrollBarEnabled(false);   // a short list: no scrollbar flashing on it
        root.addView(side, new LinearLayout.LayoutParams(Ui.dp(a, 380), LinearLayout.LayoutParams.MATCH_PARENT));
        LinearLayout right = Ui.panel(Ui.column(a), 0);
        page = Ui.scrolling(right, 1, LinearLayout.LayoutParams.MATCH_PARENT);
        page.setPadding(Ui.dp(a, 36), Ui.dp(a, 26), Ui.dp(a, 36), Ui.dp(a, 26));
        LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1);
        rl.leftMargin = Ui.dp(a, 22);
        root.addView(right, rl);
        show(current);
        return root;
    }

    void show(int n) {
        if (n < 0 || n >= CATS.length) n = 0;
        current = n;
        cats.removeAllViews();
        for (int i = 0; i < CATS.length; i++) {
            final int k = i;
            TextView t = Ui.text(cats, CATS[i], 21, i == n, i == n ? Ui.GREEN : Ui.TEXT);
            t.setPadding(Ui.dp(a, 22), Ui.dp(a, 18), Ui.dp(a, 12), Ui.dp(a, 18));
            t.setBackground(i == n ? Ui.cardBack(a, true) : null);
            LinearLayout.LayoutParams tl = (LinearLayout.LayoutParams) t.getLayoutParams();
            if (tl == null) tl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            tl.bottomMargin = Ui.dp(a, 6);
            t.setLayoutParams(tl);
            t.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    show(k);
                }
            });
        }
        page.removeAllViews();
        Ui.title(page, CATS[n]);
        String c = CATS[n];
        if ("Vehicle".equals(c)) vehicle();
        else if ("Wi-Fi".equals(c)) homeWifi();
        else if ("Phone projection".equals(c)) projection();
        else if ("Hook map".equals(c)) hookMap();
        else if ("Safety".equals(c)) safeMode();
        else if ("Recovery stick".equals(c)) recovery();
        else about();
    }

    /** engine rescue-stick: this unit's stock app_process to HMGAPI-RESCUE/ on the USB stick */
    void recovery() {
        Ui.text(page, "Makes a USB stick that brings Android back if HMG-API's copy of a core Android file (app_process) "
                + "is ever lost and the head unit stops at the logo. It copies this head unit's own stock file to the "
                + "folder HMGAPI-RESCUE on the stick. Keep the stick; if it's ever needed, plug it in and switch the car "
                + "on. FAT32, exFAT and NTFS sticks work. The stick you installed HMG-API with already has it. It writes to every "
                + "USB stick plugged in, a music stick too (one small folder, nothing else changed), so take out any you "
                + "don't want it on.", 16, false, Ui.GREY);
        final TextView msg = Ui.text(page, "", 18, false, Ui.TEXT);
        Ui.button(page, "Make a recovery stick", new View.OnClickListener() {
            @Override
            public void onClick(final View v) {
                v.setEnabled(false);
                msg.setText("Writing to the USB stick…");
                new Ui.Job<Hmgapid.Result>() {
                    @Override
                    Hmgapid.Result work() throws Exception {
                        return Hmgapid.call(60000, "engine", "rescue-stick");
                    }

                    @Override
                    void done(Hmgapid.Result r, Exception e) {
                        v.setEnabled(true);
                        if (e != null) { msg.setText("Couldn't make it: " + e.getMessage()); return; }
                        StringBuilder t = new StringBuilder(r.code == 0 ? "Done. Keep this stick somewhere safe.\n" : "");
                        for (String l : r.output.split("\n")) if (l.startsWith("rescue-stick: ")) t.append(l.substring(14)).append('\n');
                        msg.setText(t.toString().trim());
                    }
                }.start(a);
            }
        });
    }

    void owner(String title, String about, String label, String name, boolean inverted, Runnable changed) {
        Ui.heading(page, title);
        Ui.text(page, about, 16, false, Ui.GREY);
        Switch sw = Ui.switchRow(page, label);
        Ui.allowSwitch(a, sw, name, inverted, changed);
        Ui.line(page);
    }

    void vehicle() {
        owner("Commands from mods", "The first time a mod uses a car command (seat heat, charge door, ambient light…) HMG-API asks "
                + "you on screen, once per mod and command. Giving back what a mod took (release, stop, off) never asks.",
                "Ask before a mod's first command", "trust_commands", true, null);
        Ui.button(page, "Forget my answers (ask again)", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                new Ui.Job<Hmgapid.Result>() {
                    @Override
                    Hmgapid.Result work() throws Exception {
                        return Hmgapid.call("allow", "commands_reset", "on");
                    }

                    @Override
                    void done(Hmgapid.Result r, Exception e) {
                        a.message("Answers", e == null && r.code == 0 ? "Forgotten: mods ask again." : "Couldn't forget them.");
                    }
                }.start(a);
            }
        });
        Ui.line(page);
        owner("Startup notice", "Lets a mod dismiss the notice the car shows at start, which the driver is meant to read and "
                + "accept. It uses a factory function with no known way to undo it; only in P, once per start.",
                "Allow mods to dismiss it", "startup_notice", false, null);
        owner("Ambient light", "Mods that change the ambient light put your colour or theme and brightness back when they let "
                + "go; a change you make in the car's menu becomes the one they put back. Turn this on to keep every mod off the light.",
                "Block mod light control", "block_ambient_light", false, null);
        parkRule();
    }

    /** the owner's parked rule (hmgapid park-rule): when mods that asked for it put things away */
    static final String[][] PARK_RULES = {
        { "door", "A door opened, then all closed (you got out)" },
        { "closed", "All doors closed" },
        { "60", "All doors closed for 1 minute" },
        { "300", "All doors closed for 5 minutes" },
    };

    void parkRule() {
        Ui.heading(page, "When the car is parked");
        Ui.text(page, "Mods can tidy up when you park and leave: Wireless CarPlay + Android Auto ends the phone's session, "
                + "so your phone lets go of the car. Each choice also needs the car off and in P. The head unit stays on for a while "
                + "after you switch off, so \"All doors closed\" is already true while you sit in the car. Switching the car on again "
                + "lets the mods bring things back.", 16, false, Ui.GREY);
        final LinearLayout list = Ui.column(a);
        page.addView(list);
        Ui.line(page);
        showParkRule(list, null);
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("park-rule");
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                showParkRule(list, e == null && r.code == 0 ? r.output.trim() : null);
            }
        }.start(a);
    }

    void showParkRule(final LinearLayout list, String current) {
        list.removeAllViews();
        for (final String[] c : PARK_RULES) {
            boolean on = c[0].equals(current);
            android.widget.Button b = Ui.button(list, (on ? "✓ " : "") + c[1], on, new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    new Ui.Job<Hmgapid.Result>() {
                        @Override
                        Hmgapid.Result work() throws Exception {
                            return Hmgapid.call("park-rule", c[0]);
                        }

                        @Override
                        void done(Hmgapid.Result r, Exception e) {
                            if (e != null || r.code != 0) android.widget.Toast.makeText(a, "Couldn't save it", android.widget.Toast.LENGTH_SHORT).show();
                            showParkRule(list, e == null && r.code == 0 ? r.output.trim() : null);
                        }
                    }.start(a);
                }
            });
            b.setEnabled(current != null);
        }
        if (current != null) {
            boolean known = false;
            for (String[] c : PARK_RULES) known |= c[0].equals(current);
            if (!known) Ui.text(list, "Now: all doors closed for " + current + " s (set with hmgapid park-rule)", 16, false, Ui.GREY);
        }
    }

    /** Are HMG-API's hooks running on this car? The update block is one of them. */
    static boolean hooksOn() {
        try {
            JSONObject map = new JSONObject(HmgApiStatus.json).optJSONObject("map");
            return map != null && map.optBoolean("on");
        } catch (Exception e) {   // no status at all: the hooks didn't load
            return false;
        }
    }

    void homeWifi() {
        owner("Car Wi-Fi", "On (the default): HMG-API makes sure the car's Wi-Fi can be used: it turns on the car's Wi-Fi "
                + "hotspot feature (some cars ship with it off, so their Wi-Fi never powers up) and makes the car's own Wi-Fi "
                + "client available. Nothing connects until you or a mod use it. Off: Wi-Fi stays as the car had it, and mods "
                + "that need Wi-Fi may not work. Needs applying and a restart.",
                "Turn on the car's Wi-Fi", "no_base_state", true, new Runnable() {
                    @Override
                    public void run() {
                        a.needRestart();   // feature files: read at boot
                        a.plan();
                    }
                });
        new HomeWifiPage(a, page).show(this);
    }

    void projection() {
        Ui.text(page, "What mods change in Android Auto and CarPlay (set in each mod's settings). Changes take effect the "
                + "next time the phone connects after a restart.", 16, false, Ui.GREY);
        File state = new File("/data/hmgapi/public/state.json");
        try {
            // written at the first mod change or Apply: a fresh install has none yet, and no mod either
            JSONObject p = state.exists() ? new JSONObject(read(state)).optJSONObject("projection") : null;
            if (p == null || p.length() == 0) {
                Ui.text(page, "No mod changes phone projection.", 19, false, Ui.TEXT);
                return;
            }
            if (p.has("aa_density")) fact("Android Auto density", p.optInt("aa_density") + " DPI (stock 240), set by " + p.optString("aa_density_by"));
            JSONArray rm = p.optJSONArray("aa_sensors_remove");
            if (rm != null) fact("Sensors not offered to the phone", rm.join(", ").replace("\"", ""));
            JSONArray add = p.optJSONArray("aa_sensors_add");
            if (add != null) fact("Sensors offered as well", add.join(", "));
            JSONObject own = p.optJSONObject("aa_sensors_add_patched");
            if (own != null) fact("Sensors offered with a mod's own library patch", own.toString().replaceAll("[{}\"]", "").replace(":", ": ").replace("],", "], "));
            JSONArray raw = p.optJSONArray("aa_raw");
            if (raw != null) fact("Raw sensor data sent by", raw.join(", ").replace("\"", "") + " (with its own library patch)");
            JSONArray ev = p.optJSONArray("events");
            if (ev != null) fact("Apps told about connections", ev.join(", ").replace("\"", ""));
        } catch (Exception e) {
            Ui.text(page, "Can't read HMG-API's state: " + e.getMessage(), 17, false, Ui.ERROR);
        }
    }

    void fact(String k, String v) {
        LinearLayout r = Ui.row(a);
        TextView kt = new TextView(a);
        kt.setText(k);
        Ui.size(kt, 18);
        kt.setTextColor(Ui.GREY);
        r.addView(kt, new LinearLayout.LayoutParams(Ui.dp(a, 320), LinearLayout.LayoutParams.WRAP_CONTENT));
        TextView vt = new TextView(a);
        vt.setText(v);
        Ui.size(vt, 18);
        vt.setTextColor(Ui.TEXT);
        r.addView(vt, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        r.setPadding(0, Ui.dp(a, 6), 0, Ui.dp(a, 6));
        page.addView(r);
    }

    void hookMap() {
        final LinearLayout facts = Ui.column(a);
        page.addView(facts);
        Ui.text(facts, "Reading the map…", 17, false, Ui.GREY);
        new Ui.Job<String[]>() {
            @Override
            String[] work() throws Exception {
                String map = Hmgapid.call("engine", "map").output.trim();
                return new String[] { map };
            }

            @Override
            void done(String[] r, Exception e) {
                facts.removeAllViews();
                LinearLayout keep = page;
                page = facts;
                if (e != null) {
                    Ui.text(facts, Hmgapid.unreachable(e), 17, false, Ui.ERROR);
                } else {
                    String s = r[0];
                    fact("This car", MainActivity.subtitle());
                    fact("Hook map", s.replaceFirst("^hook map: ", ""));
                }
                page = keep;
            }
        }.start(a);
        LinearLayout buttons = Ui.row(a);
        Ui.button(buttons, "Check the map on this car", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                run("Checking the map…", "verify-map");
            }
        });
        Ui.button(buttons, "Map this car from its files", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                new Ui.Ask(a).setTitle("Map this car from its own files?")
                        .setMessage("HMG-API finds its hook points in this car's apps. If HMG-API has no map for this car, or "
                                + "its map doesn't fit this car's software, it keeps this one (\"probed\"); its hooks run after "
                                + "the map check passes and a restart. A Car Report sends it to HMG-API's maintainers.")
                        .setNegativeButton("Cancel", null)
                        .setPositiveButton("Map it", new DialogInterface.OnClickListener() {
                            @Override
                            public void onClick(DialogInterface d, int w) {
                                run("Mapping this car (about a minute)…", "map-car", "--write");
                            }
                        }).show();
            }
        });
        page.addView(buttons);
        Ui.button(page, "Map the points HMG-API's map lacks", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                run("Mapping this car's missing points (about a minute)…", "map-car", "--local");
            }
        });
        Ui.line(page);
        owner("Points mapped on this car", "Points newer than HMG-API's map for this car: HMG-API finds them in this car's own apps by "
                + "name, checks each one here, and uses them for readings and mods that only watch. It does this after each "
                + "HMG-API install or update. The Car Report sends them to HMG-API's maintainers. Takes effect at the next restart.",
                "Use points mapped on this car", "no_local_points", true, new Runnable() {
                    @Override
                    public void run() {
                        a.needRestart();
                    }
                });
        owner("Maps not checked on a car yet", "For a car HMG-API is new on: every hook may use the points HMG-API found on this "
                + "car itself, not only readings and mods that watch. A map that failed its check on this car stays off either way. "
                + "If Android has to start again three times in one boot with its hooks (it crashed or hung, at any time), or six "
                + "starts in a row don't get to the home screen, HMG-API's boot guard turns its hooks off until you reset it "
                + "(tap \"Hooks off: boot guard\" at the top). Takes effect at the next restart.",
                "Try unchecked maps", "testing_maps", false, new Runnable() {
                    @Override
                    public void run() {
                        a.needRestart();
                    }
                });
    }

    /** safe mode: every mod off, HMG-API and this app on (hmgapid engine safe on|off) */
    /**
     * The car's safety functions no mod may touch (hmgapi.engine.Protected, no override): from the
     * last engine plan's "safety process" lines when there is one, else the list as built in.
     */
    static java.util.List<String> offLimits(String plan) {
        java.util.Set<String> out = new java.util.LinkedHashSet<String>();
        if (plan != null) {
            for (String l : plan.split("\n")) {
                if (!l.startsWith("safety ")) continue;
                String t = l.replaceFirst("^safety +", "").replaceFirst(" \\(no mod, built in\\)$", "");
                int c = t.indexOf(": ");
                if (!t.startsWith("process ") || c < 0) continue;   // the apps; their classes and points say the same in code terms
                t = t.substring(c + 2);
                out.add(t.substring(0, 1).toUpperCase(java.util.Locale.ROOT) + t.substring(1));
            }
        }
        if (out.isEmpty()) {
            out.add("The rear camera, 360 view (AVM/SVM) and parking guide lines");
            out.add("The emergency call (eCall)");
            out.add("Telematics: SOS and crash calls");
        }
        return new java.util.ArrayList<String>(out);
    }

    void safeMode() {
        JSONObject st = MainActivity.publicState();
        boolean on = st.optBoolean("safe");
        if (on && st.optString("safe_why").startsWith("boot guard")) {
            Ui.text(page, "HMG-API turned safe mode on by itself: Android failed to start several times in a row. Turn off or "
                    + "remove the mod you added or changed last (Mods), then turn safe mode off and restart.", 17, true, Ui.WARN);
        }
        // safe mode: a card with the switch
        LinearLayout card = Ui.card(page);
        LinearLayout top = Ui.row(a);
        LinearLayout words = Ui.column(a);
        Ui.text(words, "Safe mode", 23, true, Ui.TEXT).setPadding(0, 0, 0, 0);
        Ui.text(words, "Turns every mod off at once without removing anything: no mod's hooks (from the next restart), services, apps "
                + "or network rules; adb stays reachable. HMG-API and this app stay on. Use it to see whether a mod is behind a problem.",
                19, false, Ui.GREY);
        top.addView(words, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        final Switch sw = Ui.style(new Switch(a));
        sw.setContentDescription("Safe mode");
        LinearLayout.LayoutParams swl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        swl.leftMargin = Ui.dp(a, 22);
        top.addView(sw, swl);
        card.addView(top);
        sw.setChecked(on);
        sw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton b, final boolean checked) {
                sw.setEnabled(false);
                new Ui.Job<Hmgapid.Result>() {
                    @Override
                    Hmgapid.Result work() throws Exception {
                        return Hmgapid.call(120000, "engine", "safe", checked ? "on" : "off");
                    }

                    @Override
                    void done(Hmgapid.Result r, Exception e) {
                        boolean ok = e == null && r.code == 0;
                        a.message(ok ? (checked ? "Safe mode on" : "Safe mode off") : "Didn't work", e != null ? Hmgapid.unreachable(e) : r.output.trim());
                        if (ok && r.output.contains("restart the head unit")) a.needRestart();
                        else a.refreshStatus();
                        show(current);
                    }
                }.start(a);
            }
        });

        // two cards side by side: the boot guard's state, what no mod may touch
        LinearLayout two = Ui.row(a);
        two.setGravity(0);
        two.setBaselineAligned(false);
        LinearLayout guard = Ui.column(a);
        guard.setBackground(Ui.cardBack(a, false));
        guard.setPadding(Ui.dp(a, 22), Ui.dp(a, 18), Ui.dp(a, 22), Ui.dp(a, 18));
        two.addView(guard, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1));
        LinearLayout limits = Ui.column(a);
        limits.setBackground(Ui.cardBack(a, false));
        limits.setPadding(Ui.dp(a, 22), Ui.dp(a, 18), Ui.dp(a, 22), Ui.dp(a, 18));
        LinearLayout.LayoutParams ll = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1);
        ll.leftMargin = Ui.dp(a, 16);
        two.addView(limits, ll);
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        tl.topMargin = Ui.dp(a, 10);
        page.addView(two, tl);

        LinearLayout gh = Ui.row(a);
        Ui.text(gh, "Boot guard", 22, true, Ui.TEXT).setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        final TextView state = Ui.pill(gh, "Checking", Ui.GREY);
        guard.addView(gh);
        final TextView guardText = Ui.text(guard, "", 19, false, Ui.GREY);
        final android.widget.Button reset = Ui.button(guard, "Reset boot guard", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                a.resetBootGuard();
            }
        });
        reset.setEnabled(false);
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("engine", "boot-guard");
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                if (e != null || r.code != 0) {
                    guardText.setText("Can't read it: " + (e != null ? Hmgapid.unreachable(e) : r.output.trim()));
                    return;
                }
                boolean tripped = r.output.contains("boot guard: tripped");
                String why = null;
                StringBuilder counts = new StringBuilder();
                for (String l : r.output.split("\n")) {
                    if (l.startsWith("why: ")) why = l.substring(5);
                    else if (l.startsWith("starts ")) counts.append(counts.length() > 0 ? "\n" : "").append(l.substring(0, 1).toUpperCase(java.util.Locale.ROOT))
                            .append(l.substring(1));
                }
                ((LinearLayout) state.getParent()).removeView(state);
                Ui.pill((LinearLayout) guard.getChildAt(0), tripped ? "Hooks off" : "OK", tripped ? Ui.ERROR : Ui.ACCENT);
                guardText.setText((tripped ? "Android failed to start with mods" + (why != null ? ": " + why : "") + ". Turn off or remove "
                        + "the mod you changed last, then reset: hooks are back after the restart.\n" : "Android started normally. "
                        + "If it keeps failing with mods, safe mode comes on first; if that fails too, hooks stay off until you reset it.\n")
                        + counts);
                reset.setEnabled(tripped);
            }
        }.start(a);

        LinearLayout lh = Ui.row(a);
        Ui.text(lh, "Off limits to every mod", 22, true, Ui.TEXT);
        limits.addView(lh);
        for (String l : offLimits(MainActivity.lastPlan)) {
            TextView c = Ui.text(limits, l, 18, false, Ui.TEXT);
            c.setBackground(Ui.box(a, android.graphics.Color.argb(13, 255, 255, 255), 0, 10));
            c.setPadding(Ui.dp(a, 14), Ui.dp(a, 8), Ui.dp(a, 14), Ui.dp(a, 8));
            LinearLayout.LayoutParams cl = (LinearLayout.LayoutParams) c.getLayoutParams();
            if (cl == null) cl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            cl.width = LinearLayout.LayoutParams.WRAP_CONTENT;
            cl.topMargin = Ui.dp(a, 8);
            c.setLayoutParams(cl);
        }
        Ui.text(limits, "No mod loads in these and none hooks their code, and there's no override.", 19, false, Ui.GREY);

        Ui.text(page, "Without the screen, over adb: adb shell \"hmgapid engine safe on\" (or off).", 17, false, Ui.GREY);
    }

    void run(String waiting, final String... cmd) {
        final android.app.Dialog wait = new Ui.Ask(a).setMessage(waiting).setCancelable(false).show();
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                String[] c = new String[cmd.length + 1];
                c[0] = "engine";
                System.arraycopy(cmd, 0, c, 1, cmd.length);
                return Hmgapid.call(600000, c);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                wait.dismiss();
                a.message(e != null || r.code != 0 ? "Didn't work" : "Done", e != null ? e.getMessage() : r.output.trim());
                if (e == null && r.code == 0) a.needRestart();
                show(current);
            }
        }.start(a);
    }

    void about() {
        String v;
        try {
            v = new JSONObject(HmgApiStatus.json).optString("hmgapi");
        } catch (Exception e) {
            v = "?";
        }
        fact("HMG-API", v);
        fact("License", "AGPL-3.0 (mods have their own)");
        fact("Source and help", "github.com/Open-HMG/HMG-API");
        fact("Guides", "github.com/Open-HMG/HMG-API/wiki");
        fact("Support the project", "github.com/Open-HMG/HMG-API/wiki/Support");
        Ui.text(page, "HMG-API installs from a USB stick (updates also over adb and from the app), and every change it makes to the head unit can be "
                + "put back to stock.", 16, false, Ui.GREY);
    }

    static String read(File f) throws Exception {
        FileInputStream in = new FileInputStream(f);
        try {
            byte[] b = new byte[(int) f.length()];
            int n = 0, k;
            while (n < b.length && (k = in.read(b, n, b.length - n)) > 0) n += k;
            return new String(b, 0, n, "UTF-8");
        } finally {
            in.close();
        }
    }
}
