package hmgapi.hook;

import android.content.Context;
import android.content.Intent;

import java.io.File;

/**
 * The projection hotspot on its own interface (tether; the home Wi-Fi keeper's ap2 mode, hmgapid allow wifi_ap2): while it's on
 * for this boot, the projection apps' start and stop of the access point for wireless CarPlay and Android
 * Auto (apMode 2) become the keeper's ap2 up and down (hmgapid ap2, which system_server may run), and what
 * they read back (getWifiApEnabledState, getWifiApMode, the WIFI_AP_STATE_CHANGED broadcast) is ap2's own
 * state: never "on" without the hotspot, "failed" when it didn't come up. Android Auto takes the hotspot's
 * address and MAC from the interface named wlan0, so in its process the second hotspot's interface answers to that name (and the
 * car's own client, the real wlan0, to wlan0-client). Outside ap2 mode nothing changes: the stock hotspot.
 *
 * In ap2 mode the owner's own hotspot (Settings, Enable Hotspot: setWifiApEnabled, apMode 1) is on that interface too,
 * with its own name and key (the keeper's ap2 up plain), never on wlan0, which is the car's client then. As
 * with the stock service there's one hotspot at a time: a start while one is up or starting is ignored, a stop
 * from either call stops whichever is up, and getWifiApMode and the broadcasts' ap_mode say which it is.
 *
 * The keeper also starts, stops and restarts the hotspot by itself (a mod's projection ask, home Wi-Fi moving
 * to another channel, a failed start tried again): system_server reads its file once a second and sends the
 * apps the same broadcasts Android's Wi-Fi service would for each change (watch). Sent from here, not by the
 * keeper with am broadcast: here they are sticky for every user as the stock ones are, with the stock flags,
 * from the process that sends them on a stock car, and a change the apps asked for (request) is told once,
 * in its order: Ap2State.Teller keeps what they were last told.
 */
final class Ap2 {
    private Ap2() {}

    static final File PUB = new File("/data/hmgapi/public/ap2.json");
    static final File BOOT = new File("/proc/sys/kernel/random/boot_id");
    static final String START = "framework.WifiService.setWifiApEnabledForConnectivity";
    static final String SET = "framework.WifiService.setWifiApEnabled";
    static final String STATE = "framework.WifiService.getWifiApEnabledState";
    static final String MODE = "framework.WifiService.getWifiApMode";
    static final String ENABLE = "framework.WifiService.setWifiEnabled";   // optional: the client kept on (Ap2State.keepClient)
    static final String APMODE = "framework.WifiConfiguration.apMode";
    static final String NAME = "framework.NetworkInterface.getDisplayName";
    static final String ACTION = "android.net.wifi.WIFI_AP_STATE_CHANGED";
    static final String LOADER = "framework.HkmcLoader.automotiveService";   // system_server's Context, early
    static final int DISABLING = 10, DISABLED = 11, ENABLING = 12, ENABLED = 13, FAILED = 14;

    /** this process's own state while a start or stop it asked for runs; -1: the keeper's file says */
    static volatile int pending = -1, pendingMode = 2;
    private static long readAt;
    private static Object[] cached;   // {on, state, gen, apMode, fresh, ready, iface}
    static final hmgapi.engine.Ap2State.Teller TELL = new hmgapi.engine.Ap2State.Teller();
    private static volatile boolean watching;
    private static String bootId;
    /** the car's own boot-time start, held until the keeper says what this boot is (Ap2State.hold): the call to
     *  replay ({Method, this, args}), when, and in which mode; holdOver: done for this boot, never held again */
    private static volatile Object[] heldCall;
    private static volatile long heldAt;
    private static volatile int heldMode = 2;
    private static volatile boolean held, holdOver;

    /** {on (ap2 mode for this boot), state, gen} from the keeper's file; read at most once a second */
    static synchronized Object[] keeper() {
        long t = android.os.SystemClock.elapsedRealtime();
        if (cached != null && t - readAt < 1000) return cached;
        readAt = t;
        Object[] r = { Boolean.FALSE, DISABLED, null, 2, Boolean.FALSE, Boolean.FALSE, hmgapi.engine.Ap2State.IFACE };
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

    /** the second hotspot's interface, as the keeper published it (tether, or wlan1 where the driver wouldn't make that) */
    static String iface() { return (String) keeper()[6]; }

    /** the calling process's name (/proc/<pid>/cmdline up to its NUL), or null */
    static String caller() {
        try {
            byte[] b = new byte[128];
            int n;
            try (java.io.FileInputStream in = new java.io.FileInputStream("/proc/" + android.os.Binder.getCallingPid() + "/cmdline")) {
                n = in.read(b);
            }
            int e = 0;
            while (e < n && b[e] != 0) e++;
            return n > 0 ? new String(b, 0, e, "UTF-8") : null;
        } catch (Throwable t) {
            return null;
        }
    }

    /**
     * A start the hooks hold at boot (Ap2State.hold) instead of letting the stock wlan0 hotspot come up and then
     * moving to the second hotspot: the apps are told it's starting, and the watcher hands it on once the keeper says (release).
     * True: held (p's result set; the caller returns).
     */
    static boolean holdStart(MethodHook.Param p, int apMode) {
        if (holdOver || android.os.Binder.getCallingUid() == 0) return false;
        Context c = context(p.thisObject);
        if (c != null && c.checkCallingOrSelfPermission("android.permission.CHANGE_WIFI_STATE") != 0) return false;
        Object[] k = keeper();
        if (!held && !hmgapi.engine.Ap2State.hold(PUB.isFile(), (Boolean) k[4], (Boolean) k[0], (Boolean) k[5])) return false;
        p.setResult(null);
        if (held) return true;   // one already held: the same start, asked again
        heldCall = new Object[] { p.method, p.thisObject, p.args.clone() };
        heldAt = android.os.SystemClock.elapsedRealtime();
        heldMode = apMode;
        held = true;
        try {
            synchronized (TELL) {
                int[] b = TELL.held();
                announce(c, b[0], b[1], apMode);
            }
        } catch (Throwable t) {
            HmgApi.e("projection hotspot: held start", t);
        }
        HmgApi.i("projection hotspot: the car's own start held until HMG-API's Wi-Fi keeper says what this boot is (ap2 mode)");
        watch(c);
        return true;
    }

    /** the held start, at each look: on to the keeper, on to Android's own service as it was asked, or still held */
    static void release(Context c) {
        Object[] k = keeper();
        long t = android.os.SystemClock.elapsedRealtime() - heldAt;
        int r = hmgapi.engine.Ap2State.release((Boolean) k[4], (Boolean) k[0], (Boolean) k[5], t);
        if (r == hmgapi.engine.Ap2State.WAIT) return;
        held = false;
        holdOver = true;
        if (r == hmgapi.engine.Ap2State.KEEPER) {
            int st = (Integer) k[1];
            HmgApi.i("projection hotspot: the held start goes to the keeper (ap2 mode, after " + t / 1000 + " s)");
            if (st == DISABLED || st == FAILED) request(c, true, heldMode);   // else it's starting or up: told by tell()
            return;
        }
        synchronized (TELL) { TELL.forget(); }   // Android's own service tells the apps from here
        HmgApi.i("projection hotspot: the held start goes to Android's own hotspot after " + t / 1000 + " s ("
                + ((Boolean) k[4] ? "ap2 mode is off this boot" : "no word from HMG-API's Wi-Fi keeper") + ")");
        try {
            Object[] h = heldCall;
            java.lang.reflect.Method m = (java.lang.reflect.Method) h[0];
            m.setAccessible(true);
            m.invoke(h[1], (Object[]) h[2]);   // through the hooks again: outside ap2 mode, Android's own
        } catch (Throwable x) {
            HmgApi.e("projection hotspot: the held start, to Android's own service", x);
        }
    }

    static int state() {
        int p = pending;
        return p >= 0 ? p : (Integer) keeper()[1];
    }

    static void announce(Context c, int now, int before, int apMode) throws Exception {
        if (c == null) return;
        Intent i = new Intent(ACTION);
        i.addFlags(0x04000000);   // Intent.FLAG_RECEIVER_REGISTERED_ONLY_BEFORE_BOOT, as Android's own
        i.putExtra("wifi_state", now);
        i.putExtra("previous_wifi_state", before);
        // the stock service adds the hotspot's apMode; PhoneProjection acts on "enabled" only with ap_mode 2
        i.putExtra("ap_mode", apMode);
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

    /** the apps' starts and stops, one at a time and in the order asked (a stop then a start keeps its order) */
    static final java.util.concurrent.ExecutorService WORKER = java.util.concurrent.Executors.newSingleThreadExecutor();

    /** start (on) or stop the hotspot through the keeper, on the worker; the apps see each step. The step is set
     *  here, in the caller's call, so the next call (a start right after a stop) already reads it */
    static void request(final Context c, final boolean up, final int apMode) {
        watch(c);
        final int step = up ? ENABLING : DISABLING;
        pendingMode = up ? apMode : (Integer) keeper()[3];
        pending = step;
        WORKER.execute(new Runnable() {
            @Override
            public void run() {
                int end;
                try {
                    synchronized (TELL) {
                        pendingMode = up ? apMode : (Integer) keeper()[3];
                        pending = step;
                        int[] b = TELL.askBegins(step);
                        announce(c, b[0], b[1], up ? apMode : (Integer) keeper()[3]);
                    }
                    Daemon.Result r = Daemon.call(up ? 150000 : 150000, "ap2", up ? (apMode == 1 ? "plain" : "up") : "down");
                    synchronized (Ap2.class) { cached = null; }
                    // what the keeper ended with. The apps' starts and stops run in order on WORKER, so a stop asked
                    // during a start runs once the start is done (the keeper's own a2stopping still lets a stop from
                    // elsewhere win); a stop that didn't get through leaves the hotspot as the keeper says
                    int now = (Integer) keeper()[1];
                    end = up ? (r.code == 0 ? ENABLED : now == DISABLED ? DISABLED : FAILED) : (r.code == 0 ? DISABLED : now);
                    HmgApi.i((apMode == 1 ? "the owner's hotspot" : "projection hotspot") + " on " + iface() + ": " + (up ? "up" : "down") + " asked by the apps: "
                            + r.text.trim() + " (" + r.code + ")");
                } catch (Throwable t) {
                    end = up ? FAILED : (Integer) keeper()[1];
                    HmgApi.e("projection hotspot (ap2)", t);
                }
                synchronized (Ap2.class) { cached = null; }
                synchronized (TELL) {
                    try {
                        Object[] k = keeper();
                        int[] e = TELL.askEnds(end, (String) k[2]);   // the keeper's start count now: not told again
                        announce(c, e[0], e[1], up ? apMode : (Integer) k[3]);
                    } catch (Throwable t) {
                        HmgApi.e("projection hotspot state", t);
                    }
                    pending = -1;
                }
            }
        });
    }

    /** the keeper's own changes, told to the apps as Android's Wi-Fi service would (once per change) */
    static void tell(Context c) throws Exception {
        Object[] k = keeper();
        synchronized (TELL) {
            int before = TELL.told();
            int[][] s = TELL.keeper((Boolean) k[0], (Integer) k[1], (String) k[2]);
            for (int[] x : s) announce(c, x[0], x[1], (Integer) k[3]);
            if (s.length > 0) HmgApi.i("projection hotspot on " + iface() + ": the keeper's own change (" + before + " to " + k[1] + "), told to the apps: " + hmgapi.engine.Ap2State.describe(s));
        }
    }

    /** In system_server, once it has a Context: a look at the keeper's file each second (each 10 s while there's none) */
    static void watch(final Context c) {
        if (c == null || watching) return;
        watching = true;
        Thread t = new Thread("hmgapi-ap2-watch") {
            @Override
            public void run() {
                boolean said = false;
                // the keeper runs ap2 mode only once the hooks have said they're in, this boot: said again (5 s apart,
                // 25 s at most) until it's taken, for a boot where the keeper's script isn't there yet. Past its 30 s
                // the keeper takes no word for that boot (a2nohooks), so a late one can't move the hotspot
                for (int t = 0; t < 6; t++) {
                    try {
                        Daemon.Result r = Daemon.call(10000, "ap2", "hooks");
                        HmgApi.i("projection hotspot (ap2): the Wi-Fi hooks are in, told the keeper (" + r.code + ")");
                        if (r.code == 0) break;
                    } catch (Throwable x) {
                        if (t == 5) HmgApi.e("projection hotspot (ap2): telling the keeper the hooks are in", x);
                    }
                    try {
                        Thread.sleep(5000);
                    } catch (InterruptedException e) {
                        return;
                    }
                }
                while (true) {
                    long nap = 1000;
                    try {
                        if (held) release(c);
                        else if (PUB.isFile()) tell(c);
                        else if (TELL.told() != DISABLED) tell(c);   // the keeper stopped and took its file: the apps told it's off
                        else nap = 10000;
                    } catch (Throwable x) {
                        if (!said) HmgApi.e("projection hotspot (ap2): the keeper's state", x);
                        said = true;
                        nap = 10000;
                    }
                    try {
                        Thread.sleep(nap);
                    } catch (InterruptedException e) {
                        return;
                    }
                }
            }
        };
        t.setDaemon(true);
        t.start();
    }

    /**
     * Whether a start or stop goes to Android's own service as it is: outside ap2 mode; from root (the keeper's
     * own WifiAp tool, app_process as root: it stops the stock wlan0 hotspot and reads its state); or from a
     * caller without CHANGE_WIFI_STATE (the stock check then refuses it, as it would without HMG-API).
     */
    static int route(MethodHook.Param p, boolean up, int apMode) {
        int uid = android.os.Binder.getCallingUid();
        if (uid == 0 || !on()) return hmgapi.engine.Ap2State.STOCK;
        Context c = context(p.thisObject);
        boolean permitted = c == null || c.checkCallingOrSelfPermission("android.permission.CHANGE_WIFI_STATE") == 0;   // PERMISSION_GRANTED
        int current = pending >= 0 ? pendingMode : (Integer) keeper()[3];
        return hmgapi.engine.Ap2State.route(true, uid, permitted, up, state(), apMode, current);
    }

    /** a stop while the car's boot-time start is held: that start is dropped, and the apps told it's off */
    static boolean cancelHold(MethodHook.Param p) {
        if (!held || android.os.Binder.getCallingUid() == 0) return false;
        held = false;
        holdOver = true;
        p.setResult(null);
        try {
            synchronized (TELL) {
                int[] e = TELL.askEnds(DISABLED, null);
                announce(context(p.thisObject), e[0], e[1], heldMode);
            }
        } catch (Throwable t) {
            HmgApi.e("projection hotspot: the held start, stopped", t);
        }
        HmgApi.i("projection hotspot: the held start stopped before the keeper said (asked off)");
        return true;
    }

    /** In the zygote: inherited by system_server, where the Wi-Fi service runs. */
    static void zygote() {
        if (!Points.needAll("projection hotspot (ap2)", START, SET, STATE, MODE, APMODE)) return;
        if (Points.has(LOADER)) {   // else from the first call an app makes (STATE)
            Points.hook(null, LOADER, new MethodHook() {
                @Override
                protected void afterHookedMethod(Param p) {
                    try {
                        if (p.getResult() != null && p.args.length > 0 && p.args[0] instanceof Context) watch((Context) p.args[0]);
                    } catch (Throwable t) {
                        HmgApi.e("projection hotspot (ap2): watching the keeper", t);
                    }
                }
            });
        }
        Points.hook(null, START, new MethodHook() {
            @Override
            protected void beforeHookedMethod(Param p) {
                try {
                    boolean up = Boolean.TRUE.equals(p.args[1]);
                    if (up && holdStart(p, 2)) return;   // at boot: held until the keeper says
                    if (!up && cancelHold(p)) return;
                    int r = route(p, up, 2);
                    if (r == hmgapi.engine.Ap2State.STOCK) return;
                    p.setResult(null);
                    if (r == hmgapi.engine.Ap2State.ASK) request(context(p.thisObject), up, 2);   // IGNORE: one up or starting, as stock
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot start", t);
                }
            }
        });
        Points.hook(null, SET, new MethodHook() {
            @Override
            protected void beforeHookedMethod(Param p) {
                try {
                    boolean up = Boolean.TRUE.equals(p.args[1]);
                    if (!up && android.os.Binder.getCallingUid() != 0) {
                        String who = caller();
                        if (hmgapi.engine.Ap2State.ignoreSettingsStop(on(), who, (Integer) keeper()[3], state())) {
                            p.setResult(null);
                            HmgApi.i("projection hotspot on " + iface() + ": the car's Wi-Fi settings asked it off (one hotspot or client at a time, as stock): left on for projection");
                            return;
                        }
                    }
                    // the owner's own hotspot, always, as the stock service treats this call: the saved config can still
                    // carry apMode 2 from a projection start, and Settings restarts the hotspot with it
                    int apMode = 1;
                    if (up && holdStart(p, apMode)) return;   // at boot: held until the keeper says
                    if (!up && cancelHold(p)) return;
                    int r = route(p, up, apMode);
                    if (r == hmgapi.engine.Ap2State.STOCK) return;
                    p.setResult(null);   // in ap2 mode never Android's own, on wlan0
                    if (r == hmgapi.engine.Ap2State.ASK) request(context(p.thisObject), up, apMode);   // IGNORE: as stock
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot on/off", t);
                }
            }
        });
        Points.hook(null, STATE, new MethodHook() {
            @Override
            protected void afterHookedMethod(Param p) {
                try {
                    if (!watching) watch(context(p.thisObject));
                    if (android.os.Binder.getCallingUid() == 0) return;   // the keeper's own tool: Android's own state
                    if (held && !p.hasThrowable()) { p.setResult(ENABLING); return; }   // a held start: starting
                    if (on() && !p.hasThrowable()) {
                        int s = state();
                        if (s != DISABLED || pending >= 0) p.setResult(s);   // ours is off: Android's own answer stands
                    }
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot state", t);
                }
            }
        });
        if (Points.has(ENABLE)) {
            Points.hook(null, ENABLE, new MethodHook() {
                @Override
                protected void beforeHookedMethod(Param p) {
                    try {
                        boolean enable = Boolean.TRUE.equals(p.args[0]);
                        if (!hmgapi.engine.Ap2State.keepClient(on(), android.os.Binder.getCallingUid(), enable, state())) return;
                        p.setResult(Boolean.TRUE);
                        HmgApi.i("the car's Wi-Fi client kept on (" + caller() + " asked it off): the second hotspot needs it");
                    } catch (Throwable t) {
                        HmgApi.e("the car's Wi-Fi client", t);
                    }
                }
            });
        }
        Points.hook(null, MODE, new MethodHook() {
            @Override
            protected void afterHookedMethod(Param p) {
                try {
                    if (android.os.Binder.getCallingUid() == 0) return;   // the keeper's own tool: Android's own mode
                    if (on() && !p.hasThrowable() && state() == ENABLED) p.setResult(pending >= 0 ? pendingMode : (Integer) keeper()[3]);
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot mode", t);
                }
            }
        });
    }

    static String displayName(String real, boolean on, String iface) { return hmgapi.engine.Ap2State.displayName(real, on, iface); }

    /**
     * In the car's own Wi-Fi settings (com.hkmc.wifisettings), in ap2 mode: the client's tab, which the stock calls
     * "Wi-Fi Hotspot" (it joins a phone's hotspot), reads "Wi-Fi Client" next to the car's own hotspot tab
     * (Ap2State.clientLabel). The string by its name, the same on every build.
     */
    static void wifiSettings(final LoadedApp app) {
        if (!Points.needAll("the car's Wi-Fi settings (ap2 mode)", "framework.Resources.getText")) return;
        Points.hook(null, "framework.Resources.getText", new MethodHook() {
            private int tab;   // tab_menu_wifi_hotspot's id in this app, once found

            @Override
            protected void afterHookedMethod(Param p) {
                try {
                    if (p.hasThrowable()) return;
                    android.content.res.Resources r = (android.content.res.Resources) p.thisObject;
                    if (tab == 0) tab = r.getIdentifier("tab_menu_wifi_hotspot", "string", hmgapi.engine.Ap2State.WIFI_SETTINGS);
                    if (tab == 0 || (Integer) p.args[0] != tab || !on()) return;
                    java.util.Locale l = r.getConfiguration().locale;
                    String t = hmgapi.engine.Ap2State.clientLabel(l == null ? null : l.getLanguage());
                    if (t != null) p.setResult(t);
                } catch (Throwable t) {
                    HmgApi.e("the car's Wi-Fi settings: the client's tab", t);
                }
            }
        });
    }

    /** In Android Auto's process (GPM): it gives the phone the address and MAC of the interface named wlan0. */
    static void gpm(LoadedApp app) {
        if (!Points.needAll("projection hotspot (ap2, Android Auto)", NAME)) return;
        Points.hook(null, NAME, new MethodHook() {
            @Override
            protected void afterHookedMethod(Param p) {
                try {
                    if (p.hasThrowable()) return;
                    String n = displayName(((java.net.NetworkInterface) p.thisObject).getName(), on(), iface());
                    if (n != null) p.setResult(n);
                } catch (Throwable t) {
                    HmgApi.e("projection hotspot interface name", t);
                }
            }
        });
    }
}
