package hmgapi.engine;

import java.io.File;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * The base state (#528): what HMG-API brings every car to at install, whether or not a mod asks.
 * Wi-Fi available on every car; HMG-API doesn't switch the radio on.
 *
 *   The hotspot available:  the stock hotspot feature live (the stock file where the build has one,
 *                           else HMG-API's own: Engine.features, "wifi": {"hotspot": true}). It makes
 *                           the stock Wi-Fi stack offer the hotspot (its settings page, the AP mode
 *                           the apps ask about); it doesn't power the radio by itself.
 *   The client available:   the android.hardware.wifi feature (and persist.wifi.state=3), as
 *                           "wifi": {"client": true} does. Feature only: nothing in the stock
 *                           software reads the property, and the client stays off until the owner
 *                           (or home Wi-Fi) turns it on, or the older software brings back a client
 *                           that was on before a restart (below).
 *
 * What the radio does at boot is the stock Wi-Fi service's, and there are two of them. Both act only
 * with the com.hkmc.software.wifi.module feature (their "Wi-Fi hardware" flag).
 *   Most builds: once Android is up it loads the driver for about a second to check the module and
 *     read its MAC address, then unloads it ("Load & Unload Driver to check module status"), unless a
 *     wireless CarPlay or Android Auto feature is on: then it starts the projection AP instead. It
 *     doesn't bring Android's own Wi-Fi client back.
 *   The older generic Hyundai and Kia software (the HMC and KMC builds: USA, CAN, KOR): no driver
 *     check outside factory mode. At BOOT_COMPLETED it turns the client back on if it was still on
 *     before the restart (wifi_on, and the android.hardware.wifi feature, which on these cars only the
 *     base state or a mod adds; a normal shutdown turns the client off first, Apply and restart or a
 *     power cut doesn't), and starts the projection AP only if it was on last time and a wireless
 *     feature is on.
 * So with no wireless mod the client and the AP are off after a start, except on the older software
 * when the client was still on before the restart. HMG-API doesn't power the radio itself: an AP or a
 * client nothing uses costs power and puts a network up for nothing, and the radio can't run the
 * client and the AP together.
 *
 * Not in it: the wireless CarPlay and Android Auto features. Without the wireless mod's apps they
 * show an option that doesn't work, so they stay with that mod (feature_flags), and with them the
 * stock projection AP at boot.
 *
 * The same changes mods ask for, as HMG-API's own change set (id "hmgapi", with home Wi-Fi's
 * client), so a mod asking the same changes nothing and an uninstall puts the stock bytes back.
 * On by default; hmgapi.json "base": false or the HMG-API app's switch (settings/allow/no_base_state,
 * through hmgapid allow) turns it off, with a warning in the plan. A unit without the Broadcom driver,
 * its firmware and hostapd in /system, or without the wifi.module feature (the stock Wi-Fi service
 * then treats it as having no Wi-Fi), is left alone.
 */
public final class BaseState {
    private BaseState() {}

    static final String OFF = "settings/allow/no_base_state";

    /** the owner's switch: on unless hmgapi.json "base": false or settings/allow/no_base_state */
    static boolean on(Engine e) {
        return on(e.data, e.hmgapi);
    }

    static boolean on(File data, Map<String, Object> hmgapi) {
        if (new File(data, OFF).isFile()) return false;
        return !(hmgapi != null && Boolean.FALSE.equals(hmgapi.get("base")));
    }

    /** for the mod loader in the zygote (hmgapi.hook.Mods): root "" and /data/hmgapi on the unit; see powersWifi(Engine) */
    public static boolean powersWifi(String root, Map<String, Object> hmgapi) {
        return on(new File(root + "/data/hmgapi"), hmgapi) && wifiHardware(root);
    }

    /** the stock Wi-Fi service's "Wi-Fi hardware" feature: without it the service treats the unit as having no Wi-Fi */
    static final String MODULE = "com.hkmc.software.wifi.module";

    /**
     * the Wi-Fi pieces the base state needs in /system: the Broadcom driver, its firmware, hostapd, and
     * the wifi.module feature (as SystemCheck's hmgapi.wifi.unpowered: the files ship with the build,
     * and one build serves several cars, so they alone don't prove a chip). No build's featurexml.cfg
     * deletes that feature, so its file is enough.
     */
    static boolean wifiHardware(String root) {
        return new File(root + "/system/wifi/bcmdhd.ko").isFile() && new File(root + "/system/wifi/fw_bcmdhd.bin").isFile()
                && new File(root + "/system/bin/hostapd").isFile() && declared(root, MODULE);
    }

    /**
     * a feature in /system/etc/permissions: its own file (where every build checked has wifi.module), else
     * any file that declares it, read as SystemCheck.Facts.features() does so the two can't disagree. The
     * zygote asks too (powersWifi), so the folder is read only when the file isn't there.
     */
    static boolean declared(String root, String feature) {
        File dir = new File(root + "/system/etc/permissions");
        if (new File(dir, feature + ".xml").isFile()) return true;
        File[] xs = dir.listFiles();
        if (xs == null) return false;
        for (File x : xs) {
            if (!x.getName().endsWith(".xml")) continue;
            try {
                if (SystemCheck.featureNames(Engine.read(x)).contains(feature)) return true;
            } catch (Exception ignored) {
                // unreadable file: its features don't count
            }
        }
        return false;
    }

    /** does the base state make Wi-Fi available on this unit (so hmgapi.wifi.unpowered meets hmgapi.wifi for every mod)? */
    static boolean powersWifi(Engine e) {
        return on(e) && wifiHardware(e.root);
    }

    /** a plan line saying why the base state isn't applied, or null when it is */
    static String why(Engine e) {
        if (!on(e)) return "WARNING: base state off (HMG-API app: Settings > Wi-Fi, or hmgapi.json \"base\": false): Wi-Fi stays as the car has it, so mods that need it may not work";
        if (!wifiHardware(e.root)) return "note     base state: no Wi-Fi driver, firmware or hostapd in /system, or no " + MODULE + " feature: Wi-Fi left as the car has it";
        return null;
    }

    /** HMG-API's own change set (id "hmgapi"): the base state and home Wi-Fi's client; null when it asks nothing */
    static Engine.Mod coreMod(Engine e) {
        boolean base = powersWifi(e), home = HomeWifi.on(e);
        if (!base && !home) return null;
        Engine.Mod m = new Engine.Mod();
        m.id = "hmgapi";
        m.dir = new File(e.stateDir, "core");
        m.dir.mkdirs();
        m.json = new LinkedHashMap<String, Object>();
        m.json.put("id", "hmgapi");
        Map<String, Object> wifi = new LinkedHashMap<String, Object>();
        if (base) wifi.put("hotspot", Boolean.TRUE);
        wifi.put("client", Boolean.TRUE);
        m.json.put("wifi", wifi);
        m.patches = new LinkedHashMap<String, Object>();
        m.version = Engine.HMGAPI_VERSION;
        m.set = "";
        return m;
    }
}
