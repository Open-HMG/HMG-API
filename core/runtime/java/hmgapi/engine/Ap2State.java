package hmgapi.engine;

import java.util.Map;

/**
 * The projection hotspot on wlan1 (the home Wi-Fi keeper's ap2 mode), as HMG-API's Wi-Fi hooks read it:
 * the keeper's public/ap2.json ({"mode", "boot", "state", "iface", "channel", "gen"}), what the projection
 * apps have been told of it (WIFI_AP_STATE_CHANGED: Teller), and the interface names
 * Android Auto's process sees while it's on. Plain Java, so the tests run it off-car (hmgapi.hook.Ap2 uses it).
 */
public final class Ap2State {
    private Ap2State() {}

    public static final int DISABLING = 10, DISABLED = 11, ENABLING = 12, ENABLED = 13, FAILED = 14;

    /** {on, state, gen, apMode}: on only in ap2 mode and for this boot (a file from before a restart is off); a state
     *  outside WifiManager's WIFI_AP_STATE_* reads as off; gen: the keeper's count of hotspot starts (null: none);
     *  apMode: WifiManager's, 1 the owner's own hotspot, 2 the projection AP (none or anything else: 2) */
    public static Object[] parse(String json, String boot) {
        Map<String, Object> m = Json.object(json);
        boolean on = "on".equals(m.get("mode")) && boot != null && boot.equals(m.get("boot"));
        Object s = m.get("state");
        int st = s instanceof Number ? ((Number) s).intValue() : DISABLED;
        if (st < DISABLING || st > FAILED) st = DISABLED;
        Object g = m.get("gen"), am = m.get("apmode");
        int mode = am instanceof Number && ((Number) am).intValue() == 1 ? 1 : 2;
        return new Object[] { on, on ? st : DISABLED, g instanceof Number ? String.valueOf(((Number) g).longValue()) : null, mode };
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
     * What the projection apps have been told, so every change of the hotspot on wlan1 is told once, whoever
     * made it: a start or stop they asked for (Ap2.request tells them of it itself, as it runs) or the
     * keeper's own (its file read; ignored while an asked one runs). Outside ap2 mode nothing is told
     * (Android's own Wi-Fi service speaks for its own hotspot then): it starts again from "off".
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
                told = DISABLED;
                gen = null;
                return NONE;
            }
            boolean restarted = g != null && gen != null && !g.equals(gen);
            int[][] s = steps(told, now, restarted);
            told = now;
            gen = g;
            return s;
        }

        public synchronized int told() { return told; }
    }

    /**
     * A hotspot start asked for while one is already up or starting: ignored, as the stock Wi-Fi service
     * ignores it (one hotspot at a time; the plain one and the projection AP don't take each other over).
     * A stop from either call stops whichever is up, as stock.
     */
    public static boolean ignoreStart(int state) { return state == ENABLED || state == ENABLING; }

    /** "12 13" for the log */
    public static String describe(int[][] s) {
        StringBuilder b = new StringBuilder();
        for (int[] x : s) b.append(b.length() == 0 ? "" : " ").append(x[0]);
        return b.toString();
    }

    /** the name an interface answers in Android Auto's process while ap2 mode is on (it takes the hotspot's
     *  address and MAC from the interface named wlan0); null: its own */
    public static String displayName(String real, boolean on) {
        if (!on || real == null) return null;
        if (real.equals("wlan1")) return "wlan0";
        if (real.equals("wlan0")) return "wlan0-client";
        return null;
    }
}
