package hmgapi.app;

import android.content.Context;
import android.content.DialogInterface;
import android.content.SharedPreferences;
import android.os.SystemClock;

/**
 * Connecting to home Wi-Fi from the app, in P: saves the network first when it's new (or its password
 * is), asks the keeper for it (hmgapid wifi use | now), and shows how far it really got (WifiSteps, from
 * wifi.json) with the time and Stop. It ends by itself: connected, or why not and what to do next, with
 * the request taken back, so nothing keeps trying unseen. The password goes to hmgapid only, never to a
 * log or a command line.
 */
final class WifiConnect {
    /** over: it ended, look again (said: words for the page, or null). password: Change password */
    interface Page {
        void over(String said);

        void password(String name);
    }

    private final MainActivity a;
    private final String name;       // null: any saved network
    private final String key;        // null: it's saved already; "": save it as an open network
    private final boolean open;      // a network without a password
    private final boolean rejoin;    // joined with the old password now: "up" is still that for a moment
    private final int minutes;       // 0: no limit
    private final Page page;         // null: not from the Wi-Fi page (Get mods, Updates)
    private final Runnable then;     // connected, not from the Wi-Fi page
    private Ui.Wait wait;
    private volatile boolean stopped;
    private boolean choose;          // Stop was "Choose another network"

    private static final int GAVE_UP = -2, STOPPED = -3;
    /** hmgapid wifi now's own */
    static final int DEFAULT_MINUTES = 30;

    private WifiConnect(MainActivity a, String name, String key, boolean open, boolean rejoin, int minutes, Page page, Runnable then) {
        this.a = a;
        this.name = name;
        this.key = key;
        this.open = open;
        this.rejoin = rejoin;
        this.minutes = minutes;
        this.page = page;
        this.then = then;
    }

    /** from the Wi-Fi page. name null: any saved network; key null: saved already */
    static void start(MainActivity a, String name, String key, boolean open, boolean rejoin, Page page) {
        new WifiConnect(a, name, key, open, rejoin, minutes(a), page, null).run();
    }

    /** the page's time limit (minutes, 0: none), kept from last time */
    static int minutes(Context c) {
        SharedPreferences p = c.getSharedPreferences("hmgapi", Context.MODE_PRIVATE);
        return p.getBoolean("wifi_now_timer", true) ? p.getInt("wifi_now_minutes", DEFAULT_MINUTES) : 0;
    }

    /**
     * Get mods and Updates, offline: home Wi-Fi for 15 minutes when a network is saved, then the check;
     * with home Wi-Fi off or nothing saved, its page, to choose one.
     */
    static void offline(final MainActivity a, final Runnable then) {
        new Ui.Job<Boolean>() {
            @Override
            Boolean work() throws Exception {
                Hmgapid.Result on = Hmgapid.call("allow", "home_wifi"), saved = Hmgapid.call("wifi", "saved");
                boolean off = !"on".equals(on.output.trim()) && "off".equals(HomeWifiPage.state());
                return !off && saved.code == 0 && saved.output.trim().length() > 0;
            }

            @Override
            void done(Boolean ready, Exception e) {
                if (e != null) a.message("Not connected", Hmgapid.unreachable(e));
                else if (ready) new WifiConnect(a, null, null, false, false, 15, null, then).run();
                else openPage(a);
            }
        }.start(a);
    }

    /** Settings > Wi-Fi, with the way back to Get mods once it's connected */
    static void openPage(MainActivity a) {
        SettingsTab.current = SettingsTab.WIFI;
        a.show(MainActivity.SETTINGS);
        HomeWifiPage.fromGet = true;
    }

    private void run() {
        final long began = SystemClock.elapsedRealtime();
        wait = new Ui.Wait(a, name == null ? "Connecting to home Wi-Fi" : "Connecting to " + name, "Starting the car's Wi-Fi…",
                WifiSteps.phone(HomeWifiPage.beside(), true) + " Keep the car in P.", began, false, "Stop", new Runnable() {
                    @Override
                    public void run() {
                        stopped = true;
                        if (page != null) page.over("Stopping…");
                    }
                }, page == null ? "Choose a network" : null, new Runnable() {
                    @Override
                    public void run() {
                        choose = true;
                        stopped = true;
                    }
                }, null);
        new Ui.Job<Hmgapid.Result>() {
            private boolean password;   // a new password may help

            @Override
            Hmgapid.Result work() throws Exception {
                Hmgapid.Result r;
                if (key != null) {
                    r = key.isEmpty() ? Hmgapid.call("wifi", "join", name) : Hmgapid.call("wifi", "join", name, key);
                    if (r.code != 0) {
                        password = true;
                        return r;
                    }
                }
                if (stopped) return said(STOPPED, "");
                r = ask();
                if (r.code != 0) return r;
                WifiSteps steps = new WifiSteps(name, rejoin);
                boolean tells = true;   // hmgapid wifi current (an older hmgapid doesn't know it)
                int at = WifiSteps.GOING;
                for (long asked = SystemClock.elapsedRealtime(); at == WifiSteps.GOING && !stopped; Thread.sleep(1000)) {
                    String state = HomeWifiPage.state(), joined = null;
                    if (tells && name != null && !"searching".equals(state)) {
                        joined = "";
                        try {
                            Hmgapid.Result c = Hmgapid.call("wifi", "current");
                            tells = c.code != 2;
                            if (c.code == 0) joined = WifiNets.name(HomeWifiPage.line(c.output));
                            else if (!tells) joined = null;
                        } catch (java.io.IOException e) {
                            // asked again in a second; a request left behind would go on unseen
                        }
                    }
                    at = steps.look((SystemClock.elapsedRealtime() - asked) / 1000, state, joined);
                    show(steps.text);
                }
                if (at == WifiSteps.DONE) return said(0, "");
                password = steps.password;   // (a page's own network)
                String text = steps.text;
                r = Hmgapid.call("wifi", "back");   // stopped, or given up: nothing goes on trying unseen
                if (r.code != 0) text = (stopped ? "" : text + "\n\n") + "It couldn't be stopped: " + WifiSteps.sentence(r.output);
                return said(stopped ? r.code == 0 ? STOPPED : GAVE_UP : GAVE_UP, text);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                wait.close();
                if (e != null) {
                    failed(Hmgapid.unreachable(e), false);
                } else if (r.code == 0) {
                    HomeWifiPage.keep(null, "");
                    connected();
                } else if (r.code == STOPPED) {
                    if (choose) openPage(a);
                    else if (page != null) page.over("Stopped. " + (name == null ? "Home Wi-Fi isn't connected." : name + " isn't connected."));
                } else {
                    failed(r.code == GAVE_UP ? r.output : WifiSteps.sentence(r.output), password);
                }
            }
        }.start(a);
    }

    /** the request itself: this network (wifi use), or any saved one (wifi now, and all an older hmgapid knows) */
    private Hmgapid.Result ask() throws Exception {
        String m = String.valueOf(minutes);
        if (name == null) return Hmgapid.call("wifi", "now", m);
        // use takes now's default minutes, or keeps a running request's: another limit is asked for first
        boolean first = minutes != DEFAULT_MINUTES;
        if (first) {
            Hmgapid.Result r = Hmgapid.call("wifi", "now", m);
            if (r.code != 0) return r;
        }
        Hmgapid.Result r = Hmgapid.call("wifi", "use", name);
        if (r.code == 2 && r.output.startsWith("usage")) return first ? said(0, "") : Hmgapid.call("wifi", "now", m);
        if (r.code != 0 && first) Hmgapid.call("wifi", "back");
        return r;
    }

    private static Hmgapid.Result said(int code, String text) {
        Hmgapid.Result r = new Hmgapid.Result();
        r.code = code;
        r.output = text;
        return r;
    }

    private void show(final String text) {
        a.runOnUiThread(new Runnable() {
            @Override
            public void run() {
                wait.say(text);
            }
        });
    }

    private void connected() {
        if (page == null) {
            then.run();
            return;
        }
        page.over(null);
        Ui.Ask d = new Ui.Ask(a).setTitle(name == null ? "Connected to home Wi-Fi" : "Connected to " + name).setMessage(WifiSteps.stays(minutes));
        if (HomeWifiPage.fromGet) {
            HomeWifiPage.fromGet = false;
            d.setNegativeButton("Stay here", null).setPositiveButton("Open Get mods", new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface x, int w) {
                    CatalogTab.checkNow = true;
                    a.show(MainActivity.GET);
                }
            });
        } else {
            d.setPositiveButton("OK", null);
        }
        d.show();
    }

    /** why, and ways on: again, another password, or (from Get mods) another network */
    private void failed(String why, boolean password) {
        if (page != null) page.over(null);
        Ui.Ask d = new Ui.Ask(a).setTitle(name == null ? "Not connected" : "Not connected to " + name).setMessage(why)
                .setNegativeButton("Close", null)
                .setPositiveButton("Try again", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface x, int w) {
                        new WifiConnect(a, name, key, open, rejoin, minutes, page, then).run();
                    }
                });
        if (page == null) {
            d.setNeutralButton("Choose a network", new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface x, int w) {
                    openPage(a);
                }
            });
        } else if (password && !open) {
            d.setNeutralButton("Change password", new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface x, int w) {
                    page.password(name);
                }
            });
        }
        d.show();
    }
}
