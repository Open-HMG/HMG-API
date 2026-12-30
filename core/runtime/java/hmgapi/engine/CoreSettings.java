package hmgapi.engine;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * HMG-API's own settings, in the same schema as a mod's (Settings), under the id "hmgapi".
 * The list here is the only one: `setting list hmgapi`, docs/settings.md (tools/settings-doc.py
 * writes its table from `settings-doc`) and the settings test all read it, and the test fails
 * when the app or hmgapid has a switch that isn't on it.
 *
 * Each one keeps its value where it always has, so nothing that reads it changes ("store"):
 *   allow:<name>   settings/allow/<name> exists = on (hmgapid allow; the app's switches)
 *   file:<name>    settings/<name> holds the value (hmgapid park-rule)
 *   json:<path>    settings/hmgapi.json at a dotted path (the owner's file; overrides)
 *   safe           /data/hmgapi/SAFE (safe mode: Safe.set, as hmgapid engine safe on|off)
 *   ap2            ap2 mode: the unit's default (state/ap2.default) unless settings/allow/no_wifi_ap2 (off) or
 *                  settings/allow/wifi_ap2 (on); as hmgapid allow wifi_ap2 and the keeper's a2rule read it
 * An allow switch can also be on through an older hmgapi.json key ("also": "updates" is on
 * when true, "!base" when false); turning it off clears that too.
 *
 * All are global: HMG-API's choices are the owner's, whoever drives. ★ key choices aren't
 * HMG-API's: they're the car's, kept per profile by the car itself.
 */
public final class CoreSettings {
    private CoreSettings() {}

    public static final String ID = "hmgapi";

    static final List<Settings.Spec> LIST = new ArrayList<Settings.Spec>();
    /** an allow switch's older hmgapi.json key */
    static final Map<String, String> ALSO = new LinkedHashMap<String, String>();

    static Settings.Spec add(String key, String type, Object def, String applies, boolean ui, String store, String title, String about) {
        Settings.Spec s = new Settings.Spec();
        s.key = key;
        s.type = type;
        s.def = def;
        s.hasDefault = true;
        s.scope = "global";
        s.applies = applies;
        s.ui = ui;
        s.store = store;
        s.title = title;
        s.description = about;
        LIST.add(s);
        return s;
    }

    static final List<Object> NONE = new ArrayList<Object>();

    static {
        // Settings > Vehicle
        add("trust_commands", "toggle", false, "live", true, "allow:trust_commands", "Allow every mod's car commands",
                "Off: a mod's car commands run only once you've allowed them, when you install or update it, at "
                + "\"Apply these changes?\", or in Mods; one you haven't allowed is refused, and nothing pops up while you drive. "
                + "The app shows it the other way round, as \"Mods need your OK for car commands\".");
        add("startup_notice", "toggle", false, "live", true, "allow:startup_notice", "Allow mods to dismiss the startup notice",
                "Lets a mod dismiss the notice the car shows at start (only in P, once per start).");
        add("block_ambient_light", "toggle", false, "live", true, "allow:block_ambient_light", "Block mod light control",
                "Keeps every mod off the ambient light.");
        add("ble", "toggle", false, "restart", true, "allow:ble", "Bluetooth LE (testing)",
                "Off: HMG-API starts no Bluetooth LE code in the car's Bluetooth app. On: mods that declare Bluetooth LE can scan and connect alongside phone calls and audio. Also on with hmgapi.json \"ble\": true.");
        ALSO.put("ble", "ble");
        add("safe", "toggle", false, "restart", true, "safe", "Safe mode",
                "Every mod off at once, without removing anything: their services, apps and network rules within "
                + "seconds, their hooks from the next restart. HMG-API turns it on by itself when Android keeps failing to start.");
        add("park_rule", "text", "door", "live", true, "file:park_rule", "When the car is parked",
                "door (a door opened, then all closed), closed (all doors closed), or 10 to 1800: seconds all doors stay closed. "
                + "Each also needs the car off and in P.").pattern = "door|closed|[1-9][0-9]|[1-9][0-9][0-9]|1[0-7][0-9][0-9]|1800";
        // Settings > Updates
        add("ota_updates", "toggle", false, "restart", true, "allow:ota_updates", "Allow over-the-air updates",
                "Off: HMG-API blocks the car's own update downloads. Also on with hmgapi.json \"updates\": true.");
        ALSO.put("ota_updates", "updates");
        add("no_update_check", "toggle", false, "live", true, "allow:no_update_check", "Don't check for updates on home Wi-Fi",
                "The app shows it the other way round, as \"Check for updates when home Wi-Fi connects\".");
        add("auto_stage_updates", "toggle", false, "live", true, "allow:auto_stage_updates", "Download mod updates when checking",
                "They wait until you apply.");
        add("catalog", "object", new LinkedHashMap<String, Object>(), "live", false, "json:catalog", "The update catalogue",
                "{\"base\": \"https://.../\"} for another catalogue (a fork, a test), {\"prereleases\": true} to be offered every pre-release.");
        // Settings > Home Wi-Fi
        add("home_wifi", "toggle", false, "live", true, "allow:home_wifi", "Use home Wi-Fi",
                "Joins your home Wi-Fi while the car is off, for HMG-API and the mods that ask. With \"no_base_state\" on, turning it on "
                + "also needs Apply changes and a restart. Also on with hmgapi.json \"home_wifi\": true.");
        ALSO.put("home_wifi", "home_wifi");
        // the hotspot on its own interface (tether) next to the car's Wi-Fi client (docs/wifi-ap2.md). Its default is the unit's
        // (state/ap2.default): on on tcc803x head units, off on the others; never on with no Wi-Fi
        add("wifi_ap2", "toggle", true, "live", true, "ap2", "Second hotspot for wireless CarPlay and Android Auto",
                "Wireless CarPlay and Android Auto use a second hotspot, so home Wi-Fi can stay connected; your own "
                + "hotspot uses it too. Off: the car's own hotspot. On by default on tcc803x head units; off on the others, "
                + "where turning it on is at your own risk (not yet tested there). Never on a head unit with no Wi-Fi. If the "
                + "second hotspot can't start, the car's own is used until the next restart.");
        // from the next restart (the keeper's a2start); nothing to wait for where either has been in use (HomeWifi.ap2Waiting)
        add("ap2_after_wifi", "toggle", false, "restart", true, "allow:" + HomeWifi.AP2_AFTER_WIFI, "Start the second hotspot after home Wi-Fi first connects",
                "Off: the second hotspot starts right away. On: it waits until home Wi-Fi has connected once, then starts with the restart "
                + "after that, so setting up home Wi-Fi has the car's Wi-Fi to itself. Until then the car's own hotspot is used, and wireless "
                + "CarPlay and Android Auto are off while home Wi-Fi is on. Changes nothing where the second hotspot or home Wi-Fi has already been in use.");
        add("hotspot_data", "toggle", false, "live", false, "allow:hotspot_data", "Share mobile data on your hotspot",
                "In ap2 mode, your own hotspot shares the car's hotspot connection, on cars with a hotspot plan. Off: local only.");
        add("hotspot_open", "toggle", false, "live", false, "allow:hotspot_open", "Allow an open hotspot",
                "In ap2 mode, your own hotspot may run with no password when its settings have none. Off: HMG-API makes a key for it.");
        // Settings > Car Wi-Fi
        add("no_base_state", "toggle", false, "restart", true, "allow:no_base_state", "Don't turn on the car's Wi-Fi",
                "HMG-API's own changes that make the car's Wi-Fi usable stay off. The app shows it the other way round, as "
                + "\"Turn on the car's Wi-Fi\". Also on with hmgapi.json \"base\": false.");
        ALSO.put("no_base_state", "!base");
        // Settings > Hook map
        add("no_local_points", "toggle", false, "restart", true, "allow:no_local_points", "Don't use points mapped on this car",
                "The app shows it the other way round, as \"Use points mapped on this car\".");
        add("testing_maps", "toggle", false, "restart", true, "allow:testing_maps", "Try unchecked maps",
                "Runs hooks with a map nobody has checked on this car yet (the boot guard still stands). Also on with hmgapi.json \"testing_maps\": true.");
        ALSO.put("testing_maps", "testing_maps");
        // hmgapi.json: the owner's overrides, command only
        add("car", "object", new LinkedHashMap<String, Object>(), "apply", false, "json:car", "This car",
                "Overrides what HMG-API detects: {\"make\": ..., \"name\": ...}.");
        add("overrides.ignore_system", "json", NONE, "apply", false, "json:overrides.ignore_system", "Mods that install on any head unit",
                "Mod ids (or true: every mod) installed on a head unit their \"system\" doesn't list, at your own risk. "
                + "The app's \"Install anyway\" adds one.");
        add("overrides.allow_unsigned", "toggle", false, "live", false, "json:overrides.allow_unsigned", "Install unsigned packages",
                "With engine install --force, at your own risk.");
        add("overrides.allow_critical", "list", NONE, "apply", false, "json:overrides.allow_critical", "Boot-critical files mods may change",
                "Paths (or path:key) the unit needs to boot that mods may change anyway, at your own risk.");
        add("overrides.accept_baseline", "list", NONE, "apply", false, "json:overrides.accept_baseline", "Files accepted as stock",
                "[{\"path\": ..., \"md5\": ...}]: a file HMG-API doesn't know, accepted as stock, at your own risk.");
        add("overrides.allow_network", "list", NONE, "apply", false, "json:overrides.allow_network", "Mods allowed the car's own network",
                "Mod ids whose network rules may reach the car's own network, at your own risk.");
        add("overrides.allow_cellular", "list", NONE, "apply", false, "json:overrides.allow_cellular", "Mods allowed mobile data",
                "Mod ids that may use the car's mobile data, at your own risk.");
        add("overrides.network_order", "list", NONE, "apply", false, "json:overrides.network_order", "Network rule order",
                "Mod ids whose network rules go first.");
        add("overrides.replace_apps", "list", NONE, "apply", false, "json:overrides.replace_apps", "Apps a mod may take over",
                "Packages a mod's app may replace (their data stays).");
        add("overrides.input", "object", new LinkedHashMap<String, Object>(), "live", false, "json:overrides.input", "Who gets a button",
                "{\"<slot>\": \"<mod>\"} when two mods want the same button, e.g. {\"custom hold\": \"my-mod\"}.");
        add("overrides.projection", "object", new LinkedHashMap<String, Object>(), "restart", false, "json:overrides.projection",
                "Who sets phone projection", "{\"aa_density\": \"<mod>\"} when two mods set the same thing.");
    }

    public static Settings.Spec get(String key) {
        for (Settings.Spec s : LIST) if (s.key.equals(key)) return s;
        return null;
    }

    // ---- values ----

    static File allow(Engine e, String name) {
        return new File(e.data, "settings/allow/" + name);
    }

    /** this unit's ap2 default: state/ap2.default as the engine wrote it, else worked out now (HomeWifi.ap2Default) */
    static String ap2Default(Engine e) {
        File f = new File(e.data, "state/" + HomeWifi.AP2_DEFAULT);
        try {
            if (f.isFile()) {
                String d = Engine.read(f).trim();
                if (d.equals("on") || d.equals("off") || d.equals("none")) return d;
            }
        } catch (IOException ignored) {
        }
        return HomeWifi.ap2Default(e.facts);
    }

    /** ap2 mode as the keeper's a2rule (and hmgapid's ap2_on) read it: the unit's default, then the owner's switch
     *  (settings/allow/no_wifi_ap2 off; settings/allow/wifi_ap2 on where the default is off). The keeper's fall
     *  back for one boot isn't the setting: it says so itself */
    static boolean ap2On(Engine e) {
        String d = ap2Default(e);
        if (d.equals("none") || allow(e, "no_wifi_ap2").isFile()) return false;
        return allow(e, "wifi_ap2").isFile() || d.equals("on");
    }

    @SuppressWarnings("unchecked")
    static Object value(Engine e, Settings.Spec s) {
        int c = s.store.indexOf(':');
        String kind = c < 0 ? s.store : s.store.substring(0, c), name = s.store.substring(c + 1);
        if ("allow".equals(kind)) {
            String also = ALSO.get(s.key);
            if (allow(e, name).isFile()) return true;
            if (also == null) return false;
            return also.startsWith("!") ? Boolean.FALSE.equals(e.hmgapi.get(also.substring(1))) : Boolean.TRUE.equals(e.hmgapi.get(also));
        }
        if ("safe".equals(s.store)) return Safe.on(e.data);
        if ("ap2".equals(s.store)) return ap2On(e);
        if ("file".equals(kind)) {
            try {
                File f = new File(e.data, "settings/" + name);
                return f.isFile() ? Engine.read(f).trim() : s.def;
            } catch (IOException x) {
                return s.def;
            }
        }
        Object v = e.hmgapi;
        for (String part : name.split("\\.")) {
            if (!(v instanceof Map)) return s.def;
            v = ((Map<String, Object>) v).get(part);
        }
        return v == null ? s.def : v;
    }

    /** v null: back to the default */
    @SuppressWarnings("unchecked")
    static void set(Engine e, Settings.Spec s, Object v) throws Exception {
        int c = s.store.indexOf(':');
        String kind = c < 0 ? s.store : s.store.substring(0, c), name = s.store.substring(c + 1);
        if ("safe".equals(kind)) {
            if (!Safe.set(e, Boolean.TRUE.equals(v))) throw new IOException("can't turn safe mode off: " + Safe.file(e.data) + " stays");
            return;
        }
        if ("ap2".equals(kind)) {   // as hmgapid allow wifi_ap2: one of the two files, or neither (the unit's default)
            String d = ap2Default(e);
            if (v != null && Boolean.TRUE.equals(v) && d.equals("none")) throw new IOException("this head unit has no Wi-Fi: the second hotspot stays off");
            File on = allow(e, "wifi_ap2"), off = allow(e, "no_wifi_ap2");
            on.getParentFile().mkdirs();
            if (v == null) {
                on.delete();
                off.delete();
            } else if (Boolean.TRUE.equals(v)) {
                off.delete();
                if (!on.isFile()) Engine.write(on, "");
                if (d.equals("off")) e.out.add("warning  not yet tested on this head unit type. If the second hotspot can't start, "
                        + "the car's own hotspot is used until the next restart.");
            } else {
                on.delete();
                if (!off.isFile()) Engine.write(off, "");
            }
            return;
        }
        if ("allow".equals(kind)) {
            File f = allow(e, name);
            if (Boolean.TRUE.equals(v)) {
                f.getParentFile().mkdirs();
                if (!f.isFile()) Engine.write(f, "");
                if ("home_wifi".equals(name) && !HomeWifi.clientIn(e)) e.out.add("note     the car's Wi-Fi client isn't on yet: "
                        + "apply the changes (hmgapid engine apply), then restart the head unit");
            } else {
                f.delete();
                String also = ALSO.get(s.key);
                if (also != null && e.hmgapi.containsKey(also.replace("!", ""))) {
                    e.hmgapi.remove(also.replace("!", ""));
                    saveJson(e);
                }
            }
            return;
        }
        if ("file".equals(kind)) {
            File f = new File(e.data, "settings/" + name);
            if (v == null) f.delete();
            else Engine.write(f, String.valueOf(v));
            return;
        }
        String[] parts = name.split("\\.");
        Map<String, Object> m = e.hmgapi;
        for (int i = 0; i < parts.length - 1; i++) {
            Object o = m.get(parts[i]);
            if (!(o instanceof Map)) {
                if (v == null) return;
                o = new LinkedHashMap<String, Object>();
                m.put(parts[i], o);
            }
            m = (Map<String, Object>) o;
        }
        if (v == null) m.remove(parts[parts.length - 1]);
        else m.put(parts[parts.length - 1], v);
        saveJson(e);
    }

    static void saveJson(Engine e) throws IOException {
        File lj = new File(e.data, "settings/hmgapi.json");
        lj.getParentFile().mkdirs();
        Engine.write(lj, Json.write(e.hmgapi));
    }
}
