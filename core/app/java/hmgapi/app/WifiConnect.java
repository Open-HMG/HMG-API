package hmgapi.app;

import android.content.Context;
import android.content.DialogInterface;
import android.content.SharedPreferences;
import android.os.SystemClock;

/**
 * Connecting to home Wi-Fi from the app, in P: saves the network first when it's new (or its password
 * is), asks the keeper for it (hmgapid wifi now, use), and shows how far it really got (WifiTry, by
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
    private final boolean rejoin;    // the car is on it now, with what was saved before (WifiTry)
    private final int minutes;       // 0: no limit
    private final Page page;         // null: not from the Wi-Fi page (Get mods, Updates)
    private final Runnable then;     // connected, not from the Wi-Fi page
    private Ui.Wait wait;
    private final WifiTry attempt;
    private boolean choose;          // Stop was "Choose another network"
    private String waits = Ap2Wait.NO;   // connected: what the second hotspot waits for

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
        attempt = new WifiTry(name, key, rejoin, minutes);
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
     * with home Wi-Fi off, nothing saved or the network on the hotspot's addresses, its page, which has the way on.
     */
    static void offline(final MainActivity a, final Runnable then) {
        if (a.askingWifi) return;   // tapped again before the answer: one try, one dialog
        a.askingWifi = true;
        new Ui.Job<Boolean>() {
            @Override
            Boolean work() throws Exception {
                Hmgapid.Result on = Hmgapid.call("allow", "home_wifi"), saved = Hmgapid.call("wifi", "saved");
                boolean off = !"on".equals(on.output.trim()) && "off".equals(HomeWifiPage.read().state);
                return !off && !HomeWifiPage.read().clash && saved.code == 0 && saved.output.trim().length() > 0;
            }

            @Override
            void done(Boolean ready, Exception e) {
                a.askingWifi = false;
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
                WifiSteps.phone(HomeWifiPage.read().beside, true) + " Keep the car in P.", began, false, "Stop", new Runnable() {
                    @Override
                    public void run() {
                        attempt.stopped = true;
                        if (page != null) page.over("Stopping…");
                    }
                }, page == null ? "Choose a network" : null, new Runnable() {
                    @Override
                    public void run() {
                        choose = true;
                        attempt.stopped = true;
                    }
                }, null);
        new Ui.Job<Integer>() {
            @Override
            Integer work() throws Exception {
                int end = attempt.go(car);
                if (end == WifiTry.CONNECTED && page != null) waits = HomeWifiPage.waiting(3);
                return end;
            }

            @Override
            void done(Integer end, Exception e) {
                wait.close();
                if (e != null) {
                    failed(Hmgapid.unreachable(e), false);
                } else if (end == WifiTry.CONNECTED) {
                    HomeWifiPage.keep(null, "");
                    connected();
                } else if (end == WifiTry.SAVED) {
                    saved();
                } else if (end == WifiTry.STOPPED) {
                    if (choose) openPage(a);
                    else if (page != null && !attempt.replaced) page.over("Stopped. " + (name == null ? "Home Wi-Fi isn't connected." : name + " isn't connected."));
                } else {
                    failed(attempt.text, attempt.password);
                }
            }
        }.start(a);
    }

    /** hmgapid and wifi.json, for the try */
    private final WifiTry.Car car = new WifiTry.Car() {
        @Override
        public WifiTry.Answer call(String... args) throws Exception {
            Hmgapid.Result r = Hmgapid.call(args);
            return new WifiTry.Answer(r.code, r.output);
        }

        @Override
        public String state() {
            return HomeWifiPage.read().step();
        }

        @Override
        public void show(String text) {
            WifiConnect.this.show(text);
        }

        @Override
        public long clock() {
            return SystemClock.elapsedRealtime() / 1000;
        }

        @Override
        public void pause() throws InterruptedException {
            Thread.sleep(1000);
        }
    };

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
        Ui.Ask d = new Ui.Ask(a).setTitle(name == null ? "Connected to home Wi-Fi" : "Connected to " + name)
                .setMessage(WifiSteps.stays(minutes, HomeWifiPage.read().beside) + Ap2Wait.connected(waits));
        final boolean restart = Ap2Wait.RESTART.equals(waits), get = HomeWifiPage.fromGet;
        HomeWifiPage.fromGet = false;
        DialogInterface.OnClickListener again = new DialogInterface.OnClickListener() {
            @Override
            public void onClick(DialogInterface x, int w) {
                Park.confirmRestart(a);
            }
        };
        if (get) {
            d.setNegativeButton(restart ? "Later" : "Stay here", null).setPositiveButton("Open Get mods", new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface x, int w) {
                    CatalogTab.checkNow = true;
                    a.show(MainActivity.GET);
                }
            });
            if (restart) d.setNeutralButton("Restart now", again);
        } else if (restart) {
            d.setNegativeButton("Later", null).setPositiveButton("Restart now", again);
        } else {
            d.setPositiveButton("OK", null);
        }
        d.show();
    }

    /** kept, but not connected with it: why, and what gets it used. What was typed stays too, as it hasn't been tried */
    private void saved() {
        page.over(null);
        Ui.Ask d = new Ui.Ask(a).setTitle(name + " is saved").setMessage(attempt.text);
        if (attempt.restart) {
            d.setNegativeButton("Later", null).setPositiveButton("Restart now", new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface x, int w) {
                    Park.restart(a);   // only in P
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
