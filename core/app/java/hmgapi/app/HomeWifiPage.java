package hmgapi.app;

import android.content.Context;
import android.content.DialogInterface;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.text.InputType;
import android.view.View;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.CompoundButton;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.RadioGroup;
import android.widget.Switch;
import android.widget.TextView;

import org.json.JSONObject;

import java.io.File;
import java.util.List;

/**
 * Settings > Wi-Fi: the Home Wi-Fi switch and where it is now, then one list of networks (WifiNets):
 * tap one to connect to it, change its password or forget it; Scan looks for more. Everything goes
 * through hmgapid wifi (the keeper's script, as root); a password is only ever sent to it, never logged
 * or shown unless the owner ticks Show password while typing it. Typing needs the car in P.
 */
final class HomeWifiPage {
    final MainActivity a;
    final SettingsTab tab;
    final LinearLayout page;
    /** opened by Get mods or Updates (offline): connected, the way back to Get mods is offered */
    static boolean fromGet;

    private Switch home;                 // the Home Wi-Fi switch
    private TextView now, phone, lasts;
    private LinearLayout dot, action;
    private LinearLayout nets, said, more;   // the list; the line above it (with its button); Scan
    private LinearLayout ap2;            // under the second hotspot's switch: what it waits for (null: no such switch)
    private String state = "off", shown = "";
    private boolean clash;               // home Wi-Fi is off for the hotspot's addresses
    private Facts facts;                 // the last answers, null until they're in
    private boolean asking, askAgain, askOpened, scanning;
    private boolean toType;              // the gear is being read for the password box: one box, however many taps
    private final WifiSteps.Reload reload = new WifiSteps.Reload();
    private Boolean wasOn;               // the switch at the last look
    private int starting;                // looks at a keeper that was switched on a moment ago

    HomeWifiPage(MainActivity a, SettingsTab tab) {
        this.a = a;
        this.tab = tab;
        this.page = tab.page;
    }

    /**
     * The page: Home Wi-Fi (the switch, where it is now, Connect now or Back, the time limit), the
     * networks, the owner's own hotspot, the car's Wi-Fi switch, and the mobile data rule.
     */
    void show() {
        LinearLayout k = tab.card(page);
        final Switch[] sw = new Switch[1];
        sw[0] = tab.toggle(k, "Home Wi-Fi", WifiSteps.about(read().beside), "home_wifi", false, new Runnable() {
                    @Override
                    public void run() {
                        switched(sw[0].isChecked());
                    }
                });
        home = sw[0];
        tab.rule(k);
        LinearLayout row = Ui.row(a);
        dot = Ui.row(a);
        row.addView(dot);
        LinearLayout words = Ui.column(a);
        now = Ui.text(words, "", 20, true, Ui.TEXT);
        now.setPadding(0, 0, 0, 0);
        phone = Ui.text(words, "", 18, false, Ui.GREY);
        phone.setPadding(0, 0, 0, 0);
        row.addView(words, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        action = Ui.narrow(a) ? Ui.column(a) : Ui.row(a);   // up to two buttons: beside each other they'd leave the words no room
        action.setPadding(Ui.dp(a, 16), 0, 0, 0);
        row.addView(action);
        k.addView(row);
        limit(k);

        LinearLayout list = tab.card(page);
        LinearLayout top = Ui.row(a);
        tab.head(top, "Networks").setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        more = Ui.row(a);
        top.addView(more);
        list.addView(top);
        said = Ui.row(a);
        list.addView(said);
        nets = Ui.column(a);
        list.addView(nets);
        LinearLayout end = Ui.row(a);
        end.setPadding(0, Ui.dp(a, 8), 0, 0);
        Ui.button(end, "My network isn't listed", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                type(null);
            }
        });
        list.addView(end);
        tab.note(list, "Passwords are only sent to HMG-API, never logged. A phone's hotspot works too: keep its hotspot screen open "
                + "while the car connects. Downloads then use the phone's data.");

        hotspot();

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
        look();
        say("Looking up your networks…");
        load(true);
        page.postDelayed(new Runnable() {   // where home Wi-Fi is now, while this page shows
            @Override
            public void run() {
                if (nets.getWindowToken() == null) return;
                if (a.hasWindowFocus()) look();
                page.postDelayed(this, 2000);
            }
        }, 2000);
    }

    // ---- where it is now

    /** wifi.json, off the UI thread; what changed is drawn */
    private void look() {
        new Ui.Job<WifiNow>() {
            @Override
            WifiNow work() {
                return read();
            }

            @Override
            void done(WifiNow w, Exception e) {
                if (w == null) return;
                boolean moved = !w.step().equals(state), flipped = home.isEnabled() && wasOn != null && wasOn != home.isChecked();
                if (home.isEnabled()) wasOn = home.isChecked();   // (greyed out until it's read)
                state = w.step();
                clash = w.clash;
                status(w);
                if (moved || flipped) ap2Wait();   // the first connection moves it on
                // joined, left, or the keeper just started: who's connected and what's saved are asked again
                if (facts != null && reload.look(moved || flipped || starting > 0, scanning)) load(flipped);
            }
        }.start(a);
    }

    private void status(WifiNow w) {
        boolean back = w.back(), can = w.connect() && facts != null && facts.on && !facts.saved.trim().isEmpty();
        String words = w.words(facts == null ? "" : facts.current), all = words + "\n" + state + w.beside + back + can;
        if (all.equals(shown)) return;
        shown = all;
        dot.removeAllViews();
        dot.addView(Ui.dot(a, "failed".equals(w.state) || w.clash ? Ui.WARN : w.joined() ? Ui.ACCENT : WifiSteps.active(state) ? Ui.WARN : Ui.GREY, 12));
        now.setText("Now: " + words);
        phone.setText(WifiSteps.phone(w.beside, back));
        lasts.setText(w.lasts());
        action.removeAllViews();
        if (w.clash) {
            Ui.button(action, "Move the hotspot", new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    move();
                }
            });
        }
        if (can) {
            Ui.button(action, "Connect now", true, new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    connect(null, null, false);
                }
            });
        }
        // from the first moment it searches, not only once joined: there's always a way back
        if (back) {
            Ui.button(action, "Back to the car's Wi-Fi", new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    back();
                }
            });
        }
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
                        say("Moving the hotspot…");
                        call(new Answer() {
                            @Override
                            public void got(Hmgapid.Result r, String why) {
                                say(why == null ? WifiSteps.sentence(r.output) : "Couldn't move it: " + why);
                                look();
                            }
                        }, "wifi", "move");
                    }
                }).show();
    }

    /**
     * The switch is saved, and hmgapid has the keeper started or stopped: the page goes on by itself (look, load), with
     * nothing to apply and no question over it. Still planned: with the base state off, the car's Wi-Fi client feature
     * comes and goes with this switch (one file, read at boot).
     */
    private void switched(boolean on) {
        look();
        if (!on || a.getPackageManager().hasSystemFeature(PackageManager.FEATURE_WIFI)) {   // this boot's
            a.planQuietly();
            return;
        }
        a.needRestart();
        a.plan(new Runnable() {
            @Override
            public void run() {
                new Ui.Ask(a).setTitle("Home Wi-Fi").setMessage("On from the next restart: the car's Wi-Fi client only comes on then. Nothing to apply.")
                        .setNegativeButton("Later", null)
                        .setPositiveButton("Restart now", new DialogInterface.OnClickListener() {
                            @Override
                            public void onClick(DialogInterface d, int which) {
                                Park.confirmRestart(a);
                            }
                        }).show();
            }
        });
    }

    /** how long a connection asked for here lasts, tapped rather than typed (kept from last time) */
    private void limit(LinearLayout k) {
        final SharedPreferences prefs = a.getSharedPreferences("hmgapi", Context.MODE_PRIVATE);
        int have = WifiConnect.minutes(a);
        String[] labels = { "15 min", "30 min", "1 hour", "No limit" }, values = { "15", "30", "60", "0" };
        if (java.util.Arrays.asList(values).indexOf(String.valueOf(have)) < 0) {   // typed in an earlier version
            labels = new String[] { have + " min", "15 min", "30 min", "1 hour", "No limit" };
            values = new String[] { String.valueOf(have), "15", "30", "60", "0" };
        }
        LinearLayout row = Ui.narrow(a) ? Ui.column(a) : Ui.row(a);
        row.setPadding(0, Ui.dp(a, 12), 0, 0);
        Ui.text(row, "When you connect here, turn off after", 19, false, Ui.GREY).setPadding(0, 0, Ui.dp(a, 18), 0);
        final RadioGroup g = Ui.segmented(a, labels, values, String.valueOf(have), false);
        row.addView(g, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT));
        g.setOnCheckedChangeListener(new RadioGroup.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(RadioGroup group, int id) {
                View b = group.findViewById(id);
                if (b == null) return;
                int m = Integer.parseInt(String.valueOf(b.getTag()));
                SharedPreferences.Editor e = prefs.edit().putBoolean("wifi_now_timer", m > 0);
                if (m > 0) e.putInt("wifi_now_minutes", m);
                e.apply();
            }
        });
        k.addView(row);
        lasts = tab.note(k, "");
    }

    private void back() {
        say("Going back to the car's Wi-Fi…");
        call(new Answer() {
            @Override
            public void got(Hmgapid.Result r, String why) {
                say(why == null ? WifiSteps.sentence(r.output) : "Couldn't go back: " + why);
                look();
            }
        }, "wifi", "back");
    }

    /** what a connect started here comes back to */
    private final WifiConnect.Page flow = new WifiConnect.Page() {
        @Override
        public void over(String words) {
            say(words == null ? "" : words);
            look();
            load(false);
        }

        @Override
        public void password(String name) {
            type(name);
        }
    };

    // ---- the list

    /** what the page knows: hmgapid's answers */
    private static final class Facts {
        boolean on;                  // the Home Wi-Fi switch
        boolean scans;               // hmgapid has scan, use and current
        String saved = "", seen = "", current = "";
        String why;                  // saved couldn't be read
    }

    /** the last scan while the app runs: opening the page again soon doesn't scan again */
    private static long scanned;

    /** opened: also scan by itself, when that can't disturb anything (scan, not asked) */
    private void load(final boolean opened) {
        if (asking) {
            askOpened |= opened;
            askAgain = true;   // what changed since isn't in the answers on their way
            return;
        }
        asking = true;
        new Ui.Job<Facts>() {
            @Override
            Facts work() throws Exception {
                Facts f = new Facts();
                f.on = "on".equals(Hmgapid.call("allow", "home_wifi").output.trim()) || !"off".equals(read().state);
                Hmgapid.Result r = Hmgapid.call("wifi", "current");
                f.scans = r.code != 2;
                if (r.code == 0) f.current = WifiNets.name(WifiNets.line(r.output));
                r = Hmgapid.call("wifi", "saved");
                if (r.code == 0) f.saved = r.output;
                else f.why = WifiSteps.sentence(r.output);
                r = Hmgapid.call("wifi", "seen");
                if (r.code == 0) f.seen = r.output;
                return f;
            }

            @Override
            void done(Facts f, Exception e) {
                asking = false;
                if (askAgain) {
                    boolean o = opened || askOpened;
                    askAgain = askOpened = false;
                    load(o);
                    return;
                }
                if (e != null) {
                    say(Hmgapid.unreachable(e), "Try again", new Runnable() {
                        @Override
                        public void run() {
                            load(true);
                        }
                    });
                    return;
                }
                boolean first = facts == null || opened;
                facts = f;
                shown = "";   // the buttons go by it
                look();
                draw();
                if (!f.on) {
                    starting = 0;
                    say("Home Wi-Fi is off. Turn it on to find and join networks.", "Turn on home Wi-Fi", new Runnable() {
                        @Override
                        public void run() {
                            if (home.isEnabled()) home.setChecked(true);   // as a tap on the switch above
                        }
                    });
                } else if (f.why != null) {
                    // switched on a moment ago: its keeper takes a few seconds (looked at again by look(), for 30 s)
                    starting = starting >= 15 ? 0 : starting + 1;
                    if (starting > 0) {
                        say("Home Wi-Fi is starting…");
                        return;
                    }
                    say(f.why, "Try again", new Runnable() {
                        @Override
                        public void run() {
                            load(true);
                        }
                    });
                } else if (starting > 0 || first) {
                    starting = 0;
                    boolean fresh = scanned > 0 && android.os.SystemClock.elapsedRealtime() - scanned < 60000;
                    if (f.scans && !fresh && !WifiSteps.active(state)) scan(false, false);
                    else say(f.scans ? "" : "These are the networks home Wi-Fi saw last time. To scan from here, restart the head unit "
                            + "after updating HMG-API.");
                }
            }
        }.start(a);
    }

    private void draw() {
        more.removeAllViews();
        nets.removeAllViews();
        if (facts.scans && facts.on && !scanning) {
            Ui.button(more, "Scan", new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    scan(true, false);
                }
            });
        }
        for (final WifiNets.Net n : WifiNets.merge(facts.seen, facts.saved, facts.current)) {
            LinearLayout row = netRow(nets, bars(n.seen ? WifiNets.bars(n.dbm) : 0), n.name, WifiNets.words(n), !n.usable() || (n.saved && !n.seen && n.looked));
            row.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    tap(n);
                }
            });
        }
    }

    /**
     * asked: the owner tapped Scan. By itself when the page opens: "quiet", so the keeper only searches when that switches
     * nothing (never the car's own hotspot off) and no phone is on the second one. anyway: they said yes to the drop.
     */
    private void scan(final boolean asked, final boolean anyway) {
        if (scanning) return;
        scanning = true;
        draw();
        final long began = android.os.SystemClock.elapsedRealtime();
        new Runnable() {
            private boolean ticked;

            @Override
            public void run() {
                // (not over another answer that came in meanwhile, a forget's)
                if (!scanning || (ticked && !looking()) || nets.getWindowToken() == null) return;
                ticked = true;
                say(LOOKING + " " + WifiSteps.clock((android.os.SystemClock.elapsedRealtime() - began) / 1000) + " (up to 20 s)");
                nets.postDelayed(this, 1000);
            }
        }.run();
        call(new Answer() {
            @Override
            public void got(Hmgapid.Result r, String why) {
                scanning = false;
                boolean own = looking(), none = r != null && r.code == 0 && WifiNets.merge(r.output, "", "").isEmpty();
                int to = WifiSteps.scanned(r == null ? -1 : r.code, asked);
                if (to == WifiSteps.LIST) {
                    scanned = android.os.SystemClock.elapsedRealtime();
                    facts.seen = r.output;
                    if (own || none) say(none ? "No networks found. Move closer to your router, or turn on your phone's "
                            + "hotspot, then scan again." : "");
                } else if (to == WifiSteps.OLD) {
                    facts.scans = false;
                    say("This HMG-API can't scan yet: restart the head unit after updating it.");
                } else if (to == WifiSteps.HINT || to == WifiSteps.TAP) {
                    say(WifiSteps.scanHint(to == WifiSteps.TAP));
                } else if (to == WifiSteps.ASK) {
                    say("");
                    boolean beside = read().beside;
                    new Ui.Ask(a).setTitle(beside ? "Scan with a phone connected?" : "Disconnect the phone to scan?")
                            .setMessage(WifiSteps.scanAsk(beside))
                            .setNegativeButton("Cancel", null)
                            .setPositiveButton("Scan", new DialogInterface.OnClickListener() {
                                @Override
                                public void onClick(DialogInterface d, int w) {
                                    scan(true, true);
                                }
                            }).show();
                } else {
                    say((asked ? "Couldn't scan: " : "Not scanned: ") + why);
                }
                draw();
                if (reload.take()) load(false);   // it joined or left meanwhile: who's connected isn't what's drawn
            }
        }, anyway ? new String[] { "wifi", "scan", "anyway" } : asked ? new String[] { "wifi", "scan" } : new String[] { "wifi", "scan", "quiet" });
    }

    private static final String LOOKING = "Looking for networks…";

    /** the line above the list is the running scan's */
    private boolean looking() {
        return said.getChildCount() > 0 && ((TextView) said.getChildAt(0)).getText().toString().startsWith(LOOKING);
    }

    /** home Wi-Fi is on; off: said, with what to do */
    private boolean on() {
        if (facts == null || facts.on) return true;
        a.message("Home Wi-Fi is off", "Turn on Home Wi-Fi at the top of this page first.");
        return false;
    }

    private void connect(String name, String key, boolean open) {
        if (!on()) return;
        if (clash) {   // hmgapid refuses it until the hotspot has other addresses
            move();
            return;
        }
        // saved again while the car is on it (or on one an older hmgapid can't name): being connected proves nothing yet
        boolean rejoin = key != null && facts != null && (name.equals(facts.current) || (!facts.scans && ("up".equals(state) || "failed".equals(state))));
        WifiConnect.start(a, name, key, open, rejoin, flow);
    }

    /** a network's own dialog: what can be done with it */
    private void tap(final WifiNets.Net n) {
        if (!n.usable() && !n.saved && !n.connected) {
            a.message(n.name, WifiNets.why(n));
            return;
        }
        final boolean open = n.kind == WifiNets.OPEN;
        if (!n.saved && !n.connected) {
            if (!open) {
                type(n.name);
                return;
            }
            new Ui.Ask(a).setTitle("Connect to " + n.name + "?").setMessage("This network has no password: anyone near it can use it too.")
                    .setNegativeButton("Cancel", null)
                    .setPositiveButton("Connect", new DialogInterface.OnClickListener() {
                        @Override
                        public void onClick(DialogInterface d, int w) {
                            connect(n.name, "", true);
                        }
                    }).show();
            return;
        }
        LinearLayout box = Ui.column(a);
        Ui.text(box, n.usable() ? WifiNets.words(n) + "." : WifiNets.why(n), 19, false, Ui.GREY);
        final android.app.Dialog[] d = new android.app.Dialog[1];
        if (n.connected) {
            wide(box, d, "Back to the car's Wi-Fi", Ui.SECONDARY, new Runnable() {
                @Override
                public void run() {
                    back();
                }
            });
        } else if (n.usable() && (facts.scans || facts.saved.trim().indexOf('\n') < 0)) {   // an older hmgapid can't pick one of several
            wide(box, d, "Connect", Ui.PRIMARY, new Runnable() {
                @Override
                public void run() {
                    connect(n.name, null, open);
                }
            });
        }
        if (n.usable() && !open) {
            wide(box, d, "Change password", Ui.SECONDARY, new Runnable() {
                @Override
                public void run() {
                    type(n.name);
                }
            });
        }
        wide(box, d, "Forget", Ui.DANGER, new Runnable() {
            @Override
            public void run() {
                forget(n.name);
            }
        });
        d[0] = new Ui.Ask(a).setTitle(n.name).setView(box).setNegativeButton("Close", null).show();
    }

    /** a button as wide as its dialog, which it closes */
    private void wide(LinearLayout box, final android.app.Dialog[] d, String label, int kind, final Runnable go) {
        Button b = Ui.button(box, label, kind, new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                d[0].dismiss();
                go.run();
            }
        });
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(0, Ui.dp(a, 6), 0, Ui.dp(a, 6));
        b.setLayoutParams(lp);
    }

    /** the line above the list */
    private void say(String words) {
        say(words, null, null);
    }

    private void say(String words, String button, final Runnable go) {
        TextView t = said.getChildCount() == 1 ? (TextView) said.getChildAt(0) : null;
        if (t != null && button == null) {   // the scan's clock, once a second: nothing rebuilt
            t.setText(words);
        } else {
            said.removeAllViews();
            t = Ui.text(said, words, 19, false, Ui.GREY);
            t.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
            if (button != null) {
                Ui.button(said, button, true, new View.OnClickListener() {
                    @Override
                    public void onClick(View v) {
                        go.run();
                    }
                });
            }
        }
        said.setVisibility(words.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private interface Answer {
        /** why: null when it worked, else a sentence (r is null when hmgapid didn't answer) */
        void got(Hmgapid.Result r, String why);
    }

    private void call(final Answer to, final String... args) {
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call(args);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                to.got(r, e != null ? Hmgapid.unreachable(e) : r.code == 0 ? null : WifiSteps.sentence(r.output));
            }
        }.start(a);
    }

    /** signal strength as four bars growing in height, n of them lit (0: not in range, or not looked) */
    View bars(int n) {
        LinearLayout b = Ui.row(a);
        b.setGravity(android.view.Gravity.BOTTOM);
        for (int i = 0; i < 4; i++) {
            View v = new View(a);
            v.setBackground(Ui.box(a, i < n ? Ui.ACCENT : android.graphics.Color.rgb(43, 58, 49), 0, 2));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(Ui.dp(a, 8), Ui.dp(a, 10 + i * 6));
            lp.rightMargin = Ui.dp(a, 3);
            b.addView(v, lp);
        }
        b.setContentDescription(n == 0 ? "Not in range" : "Signal " + n + " of 4");
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, Ui.dp(a, 30));
        bl.rightMargin = Ui.dp(a, 16);
        b.setLayoutParams(bl);
        return b;
    }

    /** a network's row: bars, its name and what it is, and an arrow; the whole row is the button */
    LinearLayout netRow(LinearLayout list, View lead, String name, String sub, boolean dim) {
        LinearLayout row = Ui.row(a);
        row.setMinimumHeight(Ui.dp(a, 84));
        row.setPadding(Ui.dp(a, 10), Ui.dp(a, 8), Ui.dp(a, 10), Ui.dp(a, 8));
        android.graphics.drawable.StateListDrawable back = new android.graphics.drawable.StateListDrawable();
        back.addState(new int[] { android.R.attr.state_pressed }, Ui.box(a, android.graphics.Color.argb(40, 255, 255, 255), 0, 12));
        back.addState(new int[0], new android.graphics.drawable.ColorDrawable(android.graphics.Color.TRANSPARENT));
        row.setBackground(back);
        row.addView(lead);
        LinearLayout w = Ui.column(a);
        Ui.text(w, name, 21, true, dim ? Ui.GREY : Ui.TEXT).setPadding(0, 0, 0, 0);
        Ui.text(w, sub, 18, false, "Connected".equals(sub) ? Ui.GREEN : Ui.GREY).setPadding(0, 0, 0, 0);
        row.addView(w, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        Ui.text(row, "\u203a", 30, true, Ui.GREY).setPadding(Ui.dp(a, 16), 0, Ui.dp(a, 6), 0);
        list.addView(row);
        View line = new View(a);
        line.setBackgroundColor(Ui.LINE);
        list.addView(line, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Math.max(1, Ui.dp(a, 2))));
        return row;
    }

    // ---- typing a password (and a name)

    /** what was typed and didn't work, offered again; in memory only, gone once connected */
    private static String keptName, keptKey = "";

    static void keep(String name, String key) {
        keptName = name;
        keptKey = key;
    }

    /** name null: it's typed too */
    private void type(final String name) {
        if (!on() || toType) return;
        toType = true;
        Park.toType(a, name == null ? "a network's name and password" : "a Wi-Fi password", new Runnable() {
            @Override
            public void run() {
                toType = false;
            }
        }, new Runnable() {
            @Override
            public void run() {
                typeBox(name);
            }
        });
    }

    private void typeBox(final String name) {
        LinearLayout box = Ui.column(a);
        final EditText who = name == null ? Ui.field(a, "Network name") : null;
        LinearLayout.LayoutParams full = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Ui.dp(a, 64));
        if (who != null) {
            who.setImeOptions(android.view.inputmethod.EditorInfo.IME_FLAG_NO_EXTRACT_UI | android.view.inputmethod.EditorInfo.IME_ACTION_NEXT);
            who.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
            if (keptName != null) who.setText(keptName);
            full.bottomMargin = Ui.dp(a, 10);
            box.addView(who, full);
        }
        LinearLayout row = Ui.row(a);
        final EditText key = Ui.field(a, "Password");
        key.setImeOptions(android.view.inputmethod.EditorInfo.IME_FLAG_NO_EXTRACT_UI | android.view.inputmethod.EditorInfo.IME_ACTION_DONE);
        secret(key, true);
        if (name == null || name.equals(keptName)) key.setText(keptKey);
        key.setSelection(key.length());
        row.addView(key, new LinearLayout.LayoutParams(0, Ui.dp(a, 64), 1));
        final CheckBox see = Ui.style(new CheckBox(a));   // off each time
        see.setText("Show password");
        see.setTextColor(Ui.TEXT);
        Ui.size(see, 19);
        see.setMinHeight(Ui.dp(a, 64));
        see.setGravity(android.view.Gravity.CENTER_VERTICAL);   // the box beside its words
        see.setOnCheckedChangeListener(new CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(CompoundButton b, boolean on) {
                secret(key, !on);
                key.setSelection(key.length());
            }
        });
        LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        sl.leftMargin = Ui.dp(a, 18);
        row.addView(see, sl);
        box.addView(row);
        final TextView hint = Ui.text(box, name == null ? "Type the name exactly as the router has it, capitals too. No password: leave it empty."
                : "Wi-Fi passwords have at least 8 characters.", 18, false, Ui.GREY);
        final boolean[] go = { false };
        final android.app.Dialog d = new Ui.Ask(a).setTitle(name == null ? "My network isn't listed" : name).setView(box)
                .setNegativeButton("Cancel", null)
                .setReady(new Ui.Ask.Ready() {
                    @Override
                    public boolean ok() {
                        String wrong = who != null && who.getText().toString().trim().isEmpty() ? "Type the network's name."
                                : WifiSteps.check(key.getText().toString(), who != null);
                        if (wrong == null) return true;
                        hint.setText(wrong);
                        hint.setTextColor(Ui.WARN);
                        return false;
                    }
                })
                .setPositiveButton("Connect", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface x, int w) {
                        String n = who != null ? who.getText().toString().trim() : name, k = key.getText().toString();
                        keep(n, k);
                        connect(n, k, k.isEmpty());
                    }
                }).show();
        // the driver's screen: the box goes when the car leaves P, what was typed is kept
        key.postDelayed(new Runnable() {
            @Override
            public void run() {
                final Runnable again = this;
                if (!d.isShowing()) return;
                new Ui.Job<Hmgapid.Result>() {
                    @Override
                    Hmgapid.Result work() throws Exception {
                        return Hmgapid.call("vehicle", "gear.park");
                    }

                    @Override
                    void done(Hmgapid.Result r, Exception e) {
                        if (!d.isShowing()) return;
                        if (e != null || r.code != 0 || Park.parse(r.output) != 0) {
                            key.postDelayed(again, 2000);
                            return;
                        }
                        keep(who != null ? who.getText().toString().trim() : name, key.getText().toString());
                        d.dismiss();
                        a.message("Shift to P to go on", "Typing works with the car in P. What you typed is kept.");
                    }
                }.start(a);
            }
        }, 2000);
    }

    private void secret(EditText key, boolean hide) {
        key.setInputType(InputType.TYPE_CLASS_TEXT | (hide ? InputType.TYPE_TEXT_VARIATION_PASSWORD : InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD));
    }

    /** nothing asked, and always an answer */
    private void forget(final String name) {
        say("Forgetting " + name + "…");
        call(new Answer() {
            @Override
            public void got(Hmgapid.Result r, String why) {
                if (why == null) {
                    if (name.equals(keptName)) keep(null, "");
                    say(WifiSteps.forgotten(name, r.output));
                } else {
                    say(name + " couldn't be forgotten: " + why, "Try again", new Runnable() {
                        @Override
                        public void run() {
                            forget(name);
                        }
                    });
                }
                load(false);
            }
        }, "wifi", "forget", name);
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
     * What the second hotspot waits for (Ap2Wait), off the UI thread. looks: more than one right after a connection, as
     * the keeper notes the first one just after it says "up"
     */
    static String waiting(int looks) throws InterruptedException {
        String w = Ap2Wait.NO;
        for (int i = 0; i < looks; i++) {
            if (i > 0) Thread.sleep(1000);
            try {
                Hmgapid.Result r = Hmgapid.call("ap2", "waiting");
                w = Ap2Wait.word(r.code, r.output);
            } catch (Exception e) {
                return Ap2Wait.NO;
            }
            if (!Ap2Wait.WIFI.equals(w)) break;
        }
        return w;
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
                                ap2Wait();
                            }
                        },
                        d.equals("off") ? "Not yet tested on this head unit type. If the second hotspot can't start, the car's own hotspot "
                                + "is used until the next restart." : null);
                ap2 = Ui.column(a);
                card.addView(ap2);
                ap2Wait();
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
        ap2Wait();
        String s = Ap2Wait.note(answer);
        if (!Ap2Wait.restarts(answer)) {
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

    /** under its switch: what it waits for, with Restart now when that's all it takes (the switch itself says no to it) */
    private void ap2Wait() {
        if (ap2 == null) return;
        new Ui.Job<String>() {
            @Override
            String work() throws Exception {
                return waiting(1);
            }

            @Override
            void done(String w, Exception e) {
                String text = Ap2Wait.text(e != null ? Ap2Wait.NO : w);
                ap2.removeAllViews();
                if (text == null) return;
                tab.note(ap2, text);
                if (!Ap2Wait.RESTART.equals(w)) return;
                LinearLayout row = Ui.row(a);
                Ui.button(row, "Restart now", true, new View.OnClickListener() {
                    @Override
                    public void onClick(View v) {
                        Park.confirmRestart(a);
                    }
                });
                ap2.addView(row);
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
        tab.note(h, "With the second hotspot on (below): your own hotspot, with its own name. If it has no key, "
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

}
