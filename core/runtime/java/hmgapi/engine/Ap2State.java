package hmgapi.engine;

import java.util.Map;

/**
 * The projection hotspot on its own interface (the home Wi-Fi keeper's ap2 mode: HomeWifi.AP2_IF, tether), as HMG-API's
 * Wi-Fi hooks read it:
 * the keeper's public/ap2.json ({"mode", "boot", "state", "iface", "channel", "gen"}), what the projection
 * apps have been told of it (WIFI_AP_STATE_CHANGED: Teller), and the interface names
 * Android Auto's process sees while it's on. Plain Java, so the tests run it off-car (hmgapi.hook.Ap2 uses it).
 */
public final class Ap2State {
    /** the second hotspot's interface where the keeper hasn't published one (HomeWifi.AP2_IF), for HMG-API's Wi-Fi hooks */
    public static final String IFACE = HomeWifi.AP2_IF;
    private Ap2State() {}

    public static final int DISABLING = 10, DISABLED = 11, ENABLING = 12, ENABLED = 13, FAILED = 14;

    /** {on, state, gen, apMode, fresh, ready, iface}: on only in ap2 mode and for this boot (a file from before a restart is
     *  off; "fallback": the keeper went back to the car's own hotspot this boot, off too); a state outside WifiManager's
     *  WIFI_AP_STATE_* reads as off; gen: the keeper's count of hotspot starts (null: none); apMode: WifiManager's, 1
     *  the owner's own hotspot, 2 the projection AP (none or anything else: 2); fresh: the keeper has said something
     *  this boot; ready: it's past the start of Android's Wi-Fi this boot (a start may be asked for now); iface: the second
     *  hotspot's interface as published (HomeWifi.AP2_IF where none is, or it isn't a plain name) */
    public static Object[] parse(String json, String boot) {
        Map<String, Object> m = Json.object(json);
        boolean fresh = boot != null && boot.equals(m.get("boot"));
        boolean on = "on".equals(m.get("mode")) && fresh;
        Object s = m.get("state");
        int st = s instanceof Number ? ((Number) s).intValue() : DISABLED;
        if (st < DISABLING || st > FAILED) st = DISABLED;
        Object g = m.get("gen"), am = m.get("apmode"), i = m.get("iface");
        String iface = i instanceof String && ((String) i).matches("[a-z0-9]{1,15}") ? (String) i : HomeWifi.AP2_IF;
        int mode = am instanceof Number && ((Number) am).intValue() == 1 ? 1 : 2;
        return new Object[] { on, on ? st : DISABLED, g instanceof Number ? String.valueOf(((Number) g).longValue()) : null, mode,
                fresh, fresh && Boolean.TRUE.equals(m.get("ready")), iface };
    }

    /** how long a held boot-time start waits for the keeper's word before it goes to Android's own hotspot */
    public static final long HOLD_MS = 90000;

    /**
     * Whether a hotspot start (from a caller the stock check lets through, not root) is held: kept back, with the
     * apps told it's starting, until the keeper says what this boot is. Only at boot: the car's Wi-Fi service
     * starts the projection hotspot itself seconds after boot, before the keeper is up. Held while the keeper has
     * a file from an earlier boot (this unit has had ap2 mode) and hasn't said anything this boot yet, or has said
     * ap2 mode but isn't ready (Android's Wi-Fi still starting). A unit that never had ap2 mode has no file: never held.
     */
    public static boolean hold(boolean fileThere, boolean fresh, boolean on, boolean ready) {
        if (!fileThere) return false;
        if (!fresh) return true;
        return on && !ready;
    }

    public static final int WAIT = 0, KEEPER = 1, STOCK_NOW = 2;

    /**
     * A held start, at each look at the keeper's file: WAIT; KEEPER, the keeper's ap2 up now (ap2 mode, ready; a
     * hotspot it's already starting or has up is just told); STOCK_NOW, passed to Android's own service as it was
     * asked (ap2 mode off or fallen back this boot, or no word from the keeper within HOLD_MS).
     */
    public static int release(boolean fresh, boolean on, boolean ready, long heldMs) {
        if (fresh && !on) return STOCK_NOW;
        if (fresh && ready) return KEEPER;
        return heldMs >= HOLD_MS ? STOCK_NOW : WAIT;
    }

    static final int[][] NONE = new int[0][];

    /**
     * The WIFI_AP_STATE_CHANGED broadcasts ({state, previous} each) that take the apps from what they were
     * last told to the hotspot's state now, in the order Android's Wi-Fi service sends them: a start is
     * enabling then enabled (or failed), a stop disabling then disabled, a restart a stop then a start.
     * restarted: the keeper started the hotspot again since (its start count moved), even if the state
     * reads the same (a quick restart between two looks).
     */
    public static int[][] steps(int told, int now, boolean restarted) {
        java.util.List<int[]> out = new java.util.ArrayList<int[]>();
        int l = told;
        if (now == DISABLED || now == DISABLING) {
            if (l == ENABLED || l == ENABLING) out.add(new int[] { l = DISABLING, told });
            if (now == DISABLED && l != DISABLED) out.add(new int[] { DISABLED, l });
            return out.toArray(NONE);
        }
        if (l == now && !restarted) return NONE;
        if (l == ENABLING && !restarted) return new int[][] { { now, l } };   // the start it was told of, ended
        // a new start: stopped first if it was on (or starting)
        if (l == ENABLED || l == ENABLING) { out.add(new int[] { DISABLING, l }); out.add(new int[] { DISABLED, DISABLING }); l = DISABLED; }
        else if (l == DISABLING) { out.add(new int[] { DISABLED, l }); l = DISABLED; }
        out.add(new int[] { ENABLING, l });
        if (now != ENABLING) out.add(new int[] { now, ENABLING });
        return out.toArray(NONE);
    }

    /**
     * What the projection apps have been told, so every change of the second hotspot is told once, whoever
     * made it: a start or stop they asked for (Ap2.request tells them of it itself, as it runs) or the
     * keeper's own (its file read; ignored while an asked one runs). When ap2 mode goes off (switched off,
     * a file from before a restart) a hotspot the apps were told is on is told off (disabling, disabled), so
     * their sticky "enabled" doesn't stay; after that nothing is told (Android's own Wi-Fi service speaks for
     * its own hotspot then), and it starts again from "off".
     */
    public static final class Teller {
        int told = DISABLED, asked;
        String gen;

        /** a start or stop they asked for begins: {step, previous} to tell */
        public synchronized int[] askBegins(int step) {
            asked++;
            int[] r = { step, told };
            told = step;
            return r;
        }

        /** ... ended: {end, previous} to tell; g: the keeper's start count once it's done */
        public synchronized int[] askEnds(int end, String g) {
            if (asked > 0) asked--;
            int[] r = { end, told };
            told = end;
            gen = g;
            return r;
        }

        /** the keeper's file, read: the broadcasts to send for its own changes */
        public synchronized int[][] keeper(boolean on, int now, String g) {
            if (asked > 0) return NONE;
            if (!on) {
                int[][] s = steps(told, DISABLED, false);
                told = DISABLED;
                gen = null;
                return s;
            }
            boolean restarted = g != null && gen != null && !g.equals(gen);
            int[][] s = steps(told, now, restarted);
            told = now;
            gen = g;
            return s;
        }

        public synchronized int told() { return told; }

        /** a held boot-time start: {starting, previous} to tell, as Android's own service would at a start */
        public synchronized int[] held() {
            int[] r = { ENABLING, told };
            told = ENABLING;
            return r;
        }

        /** a held start handed to Android's own service: it tells the apps itself from here, so nothing is said */
        public synchronized void forget() {
            told = DISABLED;
            gen = null;
        }
    }

    /**
     * A hotspot start asked for while one is already up or starting: ignored, as the stock Wi-Fi service
     * ignores it (one hotspot at a time; the plain one and the projection AP don't take each other over).
     * A stop from either call stops whichever is up, as stock.
     */
    public static boolean ignoreStart(int state) { return state == ENABLED || state == ENABLING; }

    public static final int STOCK = 0, IGNORE = 1, ASK = 2;

    /**
     * What the Wi-Fi hooks do with a start or stop of the hotspot (setWifiApEnabled, ...ForConnectivity):
     * STOCK, Android's own service as it is: outside ap2 mode; from root (the keeper's own WifiAp tool: it stops
     * the stock wlan0 hotspot itself); from a caller without CHANGE_WIFI_STATE (the stock check refuses it, as
     * without HMG-API); a stop with nothing of ours up (Android's own hotspot, if any). IGNORE: a start while ours
     * is up or starting (as stock). ASK: the keeper's ap2 up or down.
     */
    public static int route(boolean on, int callingUid, boolean permitted, boolean up, int state) {
        return route(on, callingUid, permitted, up, state, 2, 2);
    }

    /**
     * ... with the hotspot asked for (apMode: 1 the owner's own, 2 projection) and the one up now: the owner's own
     * started while projection's is up or starting replaces it (ASK: the keeper's ap2 plain takes projection down
     * first), as the owner asked for it; any other start while one is up or starting is ignored, as stock.
     */
    public static int route(boolean on, int callingUid, boolean permitted, boolean up, int state, int asked, int current) {
        if (callingUid == 0 || !on || !permitted) return STOCK;
        if (!up && state == DISABLED) return STOCK;
        if (up && ignoreStart(state)) return asked == 1 && current == 2 ? ASK : IGNORE;
        return ASK;
    }

    /** the car's own Wi-Fi settings app (HKMC_WifiSettings): its process name, as /proc/<pid>/cmdline gives it */
    public static final String WIFI_SETTINGS = "com.hkmc.wifisettings";

    /**
     * An app turning the car's Wi-Fi client off (WifiService.setWifiEnabled(false)) in ap2 mode, whatever the
     * hotspot's state: kept back, the client stays on. The stock Settings turn the client off before their own hotspot
     * (Enable Hotspot, by touch, voice or shortcut), as only one could run; on the second hotspot both do, and a client turned off
     * can reload the Wi-Fi driver, which takes the second hotspot's interface with it. Root (the keeper's own tool)
     * and turning it on pass.
     */
    public static boolean keepClient(boolean on, int callingUid, boolean enable, int state) {
        // in ap2 mode whatever the hotspot's state: Enable Hotspot turns the client off just before its own start,
        // while the hotspot still reads off, and the next projection start needs the client too
        return on && !enable && callingUid != 0;
    }

    /**
     * A hotspot stop from the car's own Wi-Fi settings app while ap2 mode's projection hotspot (apMode 2) is up or
     * starting: ignored. Those Settings stop the hotspot by themselves when the client's page opens or its switch is
     * turned on, since only one could run; the projection hotspot is the projection apps' to stop. The owner's own
     * hotspot (apMode 1) still stops from there, as stock.
     */
    public static boolean ignoreSettingsStop(boolean on, String process, int apMode, int state) {
        if (!on || !WIFI_SETTINGS.equals(process) || apMode != 2) return false;
        return state == ENABLED || state == ENABLING;
    }

    /**
     * In ap2 mode, the car's Wi-Fi settings' client tab (string tab_menu_wifi_hotspot: the stock calls it "Wi-Fi
     * Hotspot", for joining a phone's hotspot) reads as what it is next to the car's own hotspot tab: "Wi-Fi
     * Client", in the languages here; null: the stock text stays (other languages)
     */
    public static String clientLabel(String language) {
        if (language == null) return null;
        if (language.equals("en")) return "Wi-Fi Client";
        if (language.equals("fr")) return "Client Wi-Fi";
        if (language.equals("es")) return "Cliente Wi-Fi";
        if (language.equals("ko")) return "Wi-Fi \ud074\ub77c\uc774\uc5b8\ud2b8";
        return null;
    }

    /** "12 13" for the log */
    public static String describe(int[][] s) {
        StringBuilder b = new StringBuilder();
        for (int[] x : s) b.append(b.length() == 0 ? "" : " ").append(x[0]);
        return b.toString();
    }

    /** the name an interface answers in Android Auto's process while ap2 mode is on (it takes the hotspot's
     *  address and MAC from the interface named wlan0): the second hotspot's (iface, as published) answers as wlan0,
     *  the car's client as wlan0-client; null: its own */
    public static String displayName(String real, boolean on, String iface) {
        if (!on || real == null) return null;
        if (real.equals(iface == null ? HomeWifi.AP2_IF : iface)) return "wlan0";
        if (real.equals("wlan0")) return "wlan0-client";
        return null;
    }
}
