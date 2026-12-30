package hmgapi.app;

import android.content.Context;
import android.content.DialogInterface;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.text.InputType;
import android.view.View;
import android.widget.CheckBox;
import android.widget.CompoundButton;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.Switch;

import org.json.JSONObject;

import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Settings > Wi-Fi, Home Wi-Fi: the owner's switch, the saved networks (Android's own Wi-Fi config), the
 * networks seen last time home Wi-Fi was on, add and forget. Everything goes through hmgapid wifi
 * (the keeper's script, as root); a key is only ever sent to it, never shown or logged. Typing a
 * key needs the car in P.
 */
final class HomeWifiPage {
    final MainActivity a;
    final SettingsTab tab;
    final LinearLayout page;
    LinearLayout where, saved, found, second;

    HomeWifiPage(MainActivity a, SettingsTab tab) {
        this.a = a;
        this.tab = tab;
        this.page = tab.page;
    }

    /**
     * The page, as in the design: Home Wi-Fi (the switch, where it is now, Connect now with its time
     * limit), saved networks and those seen last time side by side, the car's Wi-Fi switch, and the
     * mobile data rule.
     */
    void show() {
        WifiNow w = read();
        LinearLayout k = tab.card(page);
        final Switch[] sw = new Switch[1];
        sw[0] = tab.toggle(k, "Home Wi-Fi", "When the car has been off for 30 seconds, the head unit joins your home Wi-Fi, for the catalogue "
                + "and updates. " + (w.beside ? "Wireless CarPlay and Android Auto keep their own hotspot. "
                : "The car's Wi-Fi for wireless CarPlay and Android Auto goes off meanwhile and comes back when you switch on. "
                + "If your phone is still using it with the car's screen on, home Wi-Fi waits, for up to 30 minutes. ")
                + "Only HMG-API and mods that ask use it. The switch takes effect by itself; only with \"Make the car's Wi-Fi available\" "
                + "(below) off does turning it on need applying and a restart. The first time, the second hotspot (below) starts with "
                + "the next restart.", "home_wifi", false, new Runnable() {
                    @Override
                    public void run() {
                        switched(sw[0].isChecked());
                    }
                });
        tab.rule(k);
        where = Ui.column(a);
        k.addView(where);
        now();
        tab.note(k, w.lasts());

        hotspot();

        LinearLayout[] two = tab.pair(page);
        LinearLayout sh = Ui.row(a);
        tab.head(sh, "Saved networks").setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        Ui.button(sh, "Add a network", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                add();
            }
        });
        two[0].addView(sh);
        saved = Ui.column(a);
        two[0].addView(saved);
        tab.note(two[0], "Typing a key needs the car in P. Keys are only sent to HMG-API, never shown or logged.");
        tab.head(two[1], "Seen last time");
        tab.note(two[1], "while home Wi-Fi was on (it looks while the car is off)").setPadding(0, 0, 0, Ui.dp(a, 6));
        found = Ui.column(a);
        two[1].addView(found);

        LinearLayout car = tab.card(page);
        tab.toggle(car, "Make the car's Wi-Fi available", "On (the default): every car gets the same Wi-Fi: HMG-API turns on the "
                + "hotspot feature (some cars ship with it off, so they never offer Wi-Fi) and the car's own Wi-Fi client. HMG-API "
                + "doesn't switch the radio on: you, home Wi-Fi or a mod do (on the older Hyundai and Kia software the car turns its "
                + "Wi-Fi client back on if it was on before a restart). Off: Wi-Fi stays as the car had it, and mods that need it may "
                + "not work. Needs applying and a restart.", "no_base_state", true, new Runnable() {
                    @Override
                    public void run() {
                        a.needRestart();   // feature files: read at boot
                        a.plan();
                    }
                });
        ap2Switch(car);
        tab.footnote("Mods never use the car's mobile data, DNS included: only home Wi-Fi, for the mods that ask. To let one mod use it "
                + "anyway, at your own risk, list it in hmgapi.json overrides.allow_cellular.", Ui.GREY);
        loadSaved();
        scan();
    }

    /** home Wi-Fi's row: where it is now, the time limit, and Connect now or Back */
    void now() {
        where.removeAllViews();
        final WifiNow w = read();
        LinearLayout state = Ui.row(a);
        state.addView(Ui.dot(a, "failed".equals(w.state) || w.clash ? Ui.WARN : w.joined() ? Ui.ACCENT : Ui.GREY, 12));
        LinearLayout words = Ui.column(a);
        Ui.text(words, "Now: " + w.words(), 20, true, Ui.TEXT).setPadding(0, 0, 0, 0);
        Ui.text(words, w.phone(), 18, false, Ui.GREY).setPadding(0, 0, 0, 0);
        state.addView(words, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        where.addView(state);
        if (w.clash) {
            Ui.button(state, "Move the hotspot", new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    move();
                }
            });
        }
        if (w.connect()) connect(state);
        if (w.back()) {
            Ui.button(state, "Back to the car's Wi-Fi", new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    request("back", null);
                }
            });
        }
    }

    private void connect(LinearLayout state) {
        final SharedPreferences prefs = a.getSharedPreferences("hmgapi", Context.MODE_PRIVATE);
        final CheckBox limit = Ui.style(new CheckBox(a));
        limit.setText("Turn off after");
        limit.setTextColor(Ui.GREY);
        Ui.size(limit, 18);
        limit.setChecked(prefs.getBoolean("wifi_now_timer", true));
        state.addView(limit);
        final EditText minutes = Ui.field(a, "");
        minutes.setInputType(InputType.TYPE_CLASS_NUMBER);
        minutes.setGravity(android.view.Gravity.CENTER);
        minutes.setText(String.valueOf(prefs.getInt("wifi_now_minutes", 30)));
        minutes.setEnabled(limit.isChecked());
        LinearLayout.LayoutParams ml = new LinearLayout.LayoutParams(Ui.dp(a, 90), Ui.dp(a, 54));
        ml.setMargins(Ui.dp(a, 8), 0, Ui.dp(a, 8), 0);
        state.addView(minutes, ml);
        Ui.text(state, "min", 18, false, Ui.GREY).setPadding(0, 0, Ui.dp(a, 14), 0);
        limit.setOnCheckedChangeListener(new CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(CompoundButton b, boolean on) {
                minutes.setEnabled(on);
                prefs.edit().putBoolean("wifi_now_timer", on).apply();
            }
        });
        Ui.button(state, "Connect now", true, new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (!limit.isChecked()) {
                    request("now", "0");
                    return;
                }
                int m = -1;
                try {
                    m = Integer.parseInt(minutes.getText().toString().trim());
                } catch (NumberFormatException e) {
                    // left at -1: refused below
                }
                if (m < 1 || m > 240) {
                    a.message("Home Wi-Fi", "Minutes: 1 to 240. Untick the box for no time limit.");
                    return;
                }
                prefs.edit().putInt("wifi_now_minutes", m).apply();
                request("now", String.valueOf(m));
            }
        });
    }

    /** the way out of a clash without a restart (hmgapid wifi move), at the owner's choice */
    private void move() {
        new Ui.Ask(a).setTitle("Move the hotspot now?")
                .setMessage("The CarPlay and Android Auto hotspot gets other addresses, and home Wi-Fi can join. Phones on it drop, and Android "
                        + "Auto may not connect again until the head unit restarts. A restart alone also fixes it.")
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Move", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int which) {
                        request("move", null);
                    }
                }).show();
    }

    /**
     * The switch is saved, and hmgapid has the keeper started or stopped: nothing to apply with the base state in.
     * Still planned: with the base state off, the car's Wi-Fi client feature comes and goes with this switch (one file,
     * read at boot).
     */
    void switched(final boolean on) {
        final boolean restart = on && !a.getPackageManager().hasSystemFeature(PackageManager.FEATURE_WIFI);   // this boot's
        if (restart) a.needRestart();
        a.plan(new Runnable() {
            @Override
            public void run() {
                tab.show(SettingsTab.current);   // the networks and "Now", with the keeper there or gone
                a.message("Home Wi-Fi", !on ? "Off. Nothing to apply, and no restart needed."
                        : restart ? "On from the next restart: the car's Wi-Fi client only comes on then. Nothing to apply."
                        : "On, in a few seconds. Nothing to apply, and no restart needed.");
            }
        });
    }

    /** signal strength as four bars growing in height, lit up to the strength */
    View bars(int dbm) {
        int n = dbm >= -55 ? 4 : dbm >= -65 ? 3 : dbm >= -75 ? 2 : 1;
        LinearLayout b = Ui.row(a);
        b.setGravity(android.view.Gravity.BOTTOM);
        for (int i = 0; i < 4; i++) {
            View v = new View(a);
            v.setBackground(Ui.box(a, i < n ? Ui.ACCENT : android.graphics.Color.rgb(43, 58, 49), 0, 2));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(Ui.dp(a, 8), Ui.dp(a, 10 + i * 6));
            lp.rightMargin = Ui.dp(a, 3);
            b.addView(v, lp);
        }
        b.setContentDescription("Signal " + n + " of 4");
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, Ui.dp(a, 30));
        bl.rightMargin = Ui.dp(a, 16);
        b.setLayoutParams(bl);
        return b;
    }

    /** a network's row: [bars,] its name and what it is, then its button */
    LinearLayout netRow(LinearLayout list, View lead, String name, String sub, boolean dim) {
        LinearLayout row = Ui.row(a);
        row.setMinimumHeight(Ui.dp(a, 64));
        if (lead != null) row.addView(lead);
        LinearLayout w = Ui.column(a);
        Ui.text(w, name, 21, true, dim ? Ui.GREY : Ui.TEXT).setPadding(0, 0, 0, 0);
        if (sub != null) Ui.text(w, sub, 18, false, Ui.GREY).setPadding(0, 0, 0, 0);
        row.addView(w, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        list.addView(row);
        View line = new View(a);
        line.setBackgroundColor(Ui.LINE);
        list.addView(line, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Math.max(1, Ui.dp(a, 2))));
        return row;
    }

    void add() {
        final EditText name = Ui.field(a, "Network name");
        new Ui.Ask(a).setTitle("Add a network").setView(name)
                .setPositiveButton("Next", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int w) {
                        String n = name.getText().toString().trim();
                        if (!n.isEmpty()) join(n, false);
                    }
                })
                .setNegativeButton("Cancel", null).show();
    }

    /** wifi.json's state ("off" when it can't be read) */
    static String state() {
        return read().state;
    }

    /** wifi.json ("off" when it can't be read) */
    static WifiNow read() {
        WifiNow n = new WifiNow();
        try {
            JSONObject w = new JSONObject(UsbFolders.read(new File("/data/hmgapi/public/wifi.json")));
            n.state = w.optString("state");
            n.rssi = w.optInt("rssi");
            n.freq = w.optInt("freq");
            n.beside = w.optBoolean("beside");
            n.clash = w.optBoolean("clash");
            n.on = w.optBoolean("on");
        } catch (Exception e) {
            // as off
        }
        return n;
    }

    /**
     * The second hotspot (wifi_ap2, docs/wifi-ap2.md), live: on by default on tcc803x head units; on the others off,
     * and turning it on asks first (not yet tested there). No switch on a head unit with no Wi-Fi (hmgapid ap2 default:
     * none), nor with an hmgapid from before it.
     */
    void ap2Switch(final LinearLayout card) {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("ap2", "default");
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                String d = e == null && r.code == 0 ? r.output.trim() : "";
                if (!d.equals("on") && !d.equals("off")) return;
                tab.rule(card);
                tab.toggle(card, "Second hotspot for wireless CarPlay and Android Auto", "Wireless CarPlay and Android Auto use a second "
                        + "hotspot so home Wi-Fi can stay connected; turn off to use the car's own hotspot."
                        + (d.equals("off") ? " Off by default on this head unit type." : ""), "wifi_ap2", false, new Runnable() {
                            @Override
                            public void run() {
                                secondNow();
                            }
                        },
                        d.equals("off") ? "Not yet tested on this head unit type. If the second hotspot can't start, the car's own hotspot "
                                + "is used until the next restart." : null);
                second = Ui.column(a);
                card.addView(second);
                secondNow();
                tab.toggle(card, "Start it after home Wi-Fi first connects", "Off (the default): the second hotspot starts right away. On: it waits "
                        + "until home Wi-Fi has connected once, then starts with the restart after that, so setting up home Wi-Fi has the car's "
                        + "Wi-Fi to itself. Until then, wireless CarPlay and Android Auto use the car's own hotspot and are off while home Wi-Fi is "
                        + "on. Takes effect at the next restart.", "ap2_after_wifi", false, new Ui.Saved() {
                            @Override
                            public void run() {
                                chosen(answer);
                            }
                        });
            }
        }.start(a);
    }

    /** when the second hotspot starts, just changed: what hmgapid says it does here, with Restart now when that's what it takes */
    private void chosen(String answer) {
        secondNow();
        String s = WifiNow.note(answer);
        if (!WifiNow.restarts(answer)) {
            if (!s.isEmpty()) a.message("Second hotspot", s);
            return;
        }
        a.needRestart();
        new Ui.Ask(a).setTitle("Second hotspot").setMessage(s).setNegativeButton("Later", null)
                .setPositiveButton("Restart now", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int which) {
                        a.restart();
                    }
                }).show();
    }

    /** under the second hotspot's switch: what it still waits for (hmgapid ap2 waiting), and Restart now when it's only that */
    private void secondNow() {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("ap2", "waiting");
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                second.removeAllViews();
                String w = e == null && r.code == 0 ? r.output.trim() : "", s = WifiNow.second(w);
                if (s.isEmpty()) return;
                LinearLayout row = Ui.row(a);
                row.addView(Ui.dot(a, w.equals("after-restart") ? Ui.WARN : Ui.GREY, 12));
                LinearLayout words = Ui.column(a);
                tab.note(words, s);
                row.addView(words, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
                if (w.equals("after-restart")) {
                    Ui.button(row, "Restart now", new View.OnClickListener() {
                        @Override
                        public void onClick(View v) {
                            Park.confirmRestart(a);   // one tap on the page: asked first
                        }
                    });
                }
                second.addView(row);
            }
        }.start(a);
    }

    /**
     * The owner's own hotspot on the second hotspot's interface (ap2 mode, hmgapid allow wifi_ap2): start, stop, and the key HMG-API made
     * when its settings have none (hmgapid hotspot-key; shown only when asked). Minimal until the settings page.
     */
    void hotspot() {
        LinearLayout h = tab.card(page);
        tab.head(h, "Your hotspot (ap2 mode)");
        tab.note(h, "With the second hotspot on (Car Wi-Fi, above): your own hotspot, with its own name. If it has no key, "
                + "HMG-API makes one and keeps it. It doesn't use the car's mobile data unless you turn that on.");
        LinearLayout row = Ui.row(a);
        Ui.button(row, "Start", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                hotspotCall("Hotspot", "ap2", "plain");
            }
        });
        Ui.button(row, "Stop", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                hotspotCall("Hotspot", "ap2", "down");
            }
        });
        Ui.button(row, "Show key", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                hotspotCall("Hotspot key", "hotspot-key");
            }
        });
        h.addView(row);
    }

    void hotspotCall(final String title, final String... args) {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call(120000, args);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                a.message(title, e != null ? "HMG-API isn't answering." : r.output.trim());
            }
        }.start(a);
    }

    /** hmgapid wifi now [minutes] | back | move: home Wi-Fi on request (in P; 0 minutes: no time limit), and back */
    void request(final String verb, final String minutes) {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return minutes == null ? Hmgapid.call("wifi", verb) : Hmgapid.call("wifi", verb, minutes);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                a.message("Home Wi-Fi", e != null ? "HMG-API isn't answering." : r.output.trim());
                if (e != null || r.code != 0) return;
                for (int s : new int[] { 3000, 12000 }) {   // the keeper acts within a few seconds: the row and its buttons as they are then
                    where.postDelayed(new Runnable() {
                        @Override
                        public void run() {
                            if (where.getWindowToken() != null) now();
                        }
                    }, s);
                }
            }
        }.start(a);
    }

    void loadSaved() {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("wifi", "saved");
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                saved.removeAllViews();
                if (e != null || r.code != 0) {
                    Ui.text(saved, e != null ? "HMG-API isn't answering." : r.output.trim(), 16, false, Ui.GREY);
                    return;
                }
                boolean any = false;
                for (final String name : r.output.split("\n")) {
                    if (name.trim().isEmpty()) continue;
                    any = true;
                    LinearLayout row = netRow(saved, null, name, null, false);
                    Ui.button(row, "Forget", new View.OnClickListener() {
                        @Override
                        public void onClick(View v) {
                            forget(name);
                        }
                    });
                }
                if (!any) Ui.text(saved, "None yet: join one that was seen, or add one by its name.", 19, false, Ui.GREY);
            }
        }.start(a);
    }

    void scan() {
        found.removeAllViews();

        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("wifi", "seen");
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                found.removeAllViews();
                if (e != null || r.code != 0) {
                    Ui.text(found, e != null ? "HMG-API isn't answering." : r.output.trim(), 16, false, Ui.GREY);
                    return;
                }
                // strongest per name; "<MHz>\t<dBm>\t<flags>\t<name>"
                Map<String, String[]> best = new LinkedHashMap<String, String[]>();
                for (String l : r.output.split("\n")) {
                    String[] f = l.split("\t", 4);
                    if (f.length < 4 || f[3].isEmpty()) continue;
                    f[0] = f[0].trim();
                    f[1] = f[1].trim();
                    if (!whole(f[0]) || !whole(f[1])) continue;   // a line that doesn't parse: skipped, not a crash
                    String[] was = best.get(f[3]);
                    if (was == null || Integer.parseInt(f[1]) > Integer.parseInt(was[1])) best.put(f[3], f);
                }
                List<String[]> list = new ArrayList<String[]>(best.values());
                java.util.Collections.sort(list, new java.util.Comparator<String[]>() {
                    @Override
                    public int compare(String[] x, String[] y) {
                        return Integer.parseInt(y[1]) - Integer.parseInt(x[1]);
                    }
                });
                if (list.isEmpty()) Ui.text(found, "Nothing yet: home Wi-Fi hasn't been on. Add a network by its name.", 19, false, Ui.GREY);
                for (final String[] f : list) {
                    final boolean open = !f[2].contains("WPA") && !f[2].contains("WEP");
                    final boolean usable = !f[2].contains("WEP") && !f[2].contains("EAP");
                    int mhz = Integer.parseInt(f[0]);
                    LinearLayout row = netRow(found, bars(Integer.parseInt(f[1])), f[3], (mhz < 3000 ? "2.4" : "5") + " GHz, " + f[1] + " dBm"
                            + (open ? ", open" : usable ? "" : ", not supported"), !usable);
                    if (!usable) continue;
                    Ui.button(row, "Join", new View.OnClickListener() {
                        @Override
                        public void onClick(View v) {
                            join(f[3], open);
                        }
                    });
                }
            }
        }.start(a);
    }

    void join(final String name, final boolean open) {
        if (open) {
            save(name, "");
            return;
        }
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("vehicle", "gear.park");
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                boolean parked = e == null && r.code == 0 && r.output.trim().endsWith(" 1");
                if (!parked) {
                    a.message("Home Wi-Fi", "Shift to P to type a Wi-Fi key.");
                    return;
                }
                final EditText key = Ui.field(a, "Key");
                key.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
                new Ui.Ask(a).setTitle(name).setView(key)
                        .setPositiveButton("Join", new DialogInterface.OnClickListener() {
                            @Override
                            public void onClick(DialogInterface d, int w) {
                                save(name, key.getText().toString());
                            }
                        })
                        .setNegativeButton("Cancel", null).show();
            }
        }.start(a);
    }

    void save(final String name, final String key) {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return key.isEmpty() ? Hmgapid.call("wifi", "join", name) : Hmgapid.call("wifi", "join", name, key);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                if (e != null || r.code != 0) {
                    a.message("Home Wi-Fi", e != null ? "HMG-API isn't answering." : r.output.trim());
                    return;
                }
                a.message("Home Wi-Fi", read().saved(r.output));
                loadSaved();
            }
        }.start(a);
    }

    void forget(final String name) {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call("wifi", "forget", name);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                String say = e != null ? "HMG-API isn't answering." : r.code != 0 ? r.output.trim() : WifiNow.note(r.output);
                if (!say.isEmpty()) a.message("Home Wi-Fi", say);
                loadSaved();
            }
        }.start(a);
    }

    /** a whole number, with a sign or not ("2437", "-61"), that fits an int */
    static boolean whole(String s) {
        try {
            Integer.parseInt(s);
            return true;
        } catch (NumberFormatException e) {
            return false;
        }
    }
}
