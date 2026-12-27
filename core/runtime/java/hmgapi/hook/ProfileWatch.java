package hmgapi.hook;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Handler;
import android.os.HandlerThread;

/**
 * The car's driver profile, in system_server, for the mods' per-profile settings
 * (hmgapi.engine.Profiles). Only the car's own names, the same in every stock tree
 * HMG-API knows (47 of 47):
 *
 *   Settings.System user_profile_driver                 the profile now (0 Guest, 1, 2)
 *   com.mobis.intent.USER_PROFILE_INFO_USER_CHANGE      sent on every switch (UserProfileService)
 *   com.mobis.user_profile.intent.action.GUEST_LOG_OFF  Guest logged off: the car puts Guest's own
 *                                                       settings back to defaults
 *   ...MOVE_GUEST_TO_DR1                                the car copies Guest's settings to Profile 1
 *
 * A car that hasn't said a profile NO_PROFILE_MS after BOOT_COMPLETED (no driver profiles, or a
 * MICOM that doesn't report one) gets `profile-event none`: HMG-API then treats it as a car with
 * one profile, so per-profile settings can still be changed (Profiles.NO_PROFILES).
 *
 * Each becomes `hmgapid profile-event <0|1|2|none|guest-off|guest-to-1>` (allowed for uid 1000), which
 * runs the engine; its lines go into HMG-API's log here. After a switch the car puts that profile's
 * own ★ choices back (ModeKeyDispatcher, a few seconds in): HMG-API then checks them again, so a
 * removed mod's action saved in another profile is set back to None too (StarKey.cleanUp).
 *
 * The Context comes from the point Input uses (system_server loading automotive-service.jar).
 */
final class ProfileWatch {
    private ProfileWatch() {}

    static final String KEY = "user_profile_driver";
    static final String CHANGE = "com.mobis.intent.USER_PROFILE_INFO_USER_CHANGE";
    static final String GUEST_OFF = "com.mobis.user_profile.intent.action.GUEST_LOG_OFF";
    static final String GUEST_TO_1 = "com.mobis.user_profile.intent.action.MOVE_GUEST_TO_DR1";
    /** after a switch: the car has put the profile's ★ choices back by then (3 s handshake + its restore) */
    static final long STAR_RECHECK_MS = 6000;
    /** no profile from the car this long after BOOT_COMPLETED: a car without driver profiles */
    static final long NO_PROFILE_MS = 180000;

    static boolean installed;
    static Handler handler;
    static int last = -2;

    static void zygote() {
        if (!Points.needAll("driver profiles", "framework.HkmcLoader.automotiveService")) return;
        Points.hook(null, "framework.HkmcLoader.automotiveService", new MethodHook() {
            @Override
            protected void afterHookedMethod(Param p) {
                if (installed || p.getResult() == null) return;
                try {
                    start((Context) p.args[0]);
                } catch (Throwable t) {
                    HmgApi.e("driver profiles", t);
                }
            }
        });
    }

    static void start(final Context c) {
        installed = true;
        HandlerThread t = new HandlerThread("hmgapi-profile");
        t.start();
        handler = new Handler(t.getLooper());
        IntentFilter f = new IntentFilter();
        f.addAction(CHANGE);
        f.addAction(GUEST_OFF);
        f.addAction(GUEST_TO_1);
        f.addAction(Intent.ACTION_BOOT_COMPLETED);
        c.registerReceiver(new BroadcastReceiver() {
            @Override
            public void onReceive(Context ctx, Intent i) {
                String a = i.getAction();
                if (GUEST_OFF.equals(a)) send("guest-off");
                else if (GUEST_TO_1.equals(a)) send("guest-to-1");
                else check(c);   // a switch, or boot: the profile as the car keeps it
                if (Intent.ACTION_BOOT_COMPLETED.equals(a)) {
                    handler.postDelayed(new Runnable() {
                        @Override
                        public void run() {
                            check(c);
                            if (last == -2) send("none");   // still nothing from the car
                        }
                    }, NO_PROFILE_MS);
                }
            }
        }, f, null, handler);
        HmgApi.i("driver profiles: watching the car's profile switches");
    }

    static void check(final Context c) {
        int p;
        try {
            p = android.provider.Settings.System.getInt(c.getContentResolver(), KEY, -1);
        } catch (Throwable x) {
            HmgApi.e("driver profiles: reading " + KEY, x);
            return;
        }
        if (p < 0 || p > 2 || p == last) return;
        boolean switched = last != -2;
        last = p;
        send(String.valueOf(p));
        if (switched) {
            handler.postDelayed(new Runnable() {
                @Override
                public void run() {
                    StarKey.cleanUp(c);
                }
            }, STAR_RECHECK_MS);
        }
    }

    static void send(String what) {
        try {
            Daemon.Result r = Daemon.call(60000, "profile-event", what);
            for (String l : r.text.split("\n")) if (l.trim().length() > 0) HmgApi.i(l.trim());
            if (r.code != 0) HmgApi.i("driver profiles: hmgapid profile-event " + what + " -> " + r.code);
        } catch (Throwable t) {
            HmgApi.e("driver profiles: hmgapid profile-event " + what, t);
        }
    }
}
