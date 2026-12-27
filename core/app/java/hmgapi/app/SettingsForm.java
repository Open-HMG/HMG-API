package hmgapi.app;

import android.app.Activity;
import android.graphics.Color;
import android.text.InputType;
import android.view.KeyEvent;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.RadioButton;
import android.widget.RadioGroup;
import android.widget.Switch;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One mod's settings, drawn from its settings.json (toggle, text, number, choice)
 * into a column (the Mods tab). Each change is saved as it's made (hmgapid
 * setting-set): a switch or choice at once, a text or number field when it loses
 * focus or Done is pressed, and anything still open when "Apply changes" runs or
 * the screen changes (flush). "Apply changes" then rebuilds what they affect.
 *
 * What each setting says about itself (docs/settings.md): "ui": false keeps it off the form
 * (the command only, hmgapid setting); "applies" says under it when a change takes effect,
 * and a "restart" change asks for one. A settings.json of schema 1 has neither: its settings
 * show unless private, with no such line.
 *
 * A setting with "scope": "profile" (the mod's author decides) belongs to the car's current
 * driver profile: it's marked as such, and saved for that profile. Until the car has said which
 * profile it's on, those show their defaults and can't be changed; on a car with no driver
 * profiles (hmgapid profile -2) they're one value for everyone. If the driver switches
 * profiles while the form is open, it doesn't save the old profile's values into the new one;
 * nor, opened before the car said its profile, the defaults it showed into the profile it then
 * said. Either way the change isn't saved: the form says so and draws itself again with the
 * new profile's values, so the owner can make the change there (or leave, Apply, etc.).
 *
 * Each save sends every value the mod has: the form's own over what setting-get says just
 * before, so a command-only setting ("ui": false, hmgapid setting set), a locked one and one
 * of another profile's aren't put back to their defaults (setting-set replaces the file).
 */
final class SettingsForm {
    private final Activity a;
    private final LinearLayout list;
    private final String id;
    private final Runnable saved;
    private final Map<String, View> inputs = new LinkedHashMap<String, View>();
    private final Map<String, String> types = new LinkedHashMap<String, String>();
    /** per-profile inputs drawn before the car said its profile: shown, never sent */
    private final java.util.Set<String> locked = new java.util.HashSet<String>();
    /** keys whose change takes a restart ("applies": "restart") */
    private final java.util.Set<String> restart = new java.util.HashSet<String>();
    /** those keys' values as last saved (or drawn), key by key: a field the form can't read
        (stored "" below) leaves the others, so saving one setting isn't a restart change */
    private JSONObject restartWas = new JSONObject();
    private TextView message;
    /** said under the form once it's drawn again (reload): why the last change isn't saved */
    private String notice;
    /** the values as last saved (or loaded); null until drawn */
    private String stored;
    /** the driver profile the values were read for (hmgapid profile; -1 not known) */
    private int profile = -1;
    /** does the form show a setting with "scope": "profile"? */
    private boolean perProfile;
    /** has the mod one at all, shown or not (its hidden per-profile values are sent back too)? */
    private boolean anyProfile;
    /** a setting-set is running / another is wanted after it */
    private boolean saving, again;
    /** what runs once the current values are saved (flush) */
    private final java.util.List<Runnable> after = new java.util.ArrayList<Runnable>();

    SettingsForm(Activity a, LinearLayout list, String id, Runnable saved) {
        this.a = a;
        this.list = list;
        this.id = id;
        this.saved = saved;
    }

    void load() {
        message = Ui.text(list, "Loading its settings…", 16, false, Ui.GREY);
        new Ui.Job<JSONObject[]>() {
            @Override
            JSONObject[] work() throws Exception {
                Hmgapid.Result s = Hmgapid.call("mod-file", id, "settings.json");
                if (s.code != 0) return null;
                profile = profileNow();
                String v = Hmgapid.call("setting-get", id).output.trim();
                return new JSONObject[] { new JSONObject(s.output), new JSONObject(v.isEmpty() ? "{}" : v) };
            }

            @Override
            void done(JSONObject[] r, Exception e) {
                if (e != null) {
                    message.setText("Can't read its settings: " + e.getMessage());
                    message.setTextColor(Ui.ERROR);
                    return;
                }
                JSONArray settings = r == null ? null : r[0].optJSONArray("settings");
                if (settings == null || settings.length() == 0) {
                    message.setText("No settings.");
                    return;
                }
                list.removeView(message);
                draw(settings, r[1], r[0].optInt("schema", 1) == 1);   // as the engine: none, or 1
            }
        }.start(a);
    }

    static final String[] PROFILES = { "Guest", "Profile 1", "Profile 2" };

    static String profileName(int p) {
        return p >= 0 && p < PROFILES.length ? PROFILES[p] : null;
    }

    static int profileNow() {
        try {
            return Integer.parseInt(Hmgapid.call("profile").output.trim());
        } catch (Exception e) {
            return -1;
        }
    }

    /**
     * shown on the form: "ui" true, or (schema 1) not private. A schema 1 list, object or json
     * is the command's only, as the engine reads it (hmgapi.engine.Settings): drawn as text,
     * a save turned the value into a string.
     */
    static boolean shown(JSONObject s, boolean v1) {
        if (s == null) return false;
        if (v1) {
            String t = s.optString("type", "text");
            if ("list".equals(t) || "object".equals(t) || "json".equals(t)) return false;
        }
        return s.has("ui") ? s.optBoolean("ui") : !s.optBoolean("private");
    }

    /**
     * A choice's options as {value, title} pairs. Schema 1 also took plain values, and one with
     * no "value" is left out (the engine reads them so too).
     */
    static java.util.List<String[]> options(JSONObject s) {
        java.util.List<String[]> out = new java.util.ArrayList<String[]>();
        JSONArray opts = s.optJSONArray("options");
        for (int k = 0; opts != null && k < opts.length(); k++) {
            JSONObject o = opts.optJSONObject(k);
            if (o != null && o.has("value") && !o.isNull("value")) {
                String v = o.optString("value");
                out.add(new String[] { v, o.optString("title", v) });
            } else if (o == null && opts.opt(k) instanceof String) {
                out.add(new String[] { opts.optString(k), opts.optString(k) });
            }
        }
        return out;
    }

    /**
     * A setting's type as the engine reads it (hmgapi.engine.Settings): schema 1 checked no
     * types, so its other names for a toggle and a number are those. Any other type is a text field.
     */
    static String typeOf(JSONObject s, boolean v1) {
        String t = s.optString("type", "text");
        if (!v1) return t;
        if ("boolean".equals(t) || "bool".equals(t)) return "toggle";
        if ("int".equals(t) || "integer".equals(t)) return "number";
        return t;
    }

    /**
     * Do a choice's n options (chars letters in all, wide()) go beside its title? Only where they
     * leave the title room: on a 1280 px screen the form is half as wide as on a 1920 one.
     */
    static boolean beside(int n, int chars, boolean narrow) {
        return narrow ? n <= 3 && chars <= 20 : n <= 4 && chars <= 48;
    }

    /** a label's length in Latin letters: a Korean, Japanese or Chinese one is about two wide */
    static int wide(String s) {
        int n = s.length();
        for (int i = 0; i < s.length(); i++) if (s.charAt(i) >= 0x1100 && !(s.charAt(i) >= 0x2000 && s.charAt(i) < 0x2e80)) n++;
        return n;
    }

    static String applies(String a) {
        if ("live".equals(a)) return "Takes effect at once.";
        if ("apply".equals(a)) return "Takes effect when you apply changes.";
        if ("restart".equals(a)) return "Takes effect after you apply changes and restart.";
        return null;   // schema 1: not said
    }

    private void draw(JSONArray settings, JSONObject values, boolean v1) {
        for (int i = 0; i < settings.length(); i++) {
            JSONObject s = settings.optJSONObject(i);
            if (s != null && "profile".equals(s.optString("scope"))) {
                anyProfile = true;
                if (shown(s, v1)) perProfile = true;
            }
        }
        if (perProfile && profile == -2) {
            Ui.text(list, "This car hasn't said which driver profile it's on since it started, so HMG-API treats it as having one: "
                    + "settings marked \u201cthis profile\u201d are the same for everyone.", 17, false, Ui.GREY);
        } else if (perProfile) {
            String name = profileName(profile);
            Ui.text(list, name != null
                    ? "Settings marked \u201cthis profile\u201d are " + name + "'s, the car's driver profile now; the others are for every profile."
                    : "Settings marked \u201cthis profile\u201d follow the car's driver profile. The car hasn't said which one yet, "
                    + "so they show their defaults and can't be changed until it does.", 17, false, Ui.GREY);
        }
        for (int i = 0; i < settings.length(); i++) {
            JSONObject s = settings.optJSONObject(i);
            if (!shown(s, v1)) continue;
            String key = s.optString("key"), type = typeOf(s, v1);
            java.util.List<String[]> opts = options(s);
            if (v1 && "choice".equals(type) && opts.isEmpty()) type = "text";   // as the engine reads it
            boolean mine = "profile".equals(s.optString("scope"));
            boolean locked = mine && profile == -1;   // no profile known yet (-2: none, one for everyone)
            if (locked) this.locked.add(key);
            if ("restart".equals(s.optString("applies"))) restart.add(key);
            String title = s.optString("title", key) + (mine ? " \u00b7 this profile" : "");
            Object value = values.has(key) ? values.opt(key) : s.opt("default");
            if ("toggle".equals(type)) {
                Switch sw = Ui.switchRow(list, title);
                sw.setChecked(Boolean.TRUE.equals(value) || "true".equals(String.valueOf(value)));
                sw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
                    @Override
                    public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                        save();
                    }
                });
                sw.setEnabled(!locked);
                inputs.put(key, sw);
            } else if ("choice".equals(type)) {
                // a segmented control: the choices side by side (up to 4 short ones, beside the title), else stacked
                int n = opts.size();
                String[] labels = new String[n], vals = new String[n];
                int chars = 0;
                for (int k = 0; k < n; k++) {
                    vals[k] = opts.get(k)[0];
                    labels[k] = opts.get(k)[1];
                    chars += wide(labels[k]);
                }
                // beside the title only when they fit there: long labels squeeze the title to nothing
                boolean side = beside(n, chars, Ui.narrow(a));
                LinearLayout holder = side ? Ui.row(a) : list;
                TextView head = Ui.text(side ? holder : list, title, 19, false, Ui.TEXT);
                if (side) head.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
                RadioGroup g = Ui.segmented(a, labels, vals, String.valueOf(value), !side);
                g.setOnCheckedChangeListener(new RadioGroup.OnCheckedChangeListener() {
                    @Override
                    public void onCheckedChanged(RadioGroup group, int checked) {
                        save();
                    }
                });
                if (side) {
                    holder.addView(g);
                    holder.setPadding(0, Ui.dp(a, 8), 0, Ui.dp(a, 8));
                    list.addView(holder);
                } else {
                    list.addView(g);
                }
                for (int k = 0; locked && k < g.getChildCount(); k++) g.getChildAt(k).setEnabled(false);
                inputs.put(key, g);
            } else {
                Ui.text(list, title, 19, false, Ui.TEXT);
                EditText t = Ui.field(a, "");
                t.setText(value == null || value == JSONObject.NULL ? "" : String.valueOf(value));
                t.setImeOptions(EditorInfo.IME_ACTION_DONE);
                if ("number".equals(type)) t.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_SIGNED);
                t.setOnFocusChangeListener(new View.OnFocusChangeListener() {
                    @Override
                    public void onFocusChange(View v, boolean has) {
                        if (!has) save();
                    }
                });
                t.setOnEditorActionListener(new TextView.OnEditorActionListener() {
                    @Override
                    public boolean onEditorAction(TextView v, int action, KeyEvent ev) {
                        save();
                        return false;   // the keyboard still closes
                    }
                });
                t.setEnabled(!locked);
                list.addView(t);
                inputs.put(key, t);
            }
            types.put(key, type);
            if (s.optString("description").length() > 0) Ui.text(list, s.optString("description"), 17, false, Ui.GREY);
            if (s.optString("warning").length() > 0) Ui.text(list, s.optString("warning"), 17, false, Ui.WARN);
            String when = applies(s.optString("applies"));
            if (when != null) Ui.text(list, when, 16, false, Ui.GREY);
            View rule = new View(a);   // a line under each setting, as in the design
            rule.setBackgroundColor(Ui.LINE);
            LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Math.max(1, Ui.dp(a, 2)));
            rl.setMargins(0, Ui.dp(a, 6), 0, Ui.dp(a, 6));
            list.addView(rule, rl);
        }
        message = Ui.text(list, "Changes are saved as you make them. Apply changes (top) puts them on the head unit.",
                16, false, Ui.GREY);
        if (notice != null) {
            message.setText("Not saved: " + notice);
            message.setTextColor(Ui.ERROR);
            notice = null;
        }
        try {
            stored = values().toString();
        } catch (Exception e) {
            stored = "";   // a stored value the form can't show: the first change saves them all
        }
        for (String k : restart) {
            try {
                Object v = valueOf(k);
                if (v != null) restartWas.put(k, v);
            } catch (Exception e) {
                // that one's unreadable: a value saved for it later is a change
            }
        }
    }

    /** Are there edits not saved yet (a text field still open)? */
    boolean unsaved() {
        if (stored == null) return false;
        try {
            return !values().toString().equals(stored);
        } catch (Exception e) {
            return true;   // not a number: shown by save()
        }
    }

    /**
     * Saves what's not saved yet, then runs next (on the UI thread). Nothing to save:
     * next runs now. Can't save (not a number, hmgapid refused): the reason is shown
     * by the field and next doesn't run. True: something is being saved (next runs after
     * it, and the saved callback is left to next's caller).
     */
    boolean flush(Runnable next) {
        if (!saving && !unsaved()) {
            if (next != null) next.run();
            return false;
        }
        if (next != null) after.add(next);
        save();
        return true;
    }

    /** the form's own values: locked inputs (their defaults, shown only) left out */
    private JSONObject values() throws Exception {
        JSONObject out = new JSONObject();
        for (String k : inputs.keySet()) {
            if (locked.contains(k)) continue;
            Object v = valueOf(k);
            if (v != null) out.put(k, v);
        }
        return out;
    }

    /** one input's value as saved (null: none, a choice with nothing picked or an empty number) */
    private Object valueOf(String key) throws Exception {
        String type = types.get(key);
        View v = inputs.get(key);
        if ("toggle".equals(type)) return ((Switch) v).isChecked();
        if ("choice".equals(type)) {
            RadioGroup g = (RadioGroup) v;
            View sel = g.findViewById(g.getCheckedRadioButtonId());
            return sel != null ? sel.getTag() : null;
        }
        if ("number".equals(type)) {
            String t = ((EditText) v).getText().toString().trim();
            try {
                return t.isEmpty() ? null : (Object) Long.parseLong(t);
            } catch (NumberFormatException x) {
                throw new Exception("\"" + t + "\" isn't a whole number");
            }
        }
        return ((EditText) v).getText().toString();
    }

    /** One setting-set at a time, each with all the current values; a change while one runs saves again after it. */
    private void save() {
        if (stored == null) return;   // still drawing: the initial values aren't changes
        if (saving) {
            again = true;
            return;
        }
        final JSONObject out;
        try {
            out = values();
        } catch (Exception e) {
            fail(e.getMessage());
            return;
        }
        if (out.toString().equals(stored)) {
            done();
            return;
        }
        saving = true;
        // what this save is for, fixed now: reload() changes these while the job runs
        final boolean forProfile = perProfile, sendProfile = anyProfile;
        final int readFor = profile;
        final java.util.Set<String> mine = new java.util.HashSet<String>(inputs.keySet());
        mine.removeAll(locked);
        message.setText("Saving…");
        message.setTextColor(Ui.GREY);
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                int now = profileNow();
                if (forProfile && now != readFor && profileName(now) != null) {
                    // the driver switched: these are the old profile's values. Or the car said its profile
                    // after this opened: the per-profile ones shown are only the defaults
                    throw new Moved((profileName(readFor) != null
                            ? "the car switched to " + profileName(now) + " while this was open. "
                            : "the car said it's on " + profileName(now) + " after this was opened. ")
                            + profileName(now) + "'s settings are shown now; make the change again if you still want it.");
                }
                // every value the mod has, the form's over them: setting-set replaces the file
                Hmgapid.Result got = Hmgapid.call("setting-get", id);
                if (got.code != 0) throw new Exception("can't read its settings: " + got.output.trim());
                String g = got.output.trim();
                JSONObject send = new JSONObject(g.isEmpty() ? "{}" : g);
                // the form's own keys go first: one it leaves out (an emptied number, a choice with
                // nothing picked) goes back to its default, as before, not to the value it had
                for (String k : mine) send.remove(k);
                java.util.Iterator<String> ks = out.keys();
                while (ks.hasNext()) {
                    String k = ks.next();
                    send.put(k, out.get(k));
                }
                // with the profile those were read for, for a mod with per-profile settings: a switch
                // since then is refused under the engine's lock (3), not saved into the new profile.
                // Others keep the two-word form every hmgapid takes
                Hmgapid.Result r = sendProfile ? Hmgapid.call("setting-set", id, send.toString(), String.valueOf(now))
                        : Hmgapid.call("setting-set", id, send.toString());
                // an hmgapid from before an update (it runs until the restart) refuses the profile
                // word (13): save as it takes it, the check above being the one it has
                if (sendProfile && r.code == 13) r = Hmgapid.call("setting-set", id, send.toString());
                if (r.code == 3) {
                    String to = profileName(profileNow());
                    throw new Moved(to != null
                            ? "the car switched to " + to + " while this was being saved. " + to
                              + "'s settings are shown now; make the change again if you still want it."
                            : r.output.trim());
                }
                return r;
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                saving = false;
                if (e != null || r.code != 0) {
                    again = false;
                    fail(e != null ? e.getMessage() : r.output.trim());
                    if (e instanceof Moved) reload(e.getMessage());   // else every later save is refused the same way
                    return;
                }
                boolean reboot = false;
                for (String k : restart) {
                    if (!String.valueOf(restartWas.opt(k)).equals(String.valueOf(out.opt(k)))) reboot = true;
                    restartWas.remove(k);
                    if (out.opt(k) != null) {
                        try {
                            restartWas.put(k, out.opt(k));
                        } catch (Exception x) {
                            // a JSON value: put doesn't refuse it
                        }
                    }
                }
                if (reboot && a instanceof MainActivity) ((MainActivity) a).needRestart();
                stored = out.toString();
                if (again) {
                    again = false;
                    save();
                    return;
                }
                message.setText("Saved. Apply changes (top) to put it on the head unit.");
                message.setTextColor(Ui.GREEN);
                if (saved != null && after.isEmpty()) saved.run();   // someone waiting (Apply) checks for itself
                SettingsForm.this.done();
            }
        }.start(a);
    }

    /** the profile changed under the form: what it shows isn't that profile's (save) */
    static final class Moved extends Exception {
        Moved(String why) {
            super(why);
        }
    }

    /**
     * Draws the form again from what the engine has now (the current profile's values), saying
     * why under it. Until it's drawn nothing is unsaved, so Apply or leaving isn't held up.
     */
    private void reload(String why) {
        inputs.clear();
        types.clear();
        locked.clear();
        restart.clear();
        restartWas = new JSONObject();
        stored = null;
        profile = -1;
        perProfile = false;
        anyProfile = false;
        again = false;
        notice = why;
        // only now: taking the views away takes the focus from a field, and Android calls its
        // listener then; with stored null that save() returns at once, where before it saved the
        // old profile's values (perProfile already false, so unchecked) into the new profile
        list.removeAllViews();   // the column is the form's alone (ModsTab)
        load();
    }

    private void done() {
        java.util.List<Runnable> run = new java.util.ArrayList<Runnable>(after);
        after.clear();
        for (Runnable n : run) n.run();
    }

    private void fail(String why) {
        boolean waiting = !after.isEmpty();   // Apply (or leaving) was waiting: say so out loud, and it doesn't go on
        after.clear();
        message.setText("Not saved: " + why);
        message.setTextColor(Ui.ERROR);
        if (waiting && !a.isFinishing()) {
            new Ui.Ask(a).setTitle("A setting isn't saved").setMessage(why)
                    .setPositiveButton("OK", null).show();
        }
    }
}
