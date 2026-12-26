package hmgapi.engine;

import java.util.Map;

/**
 * The projection hotspot on wlan1 (the home Wi-Fi keeper's ap2 mode), as HMG-API's Wi-Fi hooks read it:
 * the keeper's public/ap2.json ({"mode", "boot", "state", "iface", "channel"}), and the interface names
 * Android Auto's process sees while it's on. Plain Java, so the tests run it off-car (hmgapi.hook.Ap2 uses it).
 */
public final class Ap2State {
    private Ap2State() {}

    public static final int DISABLING = 10, DISABLED = 11, ENABLING = 12, ENABLED = 13, FAILED = 14;

    /** {on, state}: on only in ap2 mode and for this boot (a file from before a restart is off); a state
     *  outside WifiManager's WIFI_AP_STATE_* reads as off */
    public static Object[] parse(String json, String boot) {
        Map<String, Object> m = Json.object(json);
        boolean on = "on".equals(m.get("mode")) && boot != null && boot.equals(m.get("boot"));
        Object s = m.get("state");
        int st = s instanceof Number ? ((Number) s).intValue() : DISABLED;
        if (st < DISABLING || st > FAILED) st = DISABLED;
        return new Object[] { on, on ? st : DISABLED };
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
