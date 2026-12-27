package hmgapi.hook;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;

import hmgapi.engine.Json;

import org.json.JSONObject;

import java.io.File;
import java.util.HashSet;
import java.util.Iterator;
import java.util.Map;

/**
 * Mods on, off and their settings without a restart, in every app process.
 * HMG-API (engine publish-state, after any change) writes /data/hmgapi/public/state.json
 * and broadcasts hmgapi.intent.action.STATE_CHANGED; each app re-reads the file:
 * a mod that's off has its hooks pass through, new public settings replace the old
 * (ModEntry.onSettingsChanged), and a "live" mod turned on is loaded here and now.
 * The car's driver profile comes the same way ("profile", "profile_event"): mods hear
 * onProfileChanged, onGuestCleared and onGuestCopiedToProfile1 after their settings changed,
 * never for what was already so when this process started.
 * The broadcast carries nothing: anyone may send it, it only makes apps re-read
 * the file only root writes.
 */
final class Live {
    private Live() {}

    static final String ACTION = "hmgapi.intent.action.STATE_CHANGED";
    static File STATE = new File("/data/hmgapi/public/state.json");
    static long serial = -1;
    static LoadedApp app;
    /** the last public state's "mods" read in this app (null before the first), for ModContext.modOn */
    static volatile Map<String, Object> stateMods;
    /** the car's last Guest change this process has passed on (state.json profile_event "at"); -1: none heard yet */
    static long profileEventAt = -1;
    static boolean synced;

    static void start(LoadedApp a) {
        app = a;
        sync();
        a.context.registerReceiver(new BroadcastReceiver() {
            @Override
            public void onReceive(Context c, Intent i) {
                new Thread("hmgapi-live") {   // a live load optimises a jar: not on the main thread
                    @Override
                    public void run() {
                        sync();
                    }
                }.start();
            }
        }, new IntentFilter(ACTION));
    }

    @SuppressWarnings("unchecked")
    static synchronized void sync() {
        Map<String, Object> state;
        try {
            if (!STATE.isFile()) return;
            state = Json.object(Mods.read(STATE));
        } catch (Exception e) {
            HmgApi.e("live state", e);
            return;
        }
        Object sr = state.get("serial");
        long now = sr instanceof Number ? ((Number) sr).longValue() : 0;
        if (now == serial) return;
        serial = now;
        Map<String, Object> mods = (Map<String, Object>) state.get("mods");
        if (mods == null) return;
        stateMods = mods;
        Mods.syncLiveEnabled(mods);
        LauncherReload.onStateSynced(mods);
        for (Mods.Loaded m : new java.util.ArrayList<Mods.Loaded>(Mods.withHooks)) {
            ModContext ctx = m.context;
            Map<String, Object> s = (Map<String, Object>) mods.get(ctx.id);
            boolean on = s != null && Boolean.TRUE.equals(s.get("enabled"));
            if (on != ctx.enabled) {
                ctx.enabled = on;
                try {
                    m.entry.onEnabled(ctx, on);
                } catch (Throwable t) {
                    ctx.error("onEnabled", t);
                }
                HmgApi.i("live: " + ctx.id + (on ? " on" : " off") + " in " + (app == null ? "?" : app.processName));
            }
            if (s == null || !(s.get("settings") instanceof Map)) continue;
            try {
                JSONObject merged = new JSONObject(ctx.settings.toString());   // keeps private ones from the start
                for (Map.Entry<String, Object> v : ((Map<String, Object>) s.get("settings")).entrySet()) {
                    merged.put(v.getKey(), JSONObject.wrap(v.getValue()));
                }
                if (!same(merged, ctx.settings)) {
                    ctx.settings = merged;
                    m.entry.onSettingsChanged(ctx);
                }
            } catch (Throwable t) {
                ctx.error("onSettingsChanged", t);
            }
        }
        if (Mods.bleAllowed()) {
            BleHooks.sync(Boolean.TRUE.equals(state.get("ble")), mods);
        }
        if (app != null && app.context != null) {
            for (String id : mods.keySet()) Mods.lateLoad(id, app, state, new HashSet<String>());
        }
        profile(state);
    }

    /** The profile from state.json, and what changed since the last sync (none at this process's first). */
    @SuppressWarnings("unchecked")
    static void profile(Map<String, Object> state) {
        Object pr = state.get("profile");
        int now = pr instanceof Number ? ((Number) pr).intValue() : ModContext.UNKNOWN;
        int was = ModContext.profile;
        ModContext.profile = now;
        String what = null;
        long at = -1;
        if (state.get("profile_event") instanceof Map) {
            Map<String, Object> ev = (Map<String, Object>) state.get("profile_event");
            what = String.valueOf(ev.get("what"));
            at = ev.get("at") instanceof Number ? ((Number) ev.get("at")).longValue() : -1;
        }
        boolean first = !synced;
        synced = true;
        boolean newEvent = at != profileEventAt;
        profileEventAt = at;
        if (first) return;
        boolean switched = now != was && now != ModContext.UNKNOWN;
        if (!switched && !(newEvent && what != null)) return;
        for (Mods.Loaded m : new java.util.ArrayList<Mods.Loaded>(Mods.withHooks)) {
            ModContext ctx = m.context;
            if (!ctx.enabled) continue;
            try {
                if (switched) m.entry.onProfileChanged(ctx, now);
                if (newEvent && "guest_cleared".equals(what)) m.entry.onGuestCleared(ctx);
                if (newEvent && "guest_copied_to_profile_1".equals(what)) m.entry.onGuestCopiedToProfile1(ctx);
            } catch (Throwable t) {
                ctx.error("profile change", t);
            }
        }
        if (switched) HmgApi.i("live: profile " + hmgapi.engine.Profiles.name(now) + " in " + (app == null ? "?" : app.processName));
    }

    static boolean same(JSONObject a, JSONObject b) {
        if (a.length() != b.length()) return false;
        for (Iterator<?> it = a.keys(); it.hasNext();) {
            String k = (String) it.next();
            if (!String.valueOf(a.opt(k)).equals(String.valueOf(b.opt(k)))) return false;
        }
        return true;
    }
}
