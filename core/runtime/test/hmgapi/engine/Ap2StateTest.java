package hmgapi.engine;

/** The Wi-Fi hooks' reading of the keeper's ap2 state, and Android Auto's interface names in ap2 mode. */
public final class Ap2StateTest {
    static int fail;

    static void check(String what, Object want, Object got) {
        boolean ok = want == null ? got == null : want.equals(got);
        System.out.println((ok ? "ok    " : "FAIL  ") + what + (ok ? "" : ": wanted [" + want + "], got [" + got + "]"));
        if (!ok) fail = 1;
    }

    static String s(int[][] steps) {
        StringBuilder b = new StringBuilder();
        for (int[] x : steps) b.append(b.length() == 0 ? "" : " ").append(x[0]).append('/').append(x[1]);
        return b.toString();
    }

    public static void main(String[] a) {
        Object[] r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 13, \"iface\": \"tether\", \"channel\": 149}", "b-1");
        check("ap2 on, up: on", true, r[0]);
        check("... its interface as published", "tether", r[6]);
        check("... wlan1, where the driver wouldn't make tether", "wlan1", Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"iface\": \"wlan1\"}", "b-1")[6]);
        check("... none published (an older keeper): tether", "tether", Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\"}", "b-1")[6]);
        check("... not a plain name: tether", "tether", Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"iface\": \"wl an/1\"}", "b-1")[6]);
        check("... state 13 (enabled)", 13, r[1]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-0\", \"state\": 13}", "b-1");
        check("a file from before a restart: off", false, r[0]);
        check("... and reads as disabled", 11, r[1]);
        r = Ap2State.parse("{\"mode\": \"off\", \"boot\": \"b-1\", \"state\": 13}", "b-1");
        check("ap2 mode off: off", false, r[0]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 14}", "b-1");
        check("a start that failed: 14 (failed)", 14, r[1]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 99}", "b-1");
        check("a state outside WIFI_AP_STATE_*: disabled", 11, r[1]);
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\"}", "b-1");
        check("no state: disabled", 11, r[1]);
        check("Android Auto, ap2 mode: the second hotspot (tether) answers wlan0", "wlan0", Ap2State.displayName("tether", true, "tether"));
        check("... on wlan1 where it is there: that one answers wlan0", "wlan0", Ap2State.displayName("wlan1", true, "wlan1"));
        check("... then tether isn't it", null, Ap2State.displayName("tether", true, "wlan1"));
        check("... none published: tether", "wlan0", Ap2State.displayName("tether", true, null));
        check("... the car's own client answers wlan0-client", "wlan0-client", Ap2State.displayName("wlan0", true, "tether"));
        check("... others their own", null, Ap2State.displayName("rmnet0", true, "tether"));
        check("ap2 mode off: every interface its own", null, Ap2State.displayName("tether", false, "tether"));
        r = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 13, \"gen\": 7}", "b-1");
        check("the keeper's start count", "7", r[2]);
        check("... none in an older file", null, Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 13}", "b-1")[2]);

        check("the owner's own hotspot: apMode 1", 1, Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 13, \"apmode\": 1}", "b-1")[3]);
        check("... the projection AP, or an older file: 2", "2 2", Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"apmode\": 2}", "b-1")[3] + " "
                + Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\"}", "b-1")[3]);
        check("a start while one is up: ignored, as stock", true, Ap2State.ignoreStart(13));
        check("... or starting", true, Ap2State.ignoreStart(12));
        check("... off or failed: started", "false false", Ap2State.ignoreStart(11) + " " + Ap2State.ignoreStart(14));

        // the hooks' choice for a start or stop
        check("the keeper's own tool (root): Android's own service", Ap2State.STOCK, Ap2State.route(true, 0, true, false, 13));
        check("... a start from it too (the stock hotspot it stops and starts)", Ap2State.STOCK, Ap2State.route(true, 0, true, true, 11));
        check("ap2 mode off: Android's own", Ap2State.STOCK, Ap2State.route(false, 10050, true, true, 11));
        check("no CHANGE_WIFI_STATE: Android's own (its check refuses it)", Ap2State.STOCK, Ap2State.route(true, 10050, false, true, 11));
        check("a stop with nothing of ours up (a stock hotspot from before): Android's own", Ap2State.STOCK, Ap2State.route(true, 10050, true, false, 11));
        check("a stop of ours: the keeper's", Ap2State.ASK, Ap2State.route(true, 10050, true, false, 13));
        check("a start while ours is up: ignored, as stock", Ap2State.IGNORE, Ap2State.route(true, 10050, true, true, 13));
        check("a start: the keeper's", Ap2State.ASK, Ap2State.route(true, 10050, true, true, 11));

        // the broadcasts for the keeper's own changes, in the stock Wi-Fi service's order ({state, previous})
        check("off to on: enabling, enabled", "12/11 13/12", s(Ap2State.steps(11, 13, false)));
        check("off to starting: enabling", "12/11", s(Ap2State.steps(11, 12, false)));
        check("starting to on: enabled", "13/12", s(Ap2State.steps(12, 13, false)));
        check("starting to failed: failed", "14/12", s(Ap2State.steps(12, 14, false)));
        check("off to failed (the start not seen): enabling, failed", "12/11 14/12", s(Ap2State.steps(11, 14, false)));
        check("on to off: disabling, disabled", "10/13 11/10", s(Ap2State.steps(13, 11, false)));
        check("on to starting (a restart): disabling, disabled, enabling", "10/13 11/10 12/11", s(Ap2State.steps(13, 12, true)));
        check("on to on, started again in between: the whole restart", "10/13 11/10 12/11 13/12", s(Ap2State.steps(13, 13, true)));
        check("on to on, same start: nothing", "", s(Ap2State.steps(13, 13, false)));
        check("on to failed (a restart that failed)", "10/13 11/10 12/11 14/12", s(Ap2State.steps(13, 14, true)));
        check("failed, tried again, failed again: enabling, failed", "12/14 14/12", s(Ap2State.steps(14, 14, true)));
        check("failed, then up: enabling, enabled", "12/14 13/12", s(Ap2State.steps(14, 13, true)));
        check("failed to off: disabled", "11/14", s(Ap2State.steps(14, 11, false)));
        check("off to off: nothing", "", s(Ap2State.steps(11, 11, false)));

        // told once: the keeper's own changes, and the ones the apps asked for
        Ap2State.Teller t = new Ap2State.Teller();
        check("watcher: off at first, nothing to tell", "", s(t.keeper(true, 11, "4")));
        check("the keeper starts it: told", "12/11", s(t.keeper(true, 12, "5")));
        check("... and it's on: told", "13/12", s(t.keeper(true, 13, "5")));
        check("... looked at again: nothing", "", s(t.keeper(true, 13, "5")));
        check("an app asks it off: disabling, as the stock service", "10/13", s(new int[][] { t.askBegins(10) }));
        check("... the keeper's file meanwhile: not told twice", "", s(t.keeper(true, 11, "5")));
        check("... done: disabled", "11/10", s(new int[][] { t.askEnds(11, "5") }));
        check("... the watcher after it: nothing", "", s(t.keeper(true, 11, "5")));
        t.askBegins(12);
        check("an app asks it on: the keeper's start not told by the watcher", "", s(t.keeper(true, 12, "6")));
        t.askEnds(13, "6");
        check("... nor after it (the same start)", "", s(t.keeper(true, 13, "6")));
        check("the keeper restarts it (home Wi-Fi moved): the whole restart", "10/13 11/10 12/11 13/12", s(t.keeper(true, 13, "7")));
        check("ap2 mode off with the hotspot on: told off, so the apps' sticky \"enabled\" doesn't stay", "10/13 11/10", s(t.keeper(false, 11, null)));
        check("... then nothing (the stock service speaks)", "", s(t.keeper(false, 11, null)));
        check("... on again with the hotspot up: told from off", "12/11 13/12", s(t.keeper(true, 13, "7")));

        // the keeper's word for this boot (fresh) and whether a start may be asked for yet (ready)
        Object[] f = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 11, \"ready\": false}", "b-1");
        check("this boot, not ready: fresh", true, f[4]);
        check("... not ready", false, f[5]);
        f = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 11, \"ready\": true}", "b-1");
        check("... ready", true, f[5]);
        f = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-0\", \"state\": 13, \"ready\": true}", "b-1");
        check("a file from before a restart: not fresh, not ready", "false false", f[4] + " " + f[5]);
        f = Ap2State.parse("{\"mode\": \"fallback\", \"boot\": \"b-1\", \"state\": 11, \"ready\": true}", "b-1");
        check("fallen back this boot: off, but fresh (the hooks stand aside at once)", "false true", f[0] + " " + f[4]);
        f = Ap2State.parse("{\"mode\": \"on\", \"boot\": \"b-1\", \"state\": 13}", "b-1");
        check("an older keeper's file (no ready field): not ready", false, f[5]);

        // the car's own boot-time start: held until the keeper says what this boot is
        check("no file at all (this unit never had ap2 mode): never held", false, Ap2State.hold(false, false, false, false));
        check("a file from an earlier boot, nothing this boot yet: held", true, Ap2State.hold(true, false, false, false));
        check("ap2 mode this boot, not ready: held", true, Ap2State.hold(true, true, true, false));
        check("ap2 mode, ready: not held (asked for as any start)", false, Ap2State.hold(true, true, true, true));
        check("ap2 mode off this boot: not held", false, Ap2State.hold(true, true, false, false));
        check("held, nothing from the keeper yet: wait", Ap2State.WAIT, Ap2State.release(false, false, false, 5000));
        check("... ap2 mode, not ready: wait", Ap2State.WAIT, Ap2State.release(true, true, false, 5000));
        check("... ready: to the keeper", Ap2State.KEEPER, Ap2State.release(true, true, true, 5000));
        check("... off or fallen back this boot: Android's own hotspot", Ap2State.STOCK_NOW, Ap2State.release(true, false, false, 5000));
        check("... no word within 90 s: Android's own hotspot", Ap2State.STOCK_NOW, Ap2State.release(false, false, false, Ap2State.HOLD_MS));
        check("... ap2 mode but never ready within 90 s: Android's own hotspot", Ap2State.STOCK_NOW, Ap2State.release(true, true, false, Ap2State.HOLD_MS));
        Ap2State.Teller h = new Ap2State.Teller();
        check("a held start: the apps told it's starting", "12/11", s(new int[][] { h.held() }));
        check("... the keeper has it up: told on", "13/12", s(h.keeper(true, 13, "1")));
        h = new Ap2State.Teller();
        h.held();
        h.forget();
        check("a held start handed to Android's own service: nothing said by the hooks (Android tells them)", "", s(h.keeper(false, 11, null)));
        // the car's own Settings, with ap2 mode's hotspot up
        check("an app turns the client off, the second hotspot up: kept on", true, Ap2State.keepClient(true, 1000, false, 13));
        check("... starting: kept on", true, Ap2State.keepClient(true, 1000, false, 12));
        check("... the hotspot off too (Enable Hotspot turns it off just before its own start): kept on", true, Ap2State.keepClient(true, 1000, false, 11));
        check("the owner's own hotspot asked for while projection's is up: replaces it", Ap2State.ASK, Ap2State.route(true, 1000, true, true, 13, 1, 2));
        check("... while projection's is starting: replaces it", Ap2State.ASK, Ap2State.route(true, 1000, true, true, 12, 1, 2));
        check("projection asked for while the owner's own is up: ignored, as stock", Ap2State.IGNORE, Ap2State.route(true, 1000, true, true, 13, 2, 1));
        check("the owner's own asked for again while it's up: ignored", Ap2State.IGNORE, Ap2State.route(true, 1000, true, true, 13, 1, 1));
        check("... turning it on: as asked", false, Ap2State.keepClient(true, 1000, true, 13));
        check("... root (the keeper's own tool): as asked", false, Ap2State.keepClient(true, 0, false, 13));
        check("... outside ap2 mode: as asked", false, Ap2State.keepClient(false, 1000, false, 13));
        check("the Wi-Fi settings stop the projection hotspot (their page opened): ignored", true, Ap2State.ignoreSettingsStop(true, Ap2State.WIFI_SETTINGS, 2, 13));
        check("... the owner's own hotspot: stopped, as stock", false, Ap2State.ignoreSettingsStop(true, Ap2State.WIFI_SETTINGS, 1, 13));
        check("... another app (projection's own): stopped", false, Ap2State.ignoreSettingsStop(true, "com.daudio.app.phoneprojection", 2, 13));
        check("... nothing up: as stock", false, Ap2State.ignoreSettingsStop(true, Ap2State.WIFI_SETTINGS, 2, 11));
        check("... outside ap2 mode: as stock", false, Ap2State.ignoreSettingsStop(false, Ap2State.WIFI_SETTINGS, 2, 13));
        check("the client's tab in English: Wi-Fi Client", "Wi-Fi Client", Ap2State.clientLabel("en"));
        check("... French", "Client Wi-Fi", Ap2State.clientLabel("fr"));
        check("... Spanish", "Cliente Wi-Fi", Ap2State.clientLabel("es"));
        check("... another language: the stock text", null, Ap2State.clientLabel("de"));
        check("... no locale: the stock text", null, Ap2State.clientLabel(null));
        System.exit(fail);
    }
}
