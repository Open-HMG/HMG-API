// SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
// SPDX-License-Identifier: AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception

package hmgapi.engine;

import java.io.File;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * The base state (#528): what HMG-API brings every car to at install, whether or not a mod asks.
 *
 *   Wi-Fi powered:          the stock hotspot feature live (the stock file where the build has one,
 *                           else HMG-API's own: Engine.features, "wifi": {"hotspot": true}). Without
 *                           it the unit never powers its Wi-Fi chip (Korean builds, the older generic
 *                           Kia and Hyundai builds).
 *   Wi-Fi client available: the android.hardware.wifi feature (and persist.wifi.state=3), as
 *                           "wifi": {"client": true} does. Feature only: nothing in the stock
 *                           software reads the property, and the client stays off until the owner
 *                           (or home Wi-Fi) turns it on.
 *
 * Not in it: the wireless CarPlay and Android Auto features. Without the wireless mod's apps they
 * show an option that doesn't work, so they stay with that mod (feature_flags).
 *
 * The same changes mods ask for, as HMG-API's own change set (id "hmgapi", with home Wi-Fi's
 * client), so a mod asking the same changes nothing and an uninstall puts the stock bytes back.
 * On by default; hmgapi.json "base": false or the HMG-API app's switch (settings/allow/no_base_state,
 * through hmgapid allow) turns it off, with a warning in the plan. A unit without the Broadcom driver, its firmware
 * and hostapd in /system has no Wi-Fi to bring up: the base state leaves Wi-Fi alone there.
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

    /** for the mod loader in the zygote (hmgapi.hook.Mods): root "" and /data/hmgapi on the unit */
    public static boolean powersWifi(String root, Map<String, Object> hmgapi) {
        return on(new File(root + "/data/hmgapi"), hmgapi) && wifiHardware(root);
    }

    /** the Wi-Fi pieces the base state needs in /system: the Broadcom driver, its firmware, hostapd */
    static boolean wifiHardware(String root) {
        return new File(root + "/system/wifi/bcmdhd.ko").isFile() && new File(root + "/system/wifi/fw_bcmdhd.bin").isFile()
                && new File(root + "/system/bin/hostapd").isFile();
    }

    /** does the base state power Wi-Fi on this unit (so hmgapi.wifi.unpowered meets hmgapi.wifi for every mod)? */
    static boolean powersWifi(Engine e) {
        return on(e) && wifiHardware(e.root);
    }

    /** a plan line saying why the base state isn't applied, or null when it is */
    static String why(Engine e) {
        if (!on(e)) return "WARNING: base state off (HMG-API app: Settings > Wi-Fi, or hmgapi.json \"base\": false): Wi-Fi stays as the car has it, so mods that need it may not work";
        if (!wifiHardware(e.root)) return "note     base state: no Wi-Fi driver, firmware or hostapd in /system, Wi-Fi left as the car has it";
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
