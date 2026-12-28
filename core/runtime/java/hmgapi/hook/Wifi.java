package hmgapi.hook;

import android.content.Context;
import android.net.wifi.WifiConfiguration;

import java.io.File;
import java.io.FileInputStream;

import hmgapi.engine.WifiAp;

/**
 * HMG-API's Wi-Fi for mods, in the mod's own app process.
 *
 * The projection AP (apMode 2) comes up from boot through HMG-API's Wi-Fi keeper for a mod
 * that asks ("wifi": {"projection": true}). The keeper starts it once each boot (and again after
 * a QuickBoot suspend) and then leaves it to the car. A mod that is attaching a phone right now
 * (CarPlay's Bluetooth bridge, say) calls projectionAp() first, so the AP is there even when the
 * car turned it off since: HMG-API starts it the way the stock projection apps do
 * (WifiManager.setWifiApEnabledForConnectivity), unless home Wi-Fi has the radio while parked.
 */
public final class Wifi {
    private Wifi() {}

    static final File HOME = new File("/data/hmgapi/public/wifi.json");
    static final long HOME_FRESH_MS = 60_000;   // the keeper rewrites it on a change, else every 20 s

    /**
     * The projection AP up for a phone attaching now. True when it's up or was started, false
     * when HMG-API left the radio alone (home Wi-Fi parked), Android refused or it didn't come on. Logs what it did.
     * Not on the main thread: an AP Android says is on but that nothing runs (no hostapd) is turned
     * off and on, once, which takes a few seconds, up to 25 when Android doesn't answer.
     */
    public static boolean projectionAp(Context c, String who) {
        if (c == null) return false;
        try {
            Object wm = c.getSystemService(Context.WIFI_SERVICE);
            if (wm == null) return false;
            String r = WifiAp.attachProjection(wm, WifiConfiguration.class, new WifiAp.Look() {
                @Override
                public String home() {
                    return homeState();
                }
            });
            Bridge.log(4, "[" + who + "] projection AP: " + r);
            return !r.startsWith("not started");
        } catch (Throwable t) {
            Bridge.log(6, "[" + who + "] projection AP: " + Bridge.trace(t));
            return false;
        }
    }

    /**
     * The owner asked for wireless CarPlay or Android Auto (tapped Reconnect): take the radio back
     * from home Wi-Fi and keep it for projection, for up to 30 minutes with the car off. Call it each
     * time the owner asks, before projectionAp(), also when home Wi-Fi doesn't have the radio: with the
     * car just off it would take it a few seconds later, while the phone is still connecting. Only for
     * something the owner did: home Wi-Fi is how HMG-API gets online. Returns
     *   "switching"  home Wi-Fi is letting go: call projectionAp() until it returns true (it doesn't
     *                while home Wi-Fi has the radio), some seconds, up to about 40; up to about a
     *                minute when home Wi-Fi was only just taking the radio. Also while the hotspot
     *                is on its way back by itself (the car just switched on)
     *   "held"       home Wi-Fi didn't have the radio, and won't take it: projectionAp(), then attach
     *   "busy"       HMG-API is downloading over home Wi-Fi, or checking for updates and may fetch
     *                them: ask the owner, then again with anyway
     *   "no: ..."    nothing changed: home Wi-Fi is off, the car's screen is off, or an hmgapid from
     *                before this call (it runs until the restart after an update). Carry on with
     *                projectionAp(), which says whether the AP can be up
     * Blocks for up to 10 s: not on the main thread.
     */
    public static String takeForProjection(String who, boolean anyway) {
        String r;
        try {
            Daemon.Result d = anyway ? Daemon.call(10000, "wifi", "projection", "anyway") : Daemon.call(10000, "wifi", "projection");
            String t = d.text.trim();
            r = d.code == 3 ? "busy" : d.code != 0 ? "no: " + t : t.startsWith("switching") ? "switching" : "held";
        } catch (Throwable t) {
            r = "no: " + t;
        }
        Bridge.log(4, "[" + who + "] the radio for projection: " + r);
        return r;
    }

    /** Home Wi-Fi's state from its keeper, or null when it's missing or stale. In ap2 mode ("beside": true, the
     *  projection hotspot on its own interface next to it) "beside": home Wi-Fi doesn't hold the radio then. */
    static String homeState() {
        try {
            if (!HOME.isFile() || System.currentTimeMillis() - HOME.lastModified() > HOME_FRESH_MS) return null;
            byte[] b = new byte[(int) Math.min(HOME.length(), 512)];
            int n;
            try (FileInputStream in = new FileInputStream(HOME)) {
                n = in.read(b);
            }
            String s = n > 0 ? new String(b, 0, n, "UTF-8") : "";
            if (s.contains("\"beside\": true")) return "beside";
            int i = s.indexOf("\"state\"");
            if (i < 0) return null;
            int a = s.indexOf('"', s.indexOf(':', i) + 1), z = a < 0 ? -1 : s.indexOf('"', a + 1);
            return z > a ? s.substring(a + 1, z) : null;
        } catch (Throwable t) {
            return null;
        }
    }
}
