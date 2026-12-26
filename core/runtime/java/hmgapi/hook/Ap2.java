package hmgapi.hook;

import android.content.Context;
import android.content.Intent;

import java.io.File;

/**
 * The projection hotspot on wlan1 (the home Wi-Fi keeper's ap2 mode, hmgapid allow wifi_ap2): while it's on
 * for this boot, the projection apps' start and stop of the access point for wireless CarPlay and Android
 * Auto (apMode 2) become the keeper's ap2 up and down (hmgapid ap2, which system_server may run), and what
 * they read back (getWifiApEnabledState, getWifiApMode, the WIFI_AP_STATE_CHANGED broadcast) is ap2's own
 * state: never "on" without the hotspot, "failed" when it didn't come up. Android Auto takes the hotspot's
 * address and MAC from the interface named wlan0, so in its process wlan1 answers to that name (and the
 * car's own client, the real wlan0, to wlan0-client). Outside ap2 mode nothing changes: the stock hotspot.
 */
final class Ap2 {
    private Ap2() {}

    static final File PUB = new File("/data/hmgapi/public/ap2.json");
    static final File BOOT = new File("/proc/sys/kernel/random/boot_id");
    static final String START = "framework.WifiService.setWifiApEnabledForConnectivity";
    static final String SET = "framework.WifiService.setWifiApEnabled";
    static final String STATE = "framework.WifiService.getWifiApEnabledState";
    static final String MODE = "framework.WifiService.getWifiApMode";
    static final String APMODE = "framework.WifiConfiguration.apMode";
    static final String NAME = "framework.NetworkInterface.getDisplayName";
    static final String ACTION = "android.net.wifi.WIFI_AP_STATE_CHANGED";
    static final int DISABLING = 10, DISABLED = 11, ENABLING = 12, ENABLED = 13, FAILED = 14;

    /** this process's own state while a start or stop it asked for runs; -1: the keeper's file says */
    static volatile int pending = -1;
    private static long readAt;
    private static Object[] cached;   // {on, state}
    private static String bootId;

    /** {on (ap2 mode for this boot), state} from the keeper's file; read at most once a second */
    static synchronized Object[] keeper() {
        long t = android.os.SystemClock.elapsedRealtime();
        if (cached != null && t - readAt < 1000) return cached;
        readAt = t;
        Object[] r = { Boolean.FALSE, DISABLED };
        try {
            if (bootId == null) bootId = Mods.read(BOOT).trim();
            if (PUB.isFile()) r = parse(Mods.read(PUB), bootId);
        } catch (Throwable x) {
            HmgApi.e("ap2 state", x);
        }
        return cached = r;
    }

    static Object[] parse(String json, String boot) { return hmgapi.engine.Ap2State.parse(json, boot); }

    static boolean on() { return (Boolean) keeper()[0]; }

    static int state() {
        int p = pending;
        return p >= 0 ? p : (Integer) keeper()[1];
    }

    static void announce(Context c, int now, int before) throws Exception {
        if (c == null) return;
        Intent i = new Intent(ACTION);
        i.addFlags(0x04000000);   // Intent.FLAG_RECEIVER_REGISTERED_ONLY_BEFORE_BOOT, as Android's own
        i.putExtra("wifi_state", now);
        i.putExtra("previous_wifi_state", before);
        // UserHandle.ALL is hidden from the SDK: by reflection, as system_server's own code reaches it
        c.sendStickyBroadcastAsUser(i, (android.os.UserHandle) android.os.UserHandle.class.getField("ALL").get(null));
    }

    static Context context(Object wifiService) {
        for (Class<?> k = wifiService.getClass(); k != null; k = k.getSuperclass()) {
            for (java.lang.reflect.Field f : k.getDeclaredFields()) {
                if (Context.class.isAssignableFrom(f.getType()) && !java.lang.reflect.Modifier.isStatic(f.getModifiers())) {
                    try {
                        f.setAccessible(true);
                        return (Context) f.get(wifiService);
                    } catch (Exception ignored) {
                    }
                }
            }
        }
        return null;
    }

    /** start (on) or stop the hotspot through the keeper, on a worker thread; the apps see each step */
    static void request(final Context c, final boolean up) {
        final int before = state();
        new Thread("hmgapi-ap2") {
            @Override
            public void run() {
                int step = up ? ENABLING : DISABLING, end;
                pending = step;
                try {
                    announce(c, step, before);
                    Daemon.Result r = Daemon.call(up ? 90000 : 60000, "ap2", up ? "up" : "down");
                    end = up ? (r.code == 0 ? ENABLED : FAILED) : DISABLED;
                    HmgApi.i("projection hotspot on wlan1: " + (up ? "up" : "down") + " asked by the projection apps: "
                            + r.text.trim() + " (" + r.code + ")");
                } catch (Throwable t) {
                    end = up ? FAILED : DISABLED;
                    HmgApi.e("projection hotspot on wlan1", t);
                }
                try {
                    announce(c, end, step);
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot state", t);
                }
                synchronized (Ap2.class) { cached = null; }
                pending = -1;
            }
        }.start();
    }

    /** In the zygote: inherited by system_server, where the Wi-Fi service runs. */
    static void zygote() {
        if (!Points.needAll("projection hotspot on wlan1", START, SET, STATE, MODE, APMODE)) return;
        Points.hook(null, START, new MethodHook() {
            @Override
            protected void beforeHookedMethod(Param p) {
                try {
                    if (!on()) return;
                    request(context(p.thisObject), Boolean.TRUE.equals(p.args[1]));
                    p.setResult(null);
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot start", t);
                }
            }
        });
        Points.hook(null, SET, new MethodHook() {
            @Override
            protected void beforeHookedMethod(Param p) {
                try {
                    if (!on()) return;
                    boolean up = Boolean.TRUE.equals(p.args[1]);
                    if (up) {   // the projection AP (apMode 2) only: the owner's own hotspot stays stock
                        Object mode = p.args[0] == null ? null : Points.get(null, APMODE, p.args[0]);
                        if (!(mode instanceof Integer) || (Integer) mode != 2) return;
                    } else if (state() == DISABLED) {
                        return;   // nothing of ours to stop: Android's own hotspot, if any, as stock
                    }
                    request(context(p.thisObject), up);
                    p.setResult(null);
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot on/off", t);
                }
            }
        });
        Points.hook(null, STATE, new MethodHook() {
            @Override
            protected void afterHookedMethod(Param p) {
                try {
                    if (on() && !p.hasThrowable()) {
                        int s = state();
                        if (s != DISABLED || pending >= 0) p.setResult(s);   // ours is off: Android's own answer stands
                    }
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot state", t);
                }
            }
        });
        Points.hook(null, MODE, new MethodHook() {
            @Override
            protected void afterHookedMethod(Param p) {
                try {
                    if (on() && !p.hasThrowable() && state() == ENABLED) p.setResult(2);
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot mode", t);
                }
            }
        });
    }

    static String displayName(String real, boolean on) { return hmgapi.engine.Ap2State.displayName(real, on); }

    /** In Android Auto's process (GPM): it gives the phone the address and MAC of the interface named wlan0. */
    static void gpm(LoadedApp app) {
        if (!Points.needAll("projection hotspot on wlan1 (Android Auto)", NAME)) return;
        Points.hook(null, NAME, new MethodHook() {
            @Override
            protected void afterHookedMethod(Param p) {
                try {
                    if (p.hasThrowable()) return;
                    String n = displayName(((java.net.NetworkInterface) p.thisObject).getName(), on());
                    if (n != null) p.setResult(n);
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot interface name", t);
                }
            }
        });
    }
}
