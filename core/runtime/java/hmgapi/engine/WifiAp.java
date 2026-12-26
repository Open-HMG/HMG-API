package hmgapi.engine;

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

    static final int AP_DISABLED = 11, AP_ENABLED = 13, AP_FAILED = 14;
    static final int CLIENT_DISABLED = 1, CLIENT_ENABLED = 3;

    /** The boot keeper may start mode 2 only while both AP and client are idle. */
    static int ensureProjection(Class<?> type, Object wifi, Class<?> config) throws ReflectiveOperationException, InterruptedException {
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
        if (ap == AP_ENABLED) {
            System.out.println("already up");
            return 0;
        }
        if ((ap != AP_DISABLED && ap != AP_FAILED) || (Integer) clientState.invoke(wifi) != CLIENT_DISABLED
                || (Integer) apState.invoke(wifi) != ap) {
            System.out.println("Wi-Fi is changing mode");
            return 1;
        }
        start.invoke(wifi, null, true);
        for (int t = 0; t < 60 && (Integer) apState.invoke(wifi) != AP_ENABLED; t++) Thread.sleep(250);
        boolean up = (Integer) apState.invoke(wifi) == AP_ENABLED && (Integer) apMode.invoke(wifi) == 2;
        System.out.println(up ? "up in mode 2" : "didn't come on in mode 2");
        return up ? 0 : 1;
    }

    /**
     * A mod's projection attach (hmgapi.hook.Wifi.projectionAp, in the app's own process, on its
     * WifiManager): the AP in mode 2 now, as the Wireless mod's ensureHotspot() did before HMG-API
     * had the keeper. Unlike the boot keeper it switches a plain hotspot or the car's own client
     * over, because a phone is connecting right now. Only home Wi-Fi's client (parked; home is
     * wifi.json's state, "up" or "searching") keeps the radio: its keeper brings the AP back when
     * the car is on. Returns what happened; "not started: ..." when it left the radio alone.
     */
    public static String attachProjection(Object wm, Class<?> config, String home) throws ReflectiveOperationException {
        if ("up".equals(home) || "searching".equals(home)) {
            return "not started: home Wi-Fi has the radio while parked (it brings the AP back itself)";
        }
        Class<?> k = wm.getClass();
        boolean on = false;
        int mode = -1;
        try {
            on = (Boolean) k.getMethod("isWifiApEnabled").invoke(wm);
        } catch (NoSuchMethodException e) {
            // no such call on this build: treat as off
        }
        try {
            mode = (Integer) k.getMethod("getWifiApMode").invoke(wm);
        } catch (NoSuchMethodException e) {
            // vendor call missing: the mode is unknown
        }
        if (on && mode == 2) return "already up (mode 2)";
        Object conf = k.getMethod("getWifiApConfiguration").invoke(wm);
        Object r = k.getMethod("setWifiApEnabledForConnectivity", config, boolean.class).invoke(wm, conf, true);
        return "started in mode 2 (" + r + "; was on=" + on + " mode=" + mode + ")";
    }

    /**
     * projection-config <file>: the network wireless CarPlay and Android Auto give the phone, from
     * Android's own hotspot settings (getWifiApConfiguration): the projection name and key HKMC's
     * builds add to WifiConfiguration (the map's framework.WifiConfiguration.connectivitySsid /
     * connectivityPsk, by their names on this build), its band and channel, and Apple's element. Builds without them
     * give the hotspot's own name and key (the projection AP runs with those there). Written to
     * <file>, owner-only (0600), never printed: a second hotspot on wlan1 runs with it.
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
        String ie = str(c, "vendorSpecific");   // Apple's element for CarPlay, as hex (hostapd's apple_device_ie)
        return writeProjectionConfig(out, ssid, key, b24 ? "2.4" : "5", ch instanceof Integer ? (Integer) ch : 0, source, ie);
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
        return writeConfig(out, ssid, key, band, channel, source, ie, null);
    }

    static int writeConfig(java.io.File out, String ssid, String key, String band, int channel, String source, String ie, String sec) {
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
                + ", channel " + channel + ", from the " + source + " fields)");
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
     * AP, "1" the plain hotspot, "0" it wasn't on). start <mode>: on again in that mode.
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
        if (!(("restart".equals(v) || "stop".equals(v)) && args.length == 1) && !("start".equals(v) && args.length == 2) && !client && !ensure && !projection && !plain && !data) {
            System.out.println("usage: WifiAp restart | stop | start <1|2> | client on|off | ensure-projection | projection-config <file> | plain-config <file> | plain-key <file> | hotspot-data <file>");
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
        int state = (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi);
        int mode;
        if ("start".equals(v)) {
            mode = "2".equals(args[1]) ? 2 : 1;
        } else {
            try {
                mode = (Integer) i.getMethod("getWifiApMode").invoke(wifi) == 2 ? 2 : 1;
            } catch (NoSuchMethodException e) {
                mode = 1;
            }
        }
        Method set = mode == 2 ? i.getMethod("setWifiApEnabledForConnectivity", conf, boolean.class) : i.getMethod("setWifiApEnabled", conf, boolean.class);
        if ("stop".equals(v) || "restart".equals(v)) {
            if (state != AP_ENABLED && state != 12) {   // 12: enabling
                if ("stop".equals(v)) {
                    System.out.println("0");
                    System.exit(0);
                }
            } else {
                set.invoke(wifi, null, false);
                for (int t = 0; t < 40 && (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi) != 11; t++) Thread.sleep(250);   // 11: disabled
            }
            if ("stop".equals(v)) {
                System.out.println(mode);
                System.exit(0);
            }
        }
        set.invoke(wifi, null, true);
        for (int t = 0; t < 60 && (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi) != AP_ENABLED; t++) Thread.sleep(250);
        boolean up = (Integer) i.getMethod("getWifiApEnabledState").invoke(wifi) == AP_ENABLED;
        System.out.println((mode == 2 ? "projection AP" : "hotspot") + (up ? " on" : " didn't come on"));
        System.exit(up ? 0 : 1);
    }
}
