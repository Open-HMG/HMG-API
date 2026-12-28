package hmgapi.engine;

import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.lang.reflect.Method;

/**
 * The projection hotspot, through Android's own Wi-Fi service, as the projection apps start it:
 * app_process /system/bin hmgapi.engine.WifiAp restart | stop | start <mode> | client on|off | ensure-projection
 * | projection-config <file> | plain-config <file> | plain-key <file> | hotspot-data <file> (root;
 * CLASSPATH hmgapi-hook.jar). Home Wi-Fi's keeper turns the hotspot off and the car's own Wi-Fi
 * client on while the car is parked, and back when it's on: the stock path, the one this driver
 * handles well (a second interface next to the hotspot didn't hold up: US EV6, 2026-11-18).
 * The same mode as before: the projection AP (apMode 2) or the plain hotspot.
 * Through IWifiManager by reflection (hidden API on 4.4); no Context under app_process.
 */
public final class WifiAp {
    private WifiAp() {}

    static final int AP_DISABLING = 10, AP_DISABLED = 11, AP_ENABLED = 13, AP_FAILED = 14;
    static final int CLIENT_DISABLED = 1, CLIENT_ENABLED = 3;
    /** ensure-projection's exit when Android says the AP is on and there's no wlan0: the keeper looks again once there is */
    static final int NO_IFACE = 3;

    /**
     * What tells a projection AP that works from one Android only says is on: no hostapd runs, so
     * phones have no network to join (#386: seen when a USB Wi-Fi adapter is plugged in after boot).
     * Read the same way as root and in an app's process. What can't be read is null, never "no".
     */
    public static class Look {
        private static final String TRIED = "sys.hmgapi.ap.restarted";   // until a restart; root and the system user may set sys.*
        private static boolean triedHere;   // for a process that may not

        /** home Wi-Fi's state now (wifi.json), for a caller that isn't its keeper */
        public String home() {
            return null;
        }

        boolean iface() {
            return new File("/sys/class/net/" + HomeWifi.IFACE).exists();
        }

        Boolean serving() {
            return hostapd(new File("/proc"));
        }

        Boolean phone() {
            try {
                Engine.Run r = Engine.exec("/system/bin/ip", "neigh", "show", "dev", HomeWifi.IFACE);
                return r.code == 0 ? talking(r.text) : null;
            } catch (Exception e) {
                return null;
            }
        }

        void nap(long ms) throws InterruptedException {
            Thread.sleep(ms);
        }

        /** the AP was restarted for this, and hostapd hasn't been seen since */
        boolean tried() {
            return triedHere || "1".equals(prop());
        }

        void tried(boolean on) {
            if (on == tried()) return;
            triedHere = false;
            try {
                Class.forName("android.os.SystemProperties").getMethod("set", String.class, String.class).invoke(null, TRIED, on ? "1" : "0");
            } catch (Exception e) {
                // not allowed to: this process remembers it
            }
            if (on && !"1".equals(prop())) triedHere = true;
        }

        private static String prop() {
            try {
                return (String) Class.forName("android.os.SystemProperties").getMethod("get", String.class).invoke(null, TRIED);
            } catch (Exception e) {
                return "";
            }
        }
    }

    /**
     * Is hostapd running? From every process's command line. null when this process may not see it:
     * one that's still there can't be read, or netd, which starts hostapd and always runs, isn't seen.
     * It doesn't tell interfaces apart: a hostapd on another one than wlan0 counts too.
     */
    static Boolean hostapd(File proc) {
        String[] pids = proc.list();
        if (pids == null) return null;
        boolean netd = false, hidden = false;
        byte[] b = new byte[256];   // one for all of them: this runs in the CarPlay app at every attach
        for (String p : pids) {
            if (p.charAt(0) < '0' || p.charAt(0) > '9') continue;
            int z = 0;
            try {
                FileInputStream in = new FileInputStream(new File(proc, p + "/cmdline"));
                try {
                    int n = in.read(b);
                    while (z < n && b[z] != 0) z++;
                } finally {
                    in.close();
                }
            } catch (IOException e) {
                if (new File(proc, p).exists()) hidden = true;   // else it ended meanwhile
                continue;
            }
            String name = new String(b, 0, z);
            name = name.substring(name.lastIndexOf('/') + 1);
            if (name.startsWith("hostapd")) return true;
            if (name.equals("netd")) netd = true;
        }
        return netd && !hidden ? false : null;
    }

    /** ip neigh: a phone talking to the car right now (REACHABLE, or being checked). One that left goes STALE or FAILED. */
    static boolean talking(String neigh) {
        return neigh.contains("REACHABLE") || neigh.contains("DELAY") || neigh.contains("PROBE");
    }

    /**
     * Android says the projection AP is on: null to turn it off and on again, else what to add to
     * "already up". Only when hostapd is missing in three looks over two seconds (the AP may just be
     * starting) with no phone in use, and not again until hostapd has been seen: a restart that
     * didn't help isn't repeated.
     */
    static String leave(Look look) throws InterruptedException {
        for (int i = 0; ; i++) {
            if (!look.iface()) return ", but there's no wlan0";
            Boolean s = look.serving();
            if (s == null) return " (can't tell whether hostapd runs)";
            if (s) {
                look.tried(false);
                return "";
            }
            if (look.tried()) return ", but hostapd isn't running, and turning it off and on didn't help: left alone";
            Boolean p = look.phone();
            if (p == null || p) return ", but hostapd isn't running; left alone: " + (p == null ? "can't tell whether a phone is using it" : "a phone is using it");
            if (i == 2) return null;
            look.nap(1000);
        }
    }

    /** after that restart: is hostapd there now? */
    static String helped(Look look) throws InterruptedException {
        for (int t = 0; t < 20; t++) {
            if (Boolean.TRUE.equals(look.serving())) {
                look.tried(false);
                return "hostapd wasn't running: turned off and on, now it is";
            }
            look.nap(250);
        }
        return "hostapd wasn't running: turned off and on, and it still isn't";
    }

    static int ensureProjection(Class<?> type, Object wifi, Class<?> config) throws ReflectiveOperationException, InterruptedException {
        return ensureProjection(type, wifi, config, new Look());
    }

    /**
     * The boot keeper may start mode 2 only while both AP and client are idle. A projection AP
     * that's on without hostapd is turned off first, once (leave).
     */
    static int ensureProjection(Class<?> type, Object wifi, Class<?> config, Look look) throws ReflectiveOperationException, InterruptedException {
        Method apState = type.getMethod("getWifiApEnabledState");
        Method clientState = type.getMethod("getWifiEnabledState");
        Method apMode = type.getMethod("getWifiApMode");
        Method start = type.getMethod("setWifiApEnabledForConnectivity", config, boolean.class);
        int client = (Integer) clientState.invoke(wifi);
        if (client == CLIENT_ENABLED || (client == CLIENT_DISABLED && clientSavedOn(type, wifi))) {
            System.out.println("the car's own Wi-Fi client is on or set to restore, left alone");
            return 0;
        }
        int ap = (Integer) apState.invoke(wifi);
        boolean again = false;
        if (ap == AP_ENABLED) {
            // mode 1 is the owner's own hotspot: never touched
            boolean projection = (Integer) apMode.invoke(wifi) == 2;
            String left = projection ? leave(look) : "";
            if (left != null) {
                System.out.println("already up" + left);
                return projection && !look.iface() ? NO_IFACE : 0;
            }
            if ((Integer) apState.invoke(wifi) != AP_ENABLED || (Integer) apMode.invoke(wifi) != 2) {
                System.out.println("Wi-Fi is changing mode");
                return 1;
            }
            look.tried(true);
            again = true;
            start.invoke(wifi, null, false);
            for (int t = 0; t < 40 && (Integer) apState.invoke(wifi) != AP_DISABLED; t++) look.nap(250);
            ap = (Integer) apState.invoke(wifi);
        }
        if ((ap != AP_DISABLED && ap != AP_FAILED) || (Integer) clientState.invoke(wifi) != CLIENT_DISABLED
                || (Integer) apState.invoke(wifi) != ap) {
            if (again && ap != AP_ENABLED) look.tried(false);   // not started again: a later look may
            System.out.println("Wi-Fi is changing mode");
            return 1;
        }
        start.invoke(wifi, null, true);
        for (int t = 0; t < 60 && (Integer) apState.invoke(wifi) != AP_ENABLED; t++) Thread.sleep(250);
        boolean up = (Integer) apState.invoke(wifi) == AP_ENABLED && (Integer) apMode.invoke(wifi) == 2;
        String how = up && again ? " (" + helped(look) + ")" : "";
        boolean none = false;
        if (up && !look.iface()) {
            System.out.println("on in mode 2" + how + ", but there's no wlan0");
            return NO_IFACE;
        }
        // Android's word alone isn't enough (#386): without hostapd the next look turns it off and on
        for (int t = 0; up && !again && t < 20 && (none = Boolean.FALSE.equals(look.serving())); t++) look.nap(250);
        System.out.println(!up ? "didn't come on in mode 2" : none ? "on in mode 2, but hostapd isn't running" : "up in mode 2" + how);
        return up && !none ? 0 : 1;
    }

    /**
     * A mod's projection attach (hmgapi.hook.Wifi.projectionAp, in the app's own process, on its
     * WifiManager): the AP in mode 2 now, as the Wireless mod's ensureHotspot() did before HMG-API
     * had the keeper. Unlike the boot keeper it switches a plain hotspot or the car's own client
     * over, because a phone is connecting right now. Only home Wi-Fi's client (parked; home is
     * wifi.json's state, "up", "searching" or "failed": joined, a route or DNS step refused) keeps
     * the radio: its keeper brings the AP back when the car is on. A projection AP that's on without
     * hostapd is turned off and on, once (leave): that takes a few seconds, up to 25 when Android
     * doesn't answer, so not on the main thread. It's only started once it's really off:
     * isWifiApEnabled is false while it's still going off. Returns what happened; "not started: ..."
     * when it left the radio alone.
     */
    public static String attachProjection(Object wm, Class<?> config, Look look) throws ReflectiveOperationException, InterruptedException {
        if (homeHas(look)) return HOME_HAS;
        Class<?> k = wm.getClass();
        boolean on = apOn(k, wm), again = false;
        int mode = apMode(k, wm);
        Method set = k.getMethod("setWifiApEnabledForConnectivity", config, boolean.class);
        if (on && mode == 2) {
            String left = leave(look);
            if (left != null) return "already up (mode 2)" + left;
            if (homeHas(look)) return HOME_HAS;   // it may have taken the radio meanwhile
            on = apOn(k, wm);
            mode = apMode(k, wm);
            again = on && mode == 2;
        }
        Object conf = k.getMethod("getWifiApConfiguration").invoke(wm);
        if (again) {
            look.tried(true);
            set.invoke(wm, conf, false);
        }
        int st = apState(k, wm);
        for (int t = 0; t < 40 && (st == AP_DISABLING || again && !off(st)); t++) {
            look.nap(250);
            st = apState(k, wm);
            if (again && st == AP_ENABLED && apMode(k, wm) == 2 && Boolean.TRUE.equals(look.serving())) {   // the keeper, say, was quicker
                look.tried(false);
                return "already up (mode 2): hostapd wasn't running, now it is";
            }
        }
        if (homeHas(look)) return homeTook(look, again);   // it may have taken the radio meanwhile
        if (st == AP_DISABLING || again && !off(st)) {
            if (st != AP_ENABLED) look.tried(false);   // not started again yet: the next attach may
            return "not started: " + (again ? "hostapd wasn't running, and the AP " : "the AP ") + (st == AP_ENABLED ? "didn't go off" : "is still going off");
        }
        Object r = set.invoke(wm, conf, true);
        for (int t = 0; again && t < 20 && refused(r, k, wm); t++) {   // it was turned off for this: not given up at the first no
            look.nap(250);
            if (homeHas(look)) return homeTook(look, again);
            r = set.invoke(wm, conf, true);
        }
        String was = " (" + r + "; was on=" + on + " mode=" + mode;
        if (refused(r, k, wm)) {
            if (again) look.tried(false);
            return "not started: Android refused" + was + ")";
        }
        if (!again) return "started in mode 2" + was + ")";
        String helped = helped(look);
        if (off(apState(k, wm))) {
            look.tried(false);
            return "not started: hostapd wasn't running, and once turned off the AP didn't come back on" + was + ")";
        }
        return "started in mode 2" + was + "; " + helped + ")";
    }

    private static boolean off(int state) {
        return state == AP_DISABLED || state == AP_FAILED;
    }

    /** Android said no to starting the AP, and it isn't coming up either */
    private static boolean refused(Object r, Class<?> k, Object wm) throws ReflectiveOperationException {
        return Boolean.FALSE.equals(r) && off(apState(k, wm));
    }

    private static final String HOME_HAS = "not started: home Wi-Fi has the radio while parked (it brings the AP back itself)";

    /** home Wi-Fi took the radio during a restart: it never got to the start, so it doesn't count as tried */
    private static String homeTook(Look look, boolean again) {
        if (again) look.tried(false);
        return HOME_HAS;
    }

    private static boolean homeHas(Look look) {
        String home = look.home();
        return "up".equals(home) || "searching".equals(home) || "failed".equals(home);
    }

    private static boolean apOn(Class<?> k, Object wm) throws ReflectiveOperationException {
        try {
            return (Boolean) k.getMethod("isWifiApEnabled").invoke(wm);
        } catch (NoSuchMethodException e) {
            return false;   // no such call on this build: treat as off
        }
    }

    private static int apState(Class<?> k, Object wm) throws ReflectiveOperationException {
        try {
            return (Integer) k.getMethod("getWifiApState").invoke(wm);
        } catch (NoSuchMethodException e) {
            return apOn(k, wm) ? AP_ENABLED : AP_DISABLED;   // not on this build: all it tells is on or not
        }
    }

    private static int apMode(Class<?> k, Object wm) throws ReflectiveOperationException {
        try {
            return (Integer) k.getMethod("getWifiApMode").invoke(wm);
        } catch (NoSuchMethodException e) {
            return -1;   // vendor call missing: the mode is unknown
        }
    }

    /**
     * projection-config <file>: the network wireless CarPlay and Android Auto give the phone, from
     * Android's own hotspot settings (getWifiApConfiguration): the projection name and key HKMC's
     * builds add to WifiConfiguration (the map's framework.WifiConfiguration.connectivitySsid /
     * connectivityPsk, by their names on this build), its band and channel, and Apple's element. Builds without them
     * give the hotspot's own name and key (the projection AP runs with those there). Written to
     * <file>, owner-only (0600), never printed: a second hotspot (ap2 mode) runs with it.
     */
    static int projectionConfig(Class<?> type, Object wifi, java.io.File out) throws ReflectiveOperationException {
        Object c = type.getMethod("getWifiApConfiguration").invoke(wifi);
        if (c == null) {
            System.out.println("no hotspot settings in Android's Wi-Fi service");
            return 1;
        }
        CarMap m = null;
        try {
            m = CarMap.load("", new SystemCheck.Facts("", null), null);
        } catch (Throwable t) {
            // no map here: the fields go by their stock names
        }
        String ssid = str(c, fieldName(m, "framework.WifiConfiguration.connectivitySsid", "ConnectivitySSID"));
        String key = str(c, fieldName(m, "framework.WifiConfiguration.connectivityPsk", "ConnectivityPSK"));
        String source = "connectivity";
        if (ssid == null || ssid.length() == 0) {
            ssid = str(c, "SSID");
            key = str(c, "preSharedKey");
            source = "hotspot";
        }
        boolean b24 = Boolean.TRUE.equals(read(c, fieldName(m, "framework.WifiConfiguration.is24GhzBand", "is24GHzBand")));
        Object ch = read(c, b24 ? "channel24GHzBand" : "channel");
        String ie = ieData(str(c, "vendorSpecific"));   // Apple's element for CarPlay, as hex (hostapd's apple_device_ie)
        if (ie == null) ie = ieData(builtIe());   // none in the settings (tcc897x): the framework's own builder
        return writeProjectionConfig(out, ssid, key, b24 ? "2.4" : "5", ch instanceof Integer ? (Integer) ch : 0, source, ie,
                ie == null ? null : hostapdHasAppleIe(HOSTAPD) ? "hostapd" : "driver");
    }

    /** the car's hostapd (tests point it at a fixture) */
    static java.io.File HOSTAPD = new java.io.File("/system/bin/hostapd");

    /**
     * Apple's element when Android's hotspot settings have none. tcc897x builds' framework has its own builder for it
     * (WifiApConfigStore.setDefaultCarPlayIE: the name, model and maker, the Bluetooth address, the Wi-Fi MAC) that
     * the stock service never calls, so their settings keep it empty. It reads no state of the store, so it runs on a
     * bare instance. Hex, or null (no such builder, or it failed). Never printed: it carries the car's addresses.
     */
    static String builtIe() {
        try {
            Class<?> st = Class.forName("android.net.wifi.WifiApConfigStore");
            java.lang.reflect.Method m = st.getDeclaredMethod("setDefaultCarPlayIE");
            m.setAccessible(true);
            Object r = m.invoke(bare(st));
            return r instanceof String ? (String) r : null;
        } catch (Throwable t) {
            return null;
        }
    }

    /** an instance of c with no constructor of its own run (Dalvik's Unsafe; else as serialization makes one) */
    static Object bare(Class<?> c) throws Exception {
        try {
            Class<?> u = Class.forName("sun.misc.Unsafe");
            java.lang.reflect.Field f;
            try {
                f = u.getDeclaredField("THE_ONE");
            } catch (NoSuchFieldException x) {
                f = u.getDeclaredField("theUnsafe");
            }
            f.setAccessible(true);
            return u.getMethod("allocateInstance", Class.class).invoke(f.get(null), c);
        } catch (ReflectiveOperationException x) {
            java.lang.reflect.Method id = java.io.ObjectStreamClass.class.getDeclaredMethod("getConstructorId", Class.class);
            id.setAccessible(true);
            Object oid = id.invoke(null, Object.class);
            java.lang.reflect.Method make = java.io.ObjectStreamClass.class.getDeclaredMethod("newInstance", Class.class, id.getReturnType());
            make.setAccessible(true);
            return make.invoke(null, c, oid);
        }
    }

    /**
     * The element's data as the driver takes it (after Apple's OUI 00a040, which the car's hostapd and the driver
     * command add themselves), lower case: a whole element (dd, length, OUI, data) or one with the OUI in front is
     * cut down to the data. Null when it isn't hex or doesn't fit one element (255 bytes, the OUI included).
     */
    static String ieData(String hex) {
        if (hex == null) return null;
        String h = hex.trim().toLowerCase(java.util.Locale.US);
        if (!h.matches("([0-9a-f]{2})+")) return null;
        if (h.startsWith("dd") && h.length() >= 10 && Integer.parseInt(h.substring(2, 4), 16) * 2 == h.length() - 4
                && h.startsWith("00a040", 4)) h = h.substring(10);
        else if (h.startsWith("00a040")) h = h.substring(6);
        return h.length() >= 2 && h.length() <= 2 * (255 - 3) ? h : null;
    }

    /** whether this hostapd takes Apple's element in its config (apple_device_ie: the tcc803x builds'); else the
     *  keeper adds it through the driver (hmgapid wifi ie add) */
    static boolean hostapdHasAppleIe(java.io.File hostapd) {
        byte[] want = "apple_device_ie".getBytes();
        try (java.io.InputStream in = new java.io.BufferedInputStream(new java.io.FileInputStream(hostapd))) {
            int at = 0, b;
            while ((b = in.read()) >= 0) {
                if (b == want[at]) { if (++at == want.length) return true; }
                else at = b == want[0] ? 1 : 0;
            }
        } catch (java.io.IOException x) {
            return true;   // can't tell: as the stock config does (a tcc897x one fails to start and is said so)
        }
        return false;
    }

    /**
     * plain-config <file>: the owner's own hotspot (Settings, Enable Hotspot: setWifiApEnabled, apMode 1),
     * as the stock service starts it: the hotspot's own name and key (SSID, preSharedKey, never the
     * connectivity ones), its security as the stock one picks it (getAuthType: 4 wpa2, 1 wpa, else open),
     * and its channel (channel24GHzBand when is24GHzBand, else channel). No Apple element (only the
     * projection AP carries it). The same file shape as projection-config, plus security=.
     */
    static int plainConfig(Class<?> type, Object wifi, java.io.File out) throws ReflectiveOperationException {
        Object c = type.getMethod("getWifiApConfiguration").invoke(wifi);
        if (c == null) {
            System.out.println("no hotspot settings in Android's Wi-Fi service");
            return 1;
        }
        CarMap m = null;
        try {
            m = CarMap.load("", new SystemCheck.Facts("", null), null);
        } catch (Throwable t) {
            // no map here: the fields go by their stock names
        }
        int auth = 0;
        try {
            Object a = c.getClass().getMethod("getAuthType").invoke(c);
            if (a instanceof Integer) auth = (Integer) a;
        } catch (NoSuchMethodException e) {
            auth = 4;   // no such method: WPA2, the only one the stock Settings offers
        }
        String sec = auth == 4 ? "wpa2" : auth == 1 ? "wpa" : "open";
        boolean b24 = Boolean.TRUE.equals(read(c, fieldName(m, "framework.WifiConfiguration.is24GhzBand", "is24GHzBand")));
        Object ch = read(c, b24 ? "channel24GHzBand" : "channel");
        String key = str(c, "preSharedKey");
        if (key == null || "open".equals(sec)) key = "";   // none set: the keeper's own key (or open, if chosen)
        return writeConfig(out, str(c, "SSID"), key, b24 ? "2.4" : "5", ch instanceof Integer ? (Integer) ch : 0, "hotspot", null, sec);
    }

    static final String KEY_CHARS = "abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789";   // no 0/O, 1/l/I

    /**
     * plain-key <file>: the WPA2 key for the owner's own hotspot when its settings have none (open, or no
     * key) and the owner hasn't chosen an open one (hmgapid allow hotspot_open): made once, 16 characters
     * from SecureRandom, kept in <file> owner-only (0600), and kept after a restart. Prints "made" or
     * "kept", never the key (hmgapid ap2 status and hotspot-key show it to the owner).
     */
    static int plainKey(java.io.File out) {
        try {
            if (out.isFile()) {
                String k = readSmall(out).trim();   // java.io only: Android 4.4 has no java.nio.file
                if (k.matches("[\\x21-\\x7e]{8,63}")) {
                    System.out.println("kept");
                    return 0;
                }
            }
            java.security.SecureRandom r = new java.security.SecureRandom();
            StringBuilder b = new StringBuilder();
            for (int i = 0; i < 16; i++) b.append(KEY_CHARS.charAt(r.nextInt(KEY_CHARS.length())));
            java.io.File tmp = new java.io.File(out.getPath() + ".tmp");
            tmp.delete();
            if (!tmp.createNewFile()) throw new java.io.IOException("can't create " + tmp);
            tmp.setReadable(false, false); tmp.setWritable(false, false); tmp.setExecutable(false, false);
            tmp.setReadable(true, true); tmp.setWritable(true, true);
            java.io.FileOutputStream o = new java.io.FileOutputStream(tmp);
            try {
                o.write((b + "\n").getBytes("UTF-8"));
            } finally {
                o.close();
            }
            if (!tmp.renameTo(out)) throw new java.io.IOException("can't move it to " + out);
            System.out.println("made");
            return 0;
        } catch (java.io.IOException x) {
            System.out.println("no key made: " + x.getMessage());
            return 1;
        }
    }

    /**
     * hotspot-data <file>: the car's hotspot data connection, asked for as the stock tethering asks for it
     * (ConnectivityService startUsingNetworkFeature(TYPE_MOBILE, "enableHIPRI1"), network type 15), held
     * while this process runs (by its Binder: when it ends, the stock service lets the connection go) and
     * asked again every 40 s as the stock tethering does. <file> says "state=waiting", then
     * "state=up", "iface=<name>" and "dns=<a> <b>", or "state=failed" / "state=lost" (then it ends).
     */
    static int hotspotData(java.io.File out) throws Exception {
        Object b = Class.forName("android.os.ServiceManager").getMethod("getService", String.class).invoke(null, "connectivity");
        if (b == null) {
            dataState(out, "state=failed\nwhy=no connectivity service\n");
            return 1;
        }
        Class<?> ib = Class.forName("android.os.IBinder");
        Class<?> i = Class.forName("android.net.IConnectivityManager");
        Object cm = Class.forName("android.net.IConnectivityManager$Stub").getMethod("asInterface", ib).invoke(null, b);
        Object holder = Class.forName("android.os.Binder").newInstance();
        Method start = i.getMethod("startUsingNetworkFeature", int.class, String.class, ib);
        dataState(out, "state=waiting\n");
        int r = (Integer) start.invoke(cm, 0, "enableHIPRI1", holder);
        if (r != 0 && r != 1) {   // PhoneConstants APN_ALREADY_ACTIVE 0, APN_REQUEST_STARTED 1
            dataState(out, "state=failed\nwhy=the car refused the hotspot connection (" + r + ")\n");
            return 1;
        }
        String up = null;
        for (int t = 0; t < 120 && up == null; t++) {   // a minute
            up = upIface(i, cm);
            if (up == null) Thread.sleep(500);
        }
        if (up == null) {
            dataState(out, "state=failed\nwhy=the hotspot connection didn't come up in a minute\n");
            return 1;
        }
        while (true) {
            dataState(out, "state=up\niface=" + up + "\ndns=" + dns(i, cm) + "\n");
            Thread.sleep(40000);
            start.invoke(cm, 0, "enableHIPRI1", holder);
            String now = upIface(i, cm);
            if (now == null) {
                dataState(out, "state=lost\nwhy=the hotspot connection went down\n");
                return 1;
            }
            up = now;
        }
    }

    static final int TYPE_MOBILE_HIPRI_1 = 15;

    private static String upIface(Class<?> i, Object cm) throws Exception {
        Object ni = i.getMethod("getNetworkInfo", int.class).invoke(cm, TYPE_MOBILE_HIPRI_1);
        if (ni == null || !Boolean.TRUE.equals(ni.getClass().getMethod("isConnected").invoke(ni))) return null;
        Object lp = i.getMethod("getLinkProperties", int.class).invoke(cm, TYPE_MOBILE_HIPRI_1);
        Object n = lp == null ? null : lp.getClass().getMethod("getInterfaceName").invoke(lp);
        return n instanceof String && ((String) n).matches("[a-z][a-z0-9_]{0,14}") ? (String) n : null;
    }

    private static String dns(Class<?> i, Object cm) throws Exception {
        Object lp = i.getMethod("getLinkProperties", int.class).invoke(cm, TYPE_MOBILE_HIPRI_1);
        StringBuilder b = new StringBuilder();
        if (lp != null) {
            for (Object a : (java.util.Collection<?>) lp.getClass().getMethod("getDnses").invoke(lp)) {
                if (a instanceof java.net.Inet4Address) b.append(b.length() == 0 ? "" : " ").append(((java.net.InetAddress) a).getHostAddress());
            }
        }
        return b.toString();
    }

    /** a small file's text (up to 4 KiB), java.io only */
    static String readSmall(java.io.File f) throws java.io.IOException {
        java.io.FileInputStream in = new java.io.FileInputStream(f);
        try {
            byte[] b = new byte[4096];
            int n = 0, r;
            while (n < b.length && (r = in.read(b, n, b.length - n)) > 0) n += r;
            return new String(b, 0, n, "UTF-8");
        } finally {
            in.close();
        }
    }

    private static void dataState(java.io.File out, String text) throws java.io.IOException {
        java.io.File tmp = new java.io.File(out.getPath() + ".tmp");
        java.io.FileOutputStream o = new java.io.FileOutputStream(tmp);
        try {
            o.write(text.getBytes("UTF-8"));
        } finally {
            o.close();
        }
        if (!tmp.renameTo(out)) throw new java.io.IOException("can't write " + out);
        System.out.println(text.replace('\n', ' ').trim());
    }

    /** the projection network as name=value lines, 0600 from the start; refused when a value can't be one line */
    static int writeProjectionConfig(java.io.File out, String ssid, String key, String band, int channel, String source, String ie) {
        return writeConfig(out, ssid, key, band, channel, source, ie, null, null);
    }

    /** ieVia: how Apple's element goes on the air, "hostapd" (its apple_device_ie) or "driver" (hmgapid wifi ie add) */
    static int writeProjectionConfig(java.io.File out, String ssid, String key, String band, int channel, String source, String ie, String ieVia) {
        return writeConfig(out, ssid, key, band, channel, source, ie, null, ieVia);
    }

    static int writeConfig(java.io.File out, String ssid, String key, String band, int channel, String source, String ie, String sec) {
        return writeConfig(out, ssid, key, band, channel, source, ie, sec, null);
    }

    static int writeConfig(java.io.File out, String ssid, String key, String band, int channel, String source, String ie, String sec, String ieVia) {
        boolean open = "open".equals(sec);
        // the owner's own hotspot may have no key (open, or none set): the keeper then uses the key it makes
        if (ssid == null || ssid.length() == 0 || ssid.length() > 32 || oneLine(ssid) || key == null || oneLine(key)
                || (!open && sec != null && key.length() > 0 && (key.length() < 8 || key.length() > 63))) {
            System.out.println("no usable " + (sec != null ? "hotspot" : "projection network") + " in Android's hotspot settings (" + source + " fields)");
            return 1;
        }
        java.io.File tmp = new java.io.File(out.getPath() + ".tmp");
        try {
            tmp.delete();
            if (!tmp.createNewFile()) throw new java.io.IOException("can't create " + tmp);
            tmp.setReadable(false, false); tmp.setWritable(false, false); tmp.setExecutable(false, false);
            tmp.setReadable(true, true); tmp.setWritable(true, true);
            java.io.FileOutputStream o = new java.io.FileOutputStream(tmp);
            try {
                o.write(("ssid=" + ssid + "\nkey=" + key + "\nband=" + band + "\nchannel=" + channel + "\nsource=" + source + "\n"
                        + (ie != null && ie.matches("[0-9a-fA-F]{2,510}") ? "ie=" + ie + "\n" : "")
                        + (ie != null && ("hostapd".equals(ieVia) || "driver".equals(ieVia)) ? "ie_via=" + ieVia + "\n" : "")
                        + (sec != null ? "security=" + sec + "\n" : "")).getBytes("UTF-8"));
            } finally {
                o.close();
            }
            if (!tmp.renameTo(out)) throw new java.io.IOException("can't move it to " + out);
        } catch (java.io.IOException x) {
            tmp.delete();
            System.out.println("projection network not written: " + x.getMessage());
            return 1;
        }
        System.out.println("written: " + out + " (name " + ssid.length() + " characters, key " + key.length() + " characters, band " + band
                + ", channel " + channel + ", from the " + source + " fields" + (ie != null ? ", Apple's element " + ie.length() / 2 + " bytes"
                + ("driver".equals(ieVia) ? " through the driver" : "") : "") + ")");
        return 0;
    }

    private static boolean oneLine(String v) { return v.indexOf('\n') >= 0 || v.indexOf('\r') >= 0 || v.indexOf('\0') >= 0; }

    /** a point's field name on this build (the map), else the stock name */
    static String fieldName(CarMap m, String id, String fallback) {
        try {
            if (m != null) {
                java.util.Map<String, Object> e = m.points.get(PointIds.canonical(id));
                if (e == null) e = m.points.get(id);
                if (e != null && e.get("field") != null) return String.valueOf(e.get("field"));
            }
        } catch (Throwable t) {
            // a map in an unexpected shape: the stock name
        }
        return fallback;
    }

    private static Object read(Object o, String name) {
        for (Class<?> k = o.getClass(); k != null; k = k.getSuperclass()) {
            try {
                java.lang.reflect.Field f = k.getDeclaredField(name);
                f.setAccessible(true);
                return f.get(o);
            } catch (NoSuchFieldException e) {
                // try the superclass
            } catch (IllegalAccessException e) {
                return null;
            }
        }
        return null;
    }

    private static String str(Object o, String name) {
        Object v = read(o, name);
        return v instanceof String ? (String) v : null;
    }

    private static boolean clientSavedOn(Class<?> type, Object wifi) throws ReflectiveOperationException {
        try {
            return Boolean.TRUE.equals(type.getMethod("getPersistedWifiEnabled").invoke(wifi));
        } catch (NoSuchMethodException e) {
            // This vendor API is absent on some builds. The current state still guards the radio.
            return false;
        }
    }

    /**
     * crc <wpa_supplicant.conf>: the checksum the car's own Wi-Fi library checks before it starts
     * the client. The stock libhardware_legacy (Ioniq 5 US 260507, and other Gen5W builds) keeps
     * wpa_supplicant_crc32.conf next to the networks file: the file's CRC-32, 8 upper-case hex
     * digits, no newline. If it doesn't match (any edit not made through Android's Wi-Fi settings),
     * the library logs "Wi-Fi will not be enabled" and the client never starts. Written only when
     * it differs, owned as the library makes it (system:wifi 660); a chown or chmod that fails is an
     * error and leaves the old file as it was. Prints the checksum.
     */
    static int crc(java.io.File conf) throws Exception {
        if (!conf.isFile()) {
            System.out.println("no " + conf);
            return 1;
        }
        java.util.zip.CRC32 c = new java.util.zip.CRC32();
        c.update(Engine.readAll(new java.io.FileInputStream(conf)));
        String want = String.format("%08X", c.getValue());
        java.io.File f = new java.io.File(conf.getParentFile(), "wpa_supplicant_crc32.conf");
        String have = f.isFile() ? Engine.read(f).trim() : null;
        if (!want.equals(have)) {
            java.io.File t = new java.io.File(f.getPath() + ".hmgapi");
            java.io.FileOutputStream o = new java.io.FileOutputStream(t);
            try {
                o.write(want.getBytes("US-ASCII"));
            } finally {
                o.close();
            }
            try {
                run("chown", "system:wifi", t.getPath());
                run("chmod", "660", t.getPath());
                if (!t.renameTo(f)) throw new java.io.IOException("can't write " + f);
            } finally {
                t.delete();   // gone already once renamed
            }
        }
        System.out.println(want);
        return 0;
    }

    /** a tool the checksum file needs (chown, chmod): its failure, with what it said, is an IOException */
    private static void run(String... cmd) throws Exception {
        Process p = Engine.child(new ProcessBuilder(cmd).redirectErrorStream(true)).start();
        String said = new String(Engine.readAll(p.getInputStream()), "UTF-8").trim();
        int rc = p.waitFor();
        if (rc == 0) return;
        StringBuilder b = new StringBuilder();
        for (String c : cmd) b.append(b.length() == 0 ? "" : " ").append(c);
        throw new java.io.IOException(b + ": exit " + rc + (said.length() == 0 ? "" : " (" + said + ")"));
    }

    /**
     * restart: off and on again, the same mode. stop: off, printing the mode it had ("2" the projection
     * AP, "1" the plain hotspot, "0" it wasn't on). start <mode>: on again in that mode. retry <mode>: a
     * hotspot a failed start still owes, in one call: left alone when it's on (exit 3), else started.
     */
    public static void main(String[] args) throws Exception {
        String v = args.length > 0 ? args[0] : "";
        if ("crc".equals(v) && args.length == 2) {
            int rc;
            try {
                rc = crc(new java.io.File(args[1]));
            } catch (Exception x) {   // one line for the keeper's log, not a stack trace
                System.out.println("checksum not written: " + x.getMessage());
                rc = 1;
            }
            System.exit(rc);
        }
        boolean client = "client".equals(v) && args.length == 2 && ("on".equals(args[1]) || "off".equals(args[1]));
        boolean ensure = "ensure-projection".equals(v) && args.length == 1;
        boolean projection = "projection-config".equals(v) && args.length == 2;
        boolean plain = "plain-config".equals(v) && args.length == 2;
        if ("plain-key".equals(v) && args.length == 2) System.exit(plainKey(new java.io.File(args[1])));
        boolean data = "hotspot-data".equals(v) && args.length == 2;
        if (!(("restart".equals(v) || "stop".equals(v)) && args.length == 1) && !(("start".equals(v) || "retry".equals(v)) && args.length == 2) && !client && !ensure && !projection && !plain && !data) {
            System.out.println("usage: WifiAp restart | stop | start <1|2> | retry <1|2> | client on|off | ensure-projection | projection-config <file> | plain-config <file> | plain-key <file> | hotspot-data <file>");
            System.exit(2);
        }
        if (data) System.exit(hotspotData(new java.io.File(args[1])));
        Object b = Class.forName("android.os.ServiceManager").getMethod("getService", String.class).invoke(null, "wifi");
        if (b == null) {
            System.out.println("no Wi-Fi service");
            System.exit(1);
        }
        Class<?> i = Class.forName("android.net.wifi.IWifiManager");
        Object wifi = Class.forName("android.net.wifi.IWifiManager$Stub").getMethod("asInterface", Class.forName("android.os.IBinder")).invoke(null, b);
        Class<?> conf = Class.forName("android.net.wifi.WifiConfiguration");
        if (ensure) System.exit(ensureProjection(i, wifi, conf));
        if (projection) System.exit(projectionConfig(i, wifi, new java.io.File(args[1])));
        if (plain) System.exit(plainConfig(i, wifi, new java.io.File(args[1])));
        if (client) {   // the stock Wi-Fi client (home Wi-Fi while parked); the hotspot must be off first
            boolean on = "on".equals(args[1]);
            i.getMethod("setWifiEnabled", boolean.class).invoke(wifi, on);
            for (int t = 0; t < 60; t++) {   // WIFI_STATE_ENABLED 3, DISABLED 1
                int st = (Integer) i.getMethod("getWifiEnabledState").invoke(wifi);
                if (st == (on ? 3 : 1)) break;
                Thread.sleep(250);
            }
            int st = (Integer) i.getMethod("getWifiEnabledState").invoke(wifi);
            System.out.println("client " + (st == 3 ? "on" : st == 1 ? "off" : "state " + st));
            System.exit(st == (on ? 3 : 1) ? 0 : 1);
        }
        System.exit(apSwitch(v, "start".equals(v) || "retry".equals(v) ? ("2".equals(args[1]) ? 2 : 1) : 0, i, wifi, conf, 250));
    }

    /**
     * stop, restart, start and retry, on Android's Wi-Fi service (i its interface, wifi the service, conf
     * WifiConfiguration; pause the poll step in ms). Every stop asks Android to stop, even when the hotspot
     * reads off: after a failed start its Wi-Fi controller can stay in its "hotspot on" state with nothing
     * behind it, which keeps the client from starting, and only a stop gets it out (a stop with the
     * hotspot off changes nothing else). retry: a working hotspot, in either mode, is left as it is (3);
     * one stuck starting is stopped and started again; otherwise it's started.
     */
    static int apSwitch(String v, int want, Class<?> i, Object wifi, Class<?> conf, long pause) throws Exception {
        int state = (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi);
        int mode = want;
        if (mode == 0) {
            try {
                mode = (Integer) i.getMethod("getWifiApMode").invoke(wifi) == 2 ? 2 : 1;
            } catch (NoSuchMethodException e) {
                mode = 1;
            }
        }
        if ("retry".equals(v) && state == AP_ENABLED) {
            System.out.println("already on");
            return 3;
        }
        Method set = mode == 2 ? i.getMethod("setWifiApEnabledForConnectivity", conf, boolean.class) : i.getMethod("setWifiApEnabled", conf, boolean.class);
        if (!"start".equals(v)) {
            boolean was = state == AP_ENABLED || state == 12;   // 12: enabling
            set.invoke(wifi, null, false);
            if (was) for (int t = 0; t < 40 && (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi) != AP_DISABLED; t++) Thread.sleep(pause);
            if ("stop".equals(v)) {
                System.out.println(was ? mode : 0);
                return 0;
            }
        }
        set.invoke(wifi, null, true);
        for (int t = 0; t < 60 && (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi) != AP_ENABLED; t++) Thread.sleep(pause);
        boolean up = (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi) == AP_ENABLED;
        System.out.println((mode == 2 ? "projection AP" : "hotspot") + (up ? " on" : " didn't come on"));
        return up ? 0 : 1;
    }
}
