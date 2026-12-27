package hmgapi.app;
import android.view.View; import android.widget.*; import org.json.*; import java.util.*;
public class FormTest {
    static String schema, dialog; static int profile; static Set<String> perKeys = new HashSet<String>();
    static JSONObject global = new JSONObject(); static JSONObject[] prof = { new JSONObject(), new JSONObject(), new JSONObject() };
    static List<String> sets = new ArrayList<String>();
    static int fails;
    /** >= -2: the car switches to it right after the next setting-get (a switch mid-save) */
    static int switchAfterGet = -9;
    /** an hmgapid from before #612 (still running after an update): setting-set takes only <id> <json> */
    static boolean oldDaemon; static List<Integer> words = new ArrayList<Integer>();
    static Hmgapid.Result engine(String... a) {
        try {
            if (a[0].equals("mod-file")) return new Hmgapid.Result(0, schema);
            if (a[0].equals("profile")) return new Hmgapid.Result(0, String.valueOf(profile));
            if (a[0].equals("setting-get")) { JSONObject o = new JSONObject(global.toString());
                if (profile >= 0) for (Iterator<String> k = prof[profile].keys(); k.hasNext();) { String x = k.next(); o.put(x, prof[profile].get(x)); }
                if (switchAfterGet >= -2) { profile = switchAfterGet; switchAfterGet = -9; }
                return new Hmgapid.Result(0, o.toString()); }
            if (a[0].equals("setting-set")) words.add(a.length);
            if (a[0].equals("setting-set") && oldDaemon && a.length > 3) return new Hmgapid.Result(13, "not allowed");
            if (a[0].equals("setting-set") && a.length > 3 && !perKeys.isEmpty() && Integer.parseInt(a[3]) != profile)
                return new Hmgapid.Result(3, "not saved: the car's driver profile changed");   // the engine, under its lock
            if (a[0].equals("setting-set")) { sets.add(a[2]); JSONObject v = new JSONObject(a[2]), g = new JSONObject(), p = new JSONObject();
                for (Iterator<String> k = v.keys(); k.hasNext();) { String x = k.next(); (perKeys.contains(x) && profile >= 0 ? p : g).put(x, v.get(x)); }
                global = g; if (profile >= 0) prof[profile] = p; return new Hmgapid.Result(0, "saved"); }
        } catch (Exception e) { throw new RuntimeException(e); }
        return new Hmgapid.Result(2, "unknown");
    }
    static void check(String what, boolean ok) { System.out.println((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; }
    static List<View> all(LinearLayout l, List<View> out) { for (View v : l.kids) { out.add(v); if (v instanceof LinearLayout) all((LinearLayout) v, out); } return out; }
    static <T> T nth(LinearLayout l, Class<T> c, int n) { for (View v : all(l, new ArrayList<View>())) if (c == v.getClass() && n-- == 0) return c.cast(v); return null; }
    static String last(LinearLayout l) { String s = null; for (View v : all(l, new ArrayList<View>())) if (v.getClass() == TextView.class) s = ((TextView) v).getText().toString(); return s; }
    static void reset() { global = new JSONObject(); prof = new JSONObject[] { new JSONObject(), new JSONObject(), new JSONObject() }; sets.clear(); perKeys.clear(); words.clear(); oldDaemon = false; dialog = null; Ui.Ask.shown = 0; }

    public static void main(String[] x) throws Exception {
        MainActivity a = new MainActivity();
        // 1: an emptied number goes back to its default; a command-only setting survives the save
        reset(); profile = -2;
        schema = "{\"schema\":2,\"settings\":[{\"key\":\"delay\",\"type\":\"number\",\"default\":10,\"applies\":\"restart\"},"
               + "{\"key\":\"server\",\"type\":\"text\",\"default\":\"d\",\"ui\":false},{\"key\":\"on\",\"type\":\"toggle\",\"default\":false}]}";
        global.put("delay", 25); global.put("server", "https://x");
        LinearLayout list = new LinearLayout(null);
        SettingsForm f = new SettingsForm(a, list, "m", null); f.load();
        EditText delay = nth(list, EditText.class, 0);
        check("number drawn with its value", "25".equals(delay.getText().toString()));
        delay.setText(""); delay.focus.onFocusChange(delay, false);
        check("one save", sets.size() == 1);
        check("emptied number left out (back to its default)", !global.has("delay"));
        check("command-only value kept", "https://x".equals(global.optString("server")));
        check("restart asked (25 -> default)", a.restarts == 1);
        nth(list, Switch.class, 0).setChecked(true);
        check("next save keeps the number at its default", !global.has("delay") && global.optBoolean("on") && "https://x".equals(global.optString("server")));
        check("no second restart", a.restarts == 1);
        check("no per-profile setting: setting-set <id> <json>, as every hmgapid takes", words.size() == 2 && words.get(0) == 3 && words.get(1) == 3);

        // 2: the driver switches profile while the form is open
        reset(); profile = 1; perKeys.add("vol");
        schema = "{\"schema\":2,\"settings\":[{\"key\":\"vol\",\"type\":\"number\",\"default\":5,\"scope\":\"profile\"},{\"key\":\"theme\",\"type\":\"toggle\",\"default\":false}]}";
        prof[1].put("vol", 20); prof[2].put("vol", 30);
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        check("profile 1's value shown", "20".equals(nth(list, EditText.class, 0).getText().toString()));
        profile = 2;
        nth(list, Switch.class, 0).setChecked(true);
        check("nothing saved across the switch", sets.isEmpty());
        check("profile 2's value shown now", "30".equals(nth(list, EditText.class, 0).getText().toString()));
        check("switch back to its saved state", !nth(list, Switch.class, 0).isChecked());
        check("says it wasn't saved: " + last(list), last(list) != null && last(list).startsWith("Not saved: the car switched to Profile 2"));
        check("no dialog (nothing waiting)", Ui.Ask.shown == 0);
        nth(list, Switch.class, 0).setChecked(true);
        check("a change after it saves", sets.size() == 1 && global.optBoolean("theme") && prof[2].optInt("vol", 0) == 30 && prof[1].optInt("vol", 0) == 20);
        check("form says Saved", last(list).startsWith("Saved."));

        // 2b: Apply waiting on an open field when the profile moved: told, then Apply can go on
        EditText vol = nth(list, EditText.class, 0); vol.setText("31"); profile = 1;
        final int[] ran = { 0 };
        Runnable next = new Runnable() { public void run() { ran[0]++; } };
        f.flush(next);
        check("Apply held, dialog shown", ran[0] == 0 && Ui.Ask.shown == 1 && dialog.startsWith("the car switched to Profile 1"));
        check("31 not saved into profile 1", prof[1].optInt("vol", 0) == 20 && prof[2].optInt("vol", 0) == 30);
        check("profile 1's value shown", "20".equals(nth(list, EditText.class, 0).getText().toString()));
        check("nothing unsaved after the reload", !f.unsaved());
        f.flush(next);
        check("Apply again goes on", ran[0] == 1);

        // 2c: the switch lands between setting-get and setting-set: the engine refuses, the form redraws
        reset(); profile = 1; perKeys.add("vol");
        prof[1].put("vol", 20); prof[2].put("vol", 30);
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        switchAfterGet = 2;
        nth(list, Switch.class, 0).setChecked(true);
        check("mid-save switch: nothing saved", sets.isEmpty() && prof[2].optInt("vol", 0) == 30 && !global.optBoolean("theme"));
        check("... profile 2's value shown now", "30".equals(nth(list, EditText.class, 0).getText().toString()));
        check("... says it: " + last(list), last(list).startsWith("Not saved: the car switched to Profile 2 while this was being saved"));
        nth(list, Switch.class, 0).setChecked(true);
        check("... a change after it saves, for profile 2", sets.size() == 1 && global.optBoolean("theme") && prof[2].optInt("vol", 0) == 30);

        // 2d: a field still has the focus when the switch redraws the form (Done, Apply or a tap
        // keep it there); jobs run later, as on the unit. Taking the views away saves again: that
        // save must not put the old profile's values into the new one
        reset(); profile = 1; perKeys.add("vol"); Ui.later = true;
        prof[1].put("vol", 20); prof[2].put("vol", 30);
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load(); Ui.runJobs();
        vol = nth(list, EditText.class, 0); vol.focused = true; vol.setText("22");
        profile = 2;
        nth(list, Switch.class, 0).setChecked(true); Ui.runJobs();
        check("focused field: profile 2 keeps 30", prof[2].optInt("vol", 0) == 30);
        check("focused field: profile 1 keeps 20", prof[1].optInt("vol", 0) == 20);
        check("focused field: nothing saved", sets.isEmpty());
        check("focused field: profile 2's value shown", "30".equals(nth(list, EditText.class, 0).getText().toString()));
        check("focused field: says it: " + last(list), last(list) != null && last(list).startsWith("Not saved: the car switched to Profile 2"));
        Ui.later = false;

        // 3: opened before the car said its profile, then it says one
        reset(); profile = -1; perKeys.add("vol");
        prof[0].put("vol", 7);
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        check("locked field shows the default", "5".equals(nth(list, EditText.class, 0).getText().toString()) && !nth(list, EditText.class, 0).isEnabled());
        profile = 0;
        nth(list, Switch.class, 0).setChecked(true);
        check("defaults not saved into Guest", sets.isEmpty());
        check("Guest's value shown, field open", "7".equals(nth(list, EditText.class, 0).getText().toString()) && nth(list, EditText.class, 0).isEnabled());
        check("says it: " + last(list), last(list).startsWith("Not saved: the car said it's on Guest"));

        // 2e: after an update, before the restart: the old hmgapid refuses the profile word (13)
        reset(); profile = 1; perKeys.add("vol"); oldDaemon = true;
        prof[1].put("vol", 20);
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        nth(list, Switch.class, 0).setChecked(true);
        check("old hmgapid: saved without the profile word", global.optBoolean("theme") && prof[1].optInt("vol", 0) == 20 && words.size() == 2 && words.get(0) == 4 && words.get(1) == 3);
        check("old hmgapid: form says Saved: " + last(list), last(list).startsWith("Saved."));
        // a hidden per-profile setting still sends the profile
        reset(); profile = 1; perKeys.add("vol");
        schema = "{\"schema\":2,\"settings\":[{\"key\":\"vol\",\"type\":\"number\",\"default\":5,\"scope\":\"profile\",\"ui\":false},{\"key\":\"theme\",\"type\":\"toggle\",\"default\":false}]}";
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        nth(list, Switch.class, 0).setChecked(true);
        check("hidden per-profile setting: profile sent", words.size() == 1 && words.get(0) == 4);

        // 4: "schema": 1 drawn as schema 1 (boolean is a toggle)
        reset(); profile = -2;
        schema = "{\"schema\":1,\"settings\":[{\"key\":\"b\",\"type\":\"boolean\",\"default\":true}]}";
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        check("schema 1 boolean is a switch", nth(list, Switch.class, 0) != null && nth(list, Switch.class, 0).isChecked() && nth(list, EditText.class, 0) == null);
        schema = "{\"settings\":[{\"key\":\"b\",\"type\":\"boolean\",\"default\":true}]}";
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        check("no schema: same", nth(list, Switch.class, 0) != null && nth(list, EditText.class, 0) == null);
        schema = "{\"schema\":2,\"settings\":[{\"key\":\"b\",\"type\":\"boolean\",\"default\":true}]}";
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        check("schema 2: boolean isn't a type (text)", nth(list, Switch.class, 0) == null && nth(list, EditText.class, 0) != null);

        // 5: a choice's options go beside its title only where they leave it room (#495: a title 24 px
        // wide on a 1280 px screen, a letter or two a line)
        check("three short options: beside the title at 1920, under it at 1280", SettingsForm.beside(3, 40, false) && !SettingsForm.beside(3, 40, true));
        check("On, Off: beside it on both", SettingsForm.beside(2, 5, false) && SettingsForm.beside(2, 5, true));
        check("five, or long ones: under it on both", !SettingsForm.beside(5, 10, false) && !SettingsForm.beside(2, 49, false) && !SettingsForm.beside(4, 12, true));
        check("a Korean letter counts for two", SettingsForm.wide("On") == 2 && SettingsForm.wide("\ucf1c\uc9d0") == 4 && SettingsForm.wide("5 \u2013 10\u2026") == 7);
        schema = "{\"schema\":2,\"settings\":[{\"key\":\"c\",\"title\":\"\ubaa8\ub4dc\",\"type\":\"choice\",\"options\":[{\"value\":\"1\",\"title\":\"\ucc28\ub7c9 \uc124\uc815 \ub530\ub974\uae30\"},{\"value\":\"2\",\"title\":\"\ud56d\uc0c1 \ucef4\ud3ec\ud2b8\"}]}]}";
        reset(); profile = -2; Ui.narrow = true;
        list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
        check("1280: two Korean options, 15 letters: under the title", list.kids.contains(nth(list, RadioGroup.class, 0)));
        reset(); profile = -2;
        schema = "{\"schema\":2,\"settings\":[{\"key\":\"c\",\"title\":\"Mode\",\"type\":\"choice\",\"options\":[{\"value\":\"1\",\"title\":\"Follow the car\"},{\"value\":\"2\",\"title\":\"Always comfort\"}]}]}";
        for (int k = 0; k < 2; k++) {
            Ui.narrow = k == 1;
            list = new LinearLayout(null); f = new SettingsForm(a, list, "m", null); f.load();
            boolean under = list.kids.contains(nth(list, RadioGroup.class, 0));
            check((k == 0 ? "1920: the form draws them beside the title" : "1280: ... under it"), under == (k == 1));
        }
        Ui.narrow = false;

        System.out.println(fails == 0 ? "all passed" : fails + " failed");
        System.exit(fails == 0 ? 0 : 1);
    }
}
