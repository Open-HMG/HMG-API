package hmgapi.app;

import android.content.Context;
import android.widget.LinearLayout;
import android.widget.Switch;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/**
 * The owner's OK for a mod's car commands (mod.json "vehicle": {"commands": [...]}), asked in the
 * app only: at "Apply these changes?" for every turned-on mod's command that has no answer yet (a
 * new mod, or an update that lists a new command), and in the Mods tab at any time. The vehicle
 * service refuses a command without one and never opens anything on screen, so no question can
 * come up while the car is driven or over the reverse view. Kept per mod and command as
 * hmgapid allow cmd.<mod>.<command> (allowed) or nocmd.<mod>.<command> (not); over adb the same
 * switches, or hmgapi-mod install --adb --allow-commands. trust_commands on: every mod's are allowed.
 */
final class CommandOk {
    private CommandOk() {}

    static final String[][] WHAT = {
        { "charge_door", "open and close the charge door" },
        { "seat_heat", "turn seat heating up or down" },
        { "seat_vent", "turn seat ventilation up or down" },
        { "wheel_heat", "turn the steering wheel heat on" },
        { "conditioning", "start battery conditioning" },
        { "conditioning_setting", "turn the Battery Conditioning setting on or off" },
        { "ambient_light", "change the ambient light" },
        { "guide_lines", "turn the parking guide lines on or off" },
        { "rear_camera", "show the rear camera" },
        { "startup_notice", "dismiss the startup notice" },
    };

    /** what a command does, in words ("use <command>" for one this app doesn't know) */
    static String what(String cmd) {
        for (String[] w : WHAT) if (w[0].equals(cmd)) return w[1];
        return "use " + cmd;
    }

    /** a command waiting for the owner's answer: the mod, its name, the command */
    static final class Pending {
        final String mod, name, cmd;

        Pending(String mod, String name, String cmd) {
            this.mod = mod;
            this.name = name;
            this.cmd = cmd;
        }
    }

    /** whether every mod's commands are allowed (Settings, Vehicle: trust_commands) */
    static boolean trusted() throws Exception {
        return "on".equals(Hmgapid.call("allow", "trust_commands").output.trim());
    }

    /** "allowed", "not allowed", or null (not answered yet) */
    static String answer(String mod, String cmd) throws Exception {
        if ("on".equals(Hmgapid.call("allow", "nocmd." + mod + "." + cmd).output.trim())) return "not allowed";
        return "on".equals(Hmgapid.call("allow", "cmd." + mod + "." + cmd).output.trim()) ? "allowed" : null;
    }

    /** the turned-on mods' commands with no answer (none while trust_commands is on); off the main thread */
    static List<Pending> pending() throws Exception {
        List<Pending> out = new ArrayList<Pending>();
        if (trusted()) return out;
        for (String line : Hmgapid.call("mods").output.split("\n")) {
            String[] f = line.trim().split("\t");
            if (f.length < 2 || !"enabled".equals(f[1])) continue;
            JSONObject j;
            try {
                j = new JSONObject(Hmgapid.call("mod-file", f[0], "mod.json").output);
            } catch (Exception e) {
                continue;   // a mod.json that can't be read: the Mods tab says so
            }
            JSONObject veh = j.optJSONObject("vehicle");
            JSONArray cm = veh == null ? null : veh.optJSONArray("commands");
            for (int i = 0; cm != null && i < cm.length(); i++) {
                String c = cm.optString(i);
                if (!c.matches("[a-z0-9_]+")) continue;
                if (answer(f[0], c) == null) out.add(new Pending(f[0], j.optString("name", f[0]), c));
            }
        }
        return out;
    }

    /**
     * Stored with two allow calls (the other answer off, this one on); null when both went through,
     * else what went wrong. Off the main thread.
     */
    static String set(String mod, String cmd, boolean yes) {
        try {
            Hmgapid.Result r = Hmgapid.call("allow", (yes ? "nocmd." : "cmd.") + mod + "." + cmd, "off");
            if (r.code == 0) r = Hmgapid.call("allow", (yes ? "cmd." : "nocmd.") + mod + "." + cmd, "on");
            return r.code == 0 ? null : r.output.trim();
        } catch (Exception e) {
            android.util.Log.w(UsbFolders.TAG, "app: a car command's answer not saved: " + e);   // hmgapid unreachable (I/O)
            return Hmgapid.unreachable(e);
        }
    }

    /**
     * The part of "Apply these changes?" that asks: a switch per command, on to start with (the
     * owner chose to install the mod; switching one off refuses it). Returns the switches, in the
     * order of pending.
     */
    static List<Switch> section(Context c, LinearLayout into, List<Pending> pending) {
        List<Switch> out = new ArrayList<Switch>();
        Ui.gap(into, 12);
        Ui.text(into, pending.size() == 1 ? "A car command to allow" : "Car commands to allow", 21, true, Ui.TEXT);
        Ui.text(into, "Mods use these through the car's own services. Switch off any you don't want: the mod is refused it. "
                + "You can change them later in Mods.", 17, false, Ui.GREY);
        for (Pending p : pending) {
            Switch sw = Ui.switchRow(into, p.name + ": " + what(p.cmd));
            sw.setChecked(true);
            sw.setContentDescription("Allow " + p.name + " to " + what(p.cmd));
            out.add(sw);
        }
        return out;
    }

    /** the answers from section's switches; null when all were kept, else what went wrong. Off the main thread. */
    static String keep(List<Pending> pending, boolean[] yes) {
        for (int i = 0; i < pending.size(); i++) {
            String why = set(pending.get(i).mod, pending.get(i).cmd, yes[i]);
            if (why != null) return pending.get(i).name + ", " + pending.get(i).cmd + ": " + (why.isEmpty() ? "not saved" : why);
        }
        return null;
    }
}
