package hmgapi.hook;

import android.os.Handler;
import android.os.HandlerThread;
import android.os.SystemClock;

import com.hkmc.userprofile.UserProfileListener;
import com.hkmc.userprofile.UserProfileManager;

import java.util.concurrent.atomic.AtomicBoolean;

/**
 * The car's profile switch handshake, for the few mods that must finish something for the
 * old profile first (ModContext.onProfileSwitch). Most mods don't need it.
 *
 * The car's UserProfileService keeps a list of "app user switching responders": on a
 * switch it tells each one, and waits until every one has called
 * notifyAppUserSwitchingCompleted, or 3 seconds, whichever comes first (seen on an emulated
 * EV6: setAppsUserSwitchingTimer(3000), then "Timeout on notifyAppUserSwitchingCompleted()").
 * Seven stock apps are responders (System UI, Bluetooth, the launcher, ...). HMG-API registers
 * one per mod and process that asks, named hmgapi.<mod>@<process>.
 *
 * The car calls a responder on the app's main thread. HMG-API passes the switch on to the
 * mod's listener on a thread of its own, so a slow mod can't hold up the app; the car still
 * moves on after 3 seconds, and HMG-API logs a mod that took longer.
 */
public final class ProfileSwitch {
    private ProfileSwitch() {}

    /** A mod's part in a switch. */
    public interface Listener {
        /** The car is switching to profile (ModContext.GUEST, PROFILE_1, PROFILE_2). Call done.done() when finished. */
        void switching(int profile, Done done) throws Throwable;
    }

    /** Tells the car this mod is ready for the switch. Once is enough; later calls do nothing. */
    public static final class Done {
        final UserProfileManager manager;
        final String name;
        final UserProfileListener listener;
        final ModContext mod;
        final long started = SystemClock.uptimeMillis();
        final AtomicBoolean sent = new AtomicBoolean();

        Done(UserProfileManager manager, String name, UserProfileListener listener, ModContext mod) {
            this.manager = manager;
            this.name = name;
            this.listener = listener;
            this.mod = mod;
        }

        public void done() {
            if (!sent.compareAndSet(false, true)) return;
            long took = SystemClock.uptimeMillis() - started;
            try {
                manager.notifyAppUserSwitchingCompleted(name, listener);
            } catch (Throwable t) {
                mod.error("profile switch: telling the car", t);
            }
            if (took > 3000) mod.log("profile switch: ready after " + took + " ms; the car stops waiting after 3000, so it moved on without this mod");
        }
    }

    static Handler handler;

    static synchronized Handler handler() {
        if (handler == null) {
            HandlerThread t = new HandlerThread("hmgapi-profile-switch");
            t.start();
            handler = new Handler(t.getLooper());
        }
        return handler;
    }

    static void add(final ModContext mod, LoadedApp app, final Listener l) {
        if (app == null || app.context == null) {
            mod.error("onProfileSwitch in " + (app == null ? "?" : app.processName) + ": the app has no context yet (call it in appLoaded)", null);
            return;
        }
        final String name = "hmgapi." + mod.id + "@" + app.processName;
        final UserProfileManager manager;
        try {
            manager = new UserProfileManager(app.context);
        } catch (Throwable t) {
            mod.error("profile switch: the car's profile service", t);
            return;
        }
        UserProfileListener responder = new UserProfileListener() {
            @Override
            public void onUserSwitched(final int profile, boolean byReset) {
                final UserProfileListener self = this;
                handler().post(new Runnable() {
                    @Override
                    public void run() {
                        Done d = new Done(manager, name, self, mod);
                        if (!mod.enabled) {   // off: nothing to wait for
                            d.done();
                            return;
                        }
                        try {
                            l.switching(profile, d);
                        } catch (Throwable t) {
                            mod.error("onProfileSwitch", t);
                            d.done();
                        }
                    }
                });
            }
        };
        boolean ok;
        try {
            ok = manager.registerAppUserSwitchingResponder(name, responder);
        } catch (Throwable t) {
            mod.error("profile switch: registering with the car", t);
            return;
        }
        if (ok) mod.log("profile switch: the car waits for this mod in " + app.processName + " (3 s at most)");
        else mod.error("profile switch: the car refused " + name, null);
    }
}
