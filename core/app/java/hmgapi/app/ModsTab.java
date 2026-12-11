package hmgapi.app;

import android.content.DialogInterface;
import android.view.View;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.Switch;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/**
 * Mods: every installed mod on the left with its state (green on, yellow a
 * conflict, red not loaded on this car or an error, grey off), and the chosen one on
 * the right: its switch, why it isn't running if it isn't, its settings (saved as
 * they change), its log
 * (HMG-API's log lines for it and its services' output), Remove.
 */
final class ModsTab {
    final MainActivity a;
    LinearLayout list, detail;
    List<Mod> mods = new ArrayList<Mod>();
    String chosen;
    int updates;   // public/updates.json's count (mods and HMG-API)

    static final class Mod {
        String id, name, version = "", description = "", authors = "", license = "", state, error;
        String update;   // a newer version in the catalogue or the mod's releases (public/updates.json), or null
        String updateRepo;   // the update is from this repo's releases (not the catalogue), or null
        String source = "", repo, choice, withdrawn;   // where its updates come from (catalogue, releases, off); a maintainer's withdrawal
        boolean listed;
        List<String> requires = new ArrayList<String>();
        boolean enabled, hasCode;
        List<String> services = new ArrayList<String>();
        /** optional "requires" entries: {id, what it adds (or "")} */
        List<String[]> optional = new ArrayList<String[]>();

        int color() {
            if (!enabled || "safe".equals(state)) return Ui.OFF;
            if ("conflict".equals(state)) return Ui.WARN;
            if ("error".equals(state) || "unsupported".equals(state)) return Ui.ERROR;
            return Ui.ACCENT;
        }

        String label() {
            if (!enabled) return "Off";
            if ("safe".equals(state) || MainActivity.safeMode()) return "On, held by safe mode";
            if ("conflict".equals(state)) return "Conflict";
            if ("error".equals(state)) return "Error";
            if ("unsupported".equals(state)) return "Not for this car";
            if (hasCode && "disabled".equals(state)) return "On, loads at the next restart";
            return "On";
        }
    }

    ModsTab(MainActivity a) {
        this.a = a;
    }

    View view() {
        LinearLayout root = Ui.row(a);
        root.setGravity(0);
        LinearLayout side = Ui.panel(Ui.column(a), 18);
        count = Ui.text(side, "Installed", 20, true, Ui.GREY);
        count.setPadding(Ui.dp(a, 6), 0, 0, Ui.dp(a, 8));
        list = Ui.scrolling(side, 1, LinearLayout.LayoutParams.MATCH_PARENT);
        root.addView(side, new LinearLayout.LayoutParams(Ui.dp(a, 600), LinearLayout.LayoutParams.MATCH_PARENT));
        LinearLayout right = Ui.panel(Ui.column(a), 0);
        detail = Ui.scrolling(right, 1, LinearLayout.LayoutParams.MATCH_PARENT);
        detail.setPadding(Ui.dp(a, 32), Ui.dp(a, 26), Ui.dp(a, 32), Ui.dp(a, 26));
        LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1);
        rl.leftMargin = Ui.dp(a, 22);
        root.addView(right, rl);
        Ui.text(list, "Loading…", 18, false, Ui.GREY);
        load();
        return root;
    }

    TextView count;

    void load() {
        new Ui.Job<List<Mod>>() {
            @Override
            List<Mod> work() throws Exception {
                JSONObject status = null;
                try {
                    status = new JSONObject(HmgApiStatus.json);
                } catch (Exception ignored) {
                    // hooks not running: states unknown
                }
                List<Mod> out = new ArrayList<Mod>();
                JSONObject up = null;
                try {
                    up = new JSONObject(UsbFolders.read(new java.io.File("/data/hmgapi/public/updates.json")));
                } catch (Exception ignored) {
                    // no check yet
                }
                updates = up == null ? 0 : up.optInt("count");
                JSONArray ups = up == null ? null : up.optJSONArray("mods");
                JSONObject srcs = up == null ? null : up.optJSONObject("sources");
                JSONArray wds = up == null ? null : up.optJSONArray("withdrawn");
                for (String line : Hmgapid.call("mods").output.split("\n")) {
                    String[] w = line.split("\t");
                    if (w.length < 2) continue;
                    Mod m = new Mod();
                    m.id = w[0];
                    m.name = m.id;
                    m.enabled = "enabled".equals(w[1].trim());
                    try {
                        JSONObject j = new JSONObject(Hmgapid.call("mod-file", m.id, "mod.json").output);
                        m.name = j.optString("name", m.id);
                        m.version = j.optString("version", "");
                        m.description = j.optString("description", "");
                        m.license = j.optString("license", "");
                        JSONArray au = j.optJSONArray("authors");
                        for (int i = 0; au != null && i < au.length(); i++) m.authors += (i > 0 ? ", " : "") + au.optString(i);
                        m.hasCode = j.has("hooks");
                        JSONArray rq = j.optJSONArray("requires");
                        for (int i = 0; rq != null && i < rq.length(); i++) {
                            Object o = rq.get(i);
                            String rid = o instanceof JSONObject ? ((JSONObject) o).optString("id") : String.valueOf(o).trim().split(" ")[0];
                            JSONObject r = o instanceof JSONObject ? (JSONObject) o : null;
                            if (r != null && r.optBoolean("optional")) m.optional.add(new String[] {rid, r.optString("adds", "")});
                            else m.requires.add(rid);
                        }
                        JSONArray sv = j.optJSONArray("services");
                        for (int i = 0; sv != null && i < sv.length(); i++) m.services.add(sv.getJSONObject(i).optString("name"));
                    } catch (Exception e) {
                        m.state = "error";
                        m.error = "its mod.json can't be read: " + e.getMessage();
                    }
                    JSONArray st = status == null ? null : status.optJSONArray("mods");
                    for (int i = 0; st != null && i < st.length(); i++) {
                        JSONObject s = st.getJSONObject(i);
                        if (!m.id.equals(s.optString("id"))) continue;
                        if (m.state == null) m.state = s.optString("state");
                        if (m.error == null && s.has("error")) m.error = s.optString("error");
                    }
                    for (int i = 0; ups != null && i < ups.length(); i++) {
                        JSONObject u = ups.getJSONObject(i);
                        if (!m.id.equals(u.optString("id")) || !m.version.equals(u.optString("installed"))) continue;
                        m.update = u.optString("version");
                        if ("release".equals(u.optString("source"))) m.updateRepo = u.optString("repo").replace("https://github.com/", "");
                    }
                    JSONObject src = srcs == null ? null : srcs.optJSONObject(m.id);
                    if (src != null) {
                        m.source = src.optString("source");
                        m.repo = src.has("repo") ? src.optString("repo") : null;
                        m.choice = src.has("choice") ? src.optString("choice") : null;
                        m.listed = src.optBoolean("listed");
                    }
                    for (int i = 0; wds != null && i < wds.length(); i++) {
                        JSONObject wo = wds.getJSONObject(i);
                        if (m.id.equals(wo.optString("id")) && m.version.equals(wo.optString("version"))) m.withdrawn = wo.optString("why");
                    }
                    out.add(m);
                }
                return out;
            }

            @Override
            void done(List<Mod> r, Exception e) {
                list.removeAllViews();
                if (e != null) {
                    Ui.text(list, "  " + Hmgapid.unreachable(e), 17, false, Ui.ERROR);
                    return;
                }
                mods = r;
                count.setText("Installed (" + r.size() + ")");
                if (r.isEmpty()) {
                    detail.removeAllViews();
                    Ui.title(detail, "No mods yet");
                    Ui.text(detail, "Get them in Get mods: from HMG-API's catalogue over home Wi-Fi, or from mod zips in "
                            + "HMGAPI/updates/ on a USB stick.", 19, false, Ui.GREY);
                    Ui.button(detail, "Get mods", true, new View.OnClickListener() {
                        @Override
                        public void onClick(View v) {
                            a.show(MainActivity.GET);
                        }
                    });
                    return;
                }
                if (chosen == null) chosen = r.get(0).id;
                drawList();
                for (Mod m : r) if (m.id.equals(chosen)) show(m);
            }
        }.start(a);
    }

    void drawList() {
        list.removeAllViews();
        for (final Mod m : mods) {
            LinearLayout row = Ui.row(a);
            boolean sel = m.id.equals(chosen);
            row.setBackground(Ui.cardBack(a, sel));
            row.setPadding(Ui.dp(a, 14), Ui.dp(a, 12), Ui.dp(a, 16), Ui.dp(a, 12));
            row.setMinimumHeight(Ui.dp(a, 92));
            row.addView(tile(m, 60));
            LinearLayout t = Ui.column(a);
            TextView name = Ui.text(t, m.name, 21, true, Ui.TEXT);
            name.setPadding(0, 0, 0, 0);
            name.setSingleLine(true);
            name.setEllipsize(android.text.TextUtils.TruncateAt.END);
            LinearLayout st = Ui.row(a);
            st.addView(Ui.dot(a, m.color(), 12));
            ((LinearLayout.LayoutParams) st.getChildAt(0).getLayoutParams()).setMargins(0, 0, Ui.dp(a, 10), 0);
            TextView sub = Ui.text(st, join(m.label(), m.update != null ? "update " + m.update : m.version), 18, false,
                    m.update != null ? Ui.GREEN : m.color() == Ui.ACCENT || m.color() == Ui.OFF ? Ui.GREY : m.color());
            sub.setPadding(0, 0, 0, 0);
            sub.setSingleLine(true);
            sub.setEllipsize(android.text.TextUtils.TruncateAt.END);
            t.addView(st);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1);
            tl.leftMargin = Ui.dp(a, 16);
            row.addView(t, tl);
            Switch on = Ui.style(new Switch(a));
            on.setChecked(m.enabled);
            on.setOnCheckedChangeListener(new CompoundButton.OnCheckedChangeListener() {
                @Override
                public void onCheckedChanged(CompoundButton b, boolean checked) {
                    toggle(m, checked);
                }
            });
            row.addView(on);
            row.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    a.saveThen(new Runnable() {
                        @Override
                        public void run() {
                            chosen = m.id;
                            drawList();
                            show(m);
                        }
                    });
                }
            });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.bottomMargin = Ui.dp(a, 10);
            list.addView(row, lp);
        }
    }

    /** the mod's tile: its first letter on a square tinted with its state's colour */
    TextView tile(Mod m, int size) {
        TextView t = new TextView(a);
        String n = m.name.trim();
        t.setText(n.isEmpty() ? "?" : n.substring(0, 1).toUpperCase(java.util.Locale.ROOT));
        Ui.size(t, size * 2 / 5);
        t.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        t.setGravity(android.view.Gravity.CENTER);
        int c = m.color();
        t.setTextColor(c == Ui.OFF ? Ui.GREY : c);
        t.setBackground(Ui.box(a, android.graphics.Color.argb(34, android.graphics.Color.red(c), android.graphics.Color.green(c),
                android.graphics.Color.blue(c)), android.graphics.Color.argb(90, android.graphics.Color.red(c),
                android.graphics.Color.green(c), android.graphics.Color.blue(c)), size / 4));
        t.setLayoutParams(new LinearLayout.LayoutParams(Ui.dp(a, size), Ui.dp(a, size)));
        return t;
    }

    /** the mod on or off (hmgapid enable/disable): takes effect with Apply, or at the restart for code */
    void toggle(final Mod m, final boolean checked) {
        if (checked == m.enabled) return;
        new Ui.Job<Hmgapid.Result>() {
            @Override
            Hmgapid.Result work() throws Exception {
                return Hmgapid.call(checked ? "enable" : "disable", m.id);
            }

            @Override
            void done(Hmgapid.Result r, Exception e) {
                if (e != null || r.code != 0) {
                    a.message("Couldn't switch " + m.name, e != null ? e.getMessage() : r.output.trim());
                    load();
                    return;
                }
                if (m.hasCode) a.needRestart();
                else a.refreshStatus();
                load();
            }
        }.start(a);
    }

    /** a box for something the owner should read first (an error, a conflict, a withdrawal) */
    TextView notice(String head, String text, int color) {
        TextView box = Ui.text(detail, head + "\n" + text, 19, false, Ui.TEXT);
        android.text.SpannableString sp = new android.text.SpannableString(box.getText());
        sp.setSpan(new android.text.style.StyleSpan(android.graphics.Typeface.BOLD), 0, head.length(), 0);
        sp.setSpan(new android.text.style.ForegroundColorSpan(color), 0, head.length(), 0);
        box.setText(sp);
        box.setBackground(Ui.box(a, android.graphics.Color.argb(28, android.graphics.Color.red(color), android.graphics.Color.green(color),
                android.graphics.Color.blue(color)), android.graphics.Color.argb(120, android.graphics.Color.red(color),
                android.graphics.Color.green(color), android.graphics.Color.blue(color)), 14));
        int p = Ui.dp(a, 18);
        box.setPadding(p, Ui.dp(a, 14), p, Ui.dp(a, 14));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(0, Ui.dp(a, 8), 0, Ui.dp(a, 8));
        box.setLayoutParams(lp);
        return box;
    }

    /**
     * The hook point limits the last engine plan gave for this mod (HookPlan.report: "hooks <id>
     * won't load: why", "hooks <id>: why" for a capped or idle point, "optional <id> runs without x").
     */
    static List<String> limits(String plan, String id) {
        List<String> out = new ArrayList<String>();
        if (plan == null) return out;
        for (String l : plan.split("\n")) {
            String t = l.replaceAll("^(hooks|optional) +", "$1 ");
            if (t.startsWith("hooks " + id + " won't load: ")) out.add("Won't load: " + t.substring(("hooks " + id + " won't load: ").length()));
            else if (t.startsWith("hooks " + id + ": ")) out.add(t.substring(("hooks " + id + ": ").length()));
            else if (t.startsWith("optional " + id + " runs without ")) out.add("Runs without " + t.substring(("optional " + id + " runs without ").length()));
        }
        return out;
    }

    void show(final Mod m) {
        a.form = null;
        detail.removeAllViews();
        LinearLayout head = Ui.row(a);
        head.addView(tile(m, 84));
        LinearLayout names = Ui.column(a);
        names.setPadding(Ui.dp(a, 22), 0, 0, 0);
        Ui.title(names, m.name);
        Ui.text(names, join(m.authors.isEmpty() ? null : "by " + m.authors, m.license), 18, false, Ui.GREY).setPadding(0, 0, 0, 0);
        head.addView(names, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        detail.addView(head);
        Ui.gap(detail, 16);
        LinearLayout stats = Ui.row(a);
        Ui.stat(stats, "State", m.label(), m.color() == Ui.OFF ? Ui.GREY : m.color() == Ui.ACCENT ? Ui.GREEN : m.color());
        Ui.stat(stats, "Version", m.version.isEmpty() ? "?" : m.update != null ? m.version + "  \u2192  " + m.update : m.version,
                m.update != null ? Ui.GREEN : Ui.TEXT);
        Ui.stat(stats, "Updates", "catalogue".equals(m.source) ? "Catalogue" : "releases".equals(m.source) ? "Its releases"
                : "off".equals(m.source) ? "Off" : m.listed ? "Catalogue" : "USB only", Ui.TEXT);
        Ui.stat(stats, "Runs", m.hasCode ? (m.services.isEmpty() ? "Code in apps" : "Code + service") : m.services.isEmpty() ? "Files only" : "Service",
                Ui.TEXT);
        detail.addView(stats);
        Ui.gap(detail, 8);
        if (m.enabled && m.color() != Ui.ACCENT && m.error != null) {
            detail.addView(notice(m.color() == Ui.WARN ? "Conflict" : "Not running", m.error, m.color()));
            if (m.color() == Ui.ERROR) {
                Ui.button(detail, "Make a Car Report", new View.OnClickListener() {
                    @Override
                    public void onClick(View v) {
                        a.show(MainActivity.REPORT);
                    }
                });
            }
        }
        List<String> lim = limits(MainActivity.lastPlan, m.id);
        if (!lim.isEmpty()) {
            StringBuilder b = new StringBuilder();
            for (String l : lim) b.append(b.length() > 0 ? "\n" : "").append(l);
            detail.addView(notice("Limited on this car", b.toString() + "\nHMG-API keeps a mod's hooks to the points its map allows "
                    + "here; the rest of the mod runs.", Ui.WARN));
        }
        if (!m.description.isEmpty()) Ui.text(detail, m.description, 19, false, Ui.TEXT);
        if (m.withdrawn != null) {
            detail.addView(notice("Withdrawn", "HMG-API's maintainers withdrew " + m.name + " " + m.version + ": " + m.withdrawn
                    + ". Update it, or turn it off until there's a fixed version.", Ui.WARN));
        }
        if (m.update != null) {
            Ui.text(detail, m.updateRepo != null ? "Version " + m.update + " is in " + m.updateRepo + "'s releases (signed by the same author; "
                    + "not reviewed for the catalogue)." : "Version " + m.update + " is in the catalogue.", 17, false, Ui.GREEN);
            Ui.button(detail, "Update to " + m.update, true, new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    CatalogFlow.start(a, java.util.Arrays.asList(m.id), true, new CatalogFlow.Done() {
                        @Override
                        public void installed(String output) {
                            a.message("Updated " + m.name, MainActivity.readable(output));
                            load();
                            a.plan();
                        }

                        @Override
                        public void failed(String output) {
                            a.message("Not updated", output);
                        }

                        @Override
                        void lost(String message) {
                            a.message("Still updating", message);
                            a.plan();   // waits for the engine, then shows what changed
                        }
                    });
                }
            });
        }
        if (!m.requires.isEmpty()) Ui.text(detail, "Needs " + join(m.requires.toArray(new String[0])).replace("  ·  ", ", "), 15, false, Ui.GREY);
        for (String[] o : m.optional) {   // mods it does more with: what each adds, and whether it's here
            Mod other = null;
            for (Mod x : mods) if (x.id.equals(o[0])) other = x;
            String state = other == null ? "not installed" : other.enabled ? "on" : "off";
            Ui.text(detail, "Works with " + (other == null ? o[0] : other.name) + " (" + state + ")"
                    + (o[1].isEmpty() ? "" : ": " + o[1]), 16, false, other != null && other.enabled ? Ui.TEXT : Ui.GREY);
        }
        if (m.listed || m.repo != null) updatesFrom(m);

        Ui.line(detail);
        Ui.heading(detail, "Settings");
        LinearLayout settings = Ui.column(a);   // filled when they're read: keeps its place above the log
        detail.addView(settings);
        a.form = new SettingsForm(a, settings, m.id, new Runnable() {
            @Override
            public void run() {
                a.refreshStatus();
            }
        });
        a.form.load();

        Ui.line(detail);
        Ui.heading(detail, "Log");
        final TextView log = Ui.mono(detail);
        log.setText("Loading…");
        new Ui.Job<String>() {
            @Override
            String work() throws Exception {
                StringBuilder s = new StringBuilder();
                for (String l : Hmgapid.call("log").output.split("\n")) {
                    int i = l.indexOf("[" + m.id + "] ");
                    if (i >= 0) s.append(LogsTab.time(l)).append("  ").append(l.substring(i + m.id.length() + 3)).append('\n');
                }
                for (String sv : m.services) {
                    Hmgapid.Result r = Hmgapid.call("service-log", m.id, sv);
                    if (r.code != 0) continue;
                    String[] ls = r.output.split("\n");
                    s.append("\n— service ").append(sv).append(" —\n");
                    for (int i = Math.max(0, ls.length - 40); i < ls.length; i++) s.append(ls[i]).append('\n');
                }
                return s.toString().trim();
            }

            @Override
            void done(String r, Exception e) {
                log.setText(e != null ? "Can't read the log: " + e.getMessage() : r.isEmpty() ? "Nothing logged yet." : tail(r, 120));
            }
        }.start(a);

        Ui.line(detail);
        Ui.button(detail, "Remove " + m.name, Ui.DANGER, new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                confirmRemove(m);
            }
        });
    }

    /** where the mod's updates come from: the catalogue, its own GitHub releases, or nowhere (engine update-source) */
    void updatesFrom(final Mod m) {
        Ui.line(detail);
        Ui.heading(detail, "Updates");
        String repo = m.repo == null ? null : m.repo.replace("https://github.com/", "");
        Ui.text(detail, "catalogue".equals(m.source) ? "From HMG-API's catalogue." + (repo != null ? " Its own releases (" + repo + ") can be followed instead, "
                + "for example to test a new version before it's listed." : "")
                : "releases".equals(m.source) ? "From " + repo + "'s releases on GitHub" + (m.listed ? ", instead of the catalogue." : ": it isn't in "
                + "the catalogue.") + " Only a release signed with the same author key as the installed version is offered."
                : "Off: HMG-API doesn't check for updates of " + m.name + ".", 16, false, Ui.GREY);
        LinearLayout row = Ui.row(a);
        if (m.listed && !"catalogue".equals(m.source)) source(row, m, "From the catalogue", "catalogue");
        if (repo != null && !"releases".equals(m.source)) source(row, m, "From its releases", "releases");
        if (!"off".equals(m.source)) source(row, m, "Don't check", "off");
        if (m.choice != null) source(row, m, "Default", "default");
        detail.addView(row);
    }

    private void source(LinearLayout row, final Mod m, String label, final String to) {
        Ui.button(row, label, new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                new Ui.Job<Hmgapid.Result>() {
                    @Override
                    Hmgapid.Result work() throws Exception {
                        return Hmgapid.call("engine", "update-source", m.id, to);
                    }

                    @Override
                    void done(Hmgapid.Result r, Exception e) {
                        if (e != null || r.code != 0) a.message("Not changed", e != null ? e.getMessage() : MainActivity.readable(r.output));
                        else android.widget.Toast.makeText(a, MainActivity.readable(r.output).trim(), android.widget.Toast.LENGTH_LONG).show();
                        load();
                    }
                }.start(a);
            }
        });
    }

    static String join(String... parts) {
        StringBuilder s = new StringBuilder();
        for (String p : parts) if (p != null && !p.isEmpty()) s.append(s.length() > 0 ? "  ·  " : "").append(p);
        return s.toString();
    }

    static String tail(String s, int lines) {
        String[] ls = s.split("\n");
        if (ls.length <= lines) return s;
        StringBuilder b = new StringBuilder();
        for (int i = ls.length - lines; i < ls.length; i++) b.append(ls[i]).append('\n');
        return b.toString().trim();
    }

    /** A mod off the head unit: its folder goes now; what it changed goes back to stock with the next apply. */
    void confirmRemove(final Mod m) {
        List<String> need = new ArrayList<String>();
        for (Mod o : mods) if (o.requires.contains(m.id)) need.add(o.name);
        new Ui.Ask(a)
                .setTitle("Remove " + m.name + "?")
                .setMessage((need.isEmpty() ? "" : join(need.toArray(new String[0])).replace("  ·  ", ", ") + (need.size() == 1 ? " needs" : " need")
                        + " it: " + (need.size() == 1 ? "it" : "they") + " won't load until it's installed again.\n\n")
                        + "Everything it changed goes back to stock when you apply the changes. Its settings are kept "
                        + "in case you install it again.")
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Remove", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int which) {
                        new Ui.Job<Hmgapid.Result>() {
                            @Override
                            Hmgapid.Result work() throws Exception {
                                return Hmgapid.call("engine", "remove", m.id);
                            }

                            @Override
                            void done(Hmgapid.Result r, Exception e) {
                                if (e != null || r.code != 0) {
                                    a.message("Couldn't remove " + m.name, e != null ? e.getMessage() : MainActivity.readable(r.output));
                                    return;
                                }
                                if (m.hasCode) a.needRestart();
                                else a.refreshStatus();
                                chosen = null;
                                load();
                            }
                        }.start(a);
                    }
                })
                .show();
    }
}
