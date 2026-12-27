package hmgapi.engine;

import java.io.File;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.Map;
import java.util.Set;

/**
 * The USB port's mode. The car's own setting is persist.sys.usb.config=host,adb (/default.prop):
 * the port reads sticks and phones. adb over USB sets it to "adb": the port is then a device for a
 * computer, with its power off, and reads no stick and no phone (init.usb.rc), so no HMG-API
 * stick and no wired CarPlay or Android Auto either. The ADB mod does that on purpose and puts it
 * back; set by anything else it stays until someone does. Engineering Mode's "off" leaves "host",
 * which reads both too. What counts is the mode the port is in now (sys.usb.config): init copies
 * the setting to it, but it can be set by itself. Wired CarPlay's own modes (carplay...) have no adb.
 *
 *   engine usb-port          the setting, what it is now, and whether it can be put back
 *   engine usb-port reset    the car's own host,adb again, as the ADB mod's "ADB over USB" off does
 *
 * The reset only writes host,adb, and only when this unit's /default.prop says that's its own
 * value. Computer mode that the ADB mod or another mod asked for is that mod's: left alone.
 */
final class UsbPort {
    static final String KEY = "persist.sys.usb.config", LIVE = "sys.usb.config", STOCK = "host,adb";
    /** what the app looks for in a plan (PlanLines.USB_PORT, USB_RESET) */
    static final String SAID = "the USB port is in computer mode", RESET = "engine usb-port reset";

    /** the last step where neither NEMESIS Manager nor Engineering Mode has the switch */
    static final String HELP = "If neither has it, make a Car Report in HMG-API and ask for help at github.com/Open-HMG/HMG-API/issues";

    private UsbPort() {
    }

    static int run(Engine e, String[] args) throws Exception {
        String sub = args.length > 1 ? args[1] : "";
        if (!"".equals(sub) && !"reset".equals(sub) || args.length > 2) {
            e.out.add("usage: engine usb-port [reset]");
            return 2;
        }
        Set<String> on = new LinkedHashSet<String>();
        LiveState.mods(e, on);
        String held = heldBy(e, on);
        if ("reset".equals(sub)) {
            if (!computerMode(mode(e)) && !computerMode(setting(e))) {
                e.out.add("the USB port isn't in computer mode: nothing to do");
            } else if (held != null) {
                e.out.add("refused: the " + held + " mod has the USB port in computer mode. Turn its adb over USB off, or the mod, in HMG-API > Mods, then apply");
                return 1;
            } else if (!STOCK.equals(stock(e))) {
                e.out.add("refused: this head unit's own value couldn't be read as " + STOCK + " (/default.prop), so nothing was changed. "
                        + "Turn adb over USB off where it was turned on (NEMESIS Manager or Engineering Mode). " + HELP);
                return 1;
            } else {
                e.settingPut("prop/" + KEY, STOCK);
                if (computerMode(setting(e))) {
                    e.out.add("the USB port is still in computer mode: " + KEY + " didn't change");
                    return 1;
                }
                e.mirrors.put(LIVE, STOCK);   // after the output, as an apply does: it ends adb over USB
                // no "usb port ..." lines here: the port switches after this output, so "now" would be the old mode
                e.out.add("reset: the USB port goes back to " + STOCK + " and reads sticks and phones again. Unplug what's in it and plug it in again");
                return 0;
            }
        }
        for (Map.Entry<String, Object> x : describe(e).entrySet()) e.out.add("usb port " + x.getKey() + ": " + x.getValue());
        if (held != null) e.out.add("usb port held by: " + held);
        return 0;
    }

    /** the saved setting, or null (unset, or it can't be read) */
    static String setting(Engine e) {
        try {
            return e.settingGet("prop/" + KEY);
        } catch (Exception x) {
            return null;
        }
    }

    /**
     * the mode the port is in: the live one, else the saved setting. "none" is init on its way from
     * one mode to the next, so it says nothing.
     */
    static String mode(Engine e) {
        String live = e.getprop(LIVE);
        live = live == null ? "" : live.trim();
        return live.isEmpty() || "none".equals(live) ? setting(e) : live;
    }

    /** adb with no host: the port is a device for a computer */
    static boolean computerMode(String v) {
        String s = "," + (v == null ? "" : v.trim()) + ",";
        return s.contains(",adb,") && !s.contains(",host,");
    }

    /** this unit's own value, from its boot image's /default.prop, or null */
    static String stock(Engine e) {
        try {
            for (String l : Engine.read(new File(e.root + "/default.prop")).split("\n")) {
                if (l.startsWith(KEY + "=")) return l.substring(KEY.length() + 1).trim();
            }
        } catch (Exception x) {
            // no such file, or it can't be read
        }
        return null;
    }

    /**
     * The mod that has the port in computer mode: one whose applied change says so (also in safe
     * mode), or the ADB mod while it's on and not applied yet. A mod that applied host,adb (the ADB
     * mod with its adb over USB off) doesn't: something else set adb since, and an apply doesn't
     * put it back (the plan goes by what was applied).
     */
    @SuppressWarnings("unchecked")
    static String heldBy(Engine e, Set<String> on) {
        try {
            Object s = ((Map<String, Object>) e.loadState().get("settings")).get("prop/" + KEY);
            if (s instanceof Map) {
                Map<String, Object> m = (Map<String, Object>) s;
                return computerMode(String.valueOf(m.get("value"))) ? String.valueOf(m.get("mod")) : null;
            }
        } catch (Exception x) {
            // an unreadable state: the mods that are on still count
        }
        return on.contains("adb") ? "adb" : null;
    }

    /** for the Car Report: the setting, the live mode, the unit's own value */
    static Map<String, Object> describe(Engine e) {
        Map<String, Object> m = new LinkedHashMap<String, Object>();
        String v = setting(e), live = e.getprop(LIVE), stock = stock(e);
        m.put("setting", v == null ? "unset" : v);
        m.put("now", live == null ? "unset" : live);
        m.put("stock", stock == null ? "unknown" : stock);
        m.put("reads_sticks_and_phones", !computerMode(mode(e)));
        return m;
    }

    /** the port left in computer mode: no mod holds it there, and it isn't this unit's own setting */
    static boolean left(Engine e, Set<String> on) {
        String v = mode(e);
        return computerMode(v) && !v.equals(stock(e)) && heldBy(e, on) == null;
    }

    /** a scan found no stick (UsbUpdates): what to do when it's the port. The app has its banner only when left() */
    static String noStick(Engine e) {
        Set<String> on = new LinkedHashSet<String>();
        LiveState.mods(e, on);
        return left(e, on) ? "The USB port is in computer mode and can't read one: go back to HMG-API's main screen, "
                + "where the banner \"USB port in computer mode\" has the way out."
                : "If ADB over USB is on, the port is in computer mode and can't read a stick: turn it off in HMG-API (ADB mod) first.";
    }

    /** engine plan, apply and status: said when the port is left in computer mode */
    static void warning(Engine e, Set<String> on) {
        if (!left(e, on)) return;
        String v = setting(e);
        e.out.add("WARNING: " + SAID + " (" + (computerMode(v) ? KEY + "=" + v : LIVE + "=" + mode(e)) + ", adb over USB), so the car reads no USB stick and no phone "
                + "plugged into it: no HMG-API stick, no wired CarPlay or Android Auto. No mod asked for that, so something else left it that way. "
                + (STOCK.equals(stock(e)) ? "`" + RESET + "` puts the car's own setting back (" + STOCK + ")"
                        : "Turn adb over USB off where it was turned on (NEMESIS Manager or Engineering Mode). " + HELP));
    }
}
