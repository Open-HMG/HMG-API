package hmgapi.app;
import android.app.Activity; import android.content.Context; import android.widget.*;
final class Ui {
    static final int GREY = 1, TEXT = 2, WARN = 3, ERROR = 4, GREEN = 5, LINE = 6;
    static LinearLayout column(Context c) { return new LinearLayout(c); }
    static LinearLayout row(Context c) { return new LinearLayout(c); }
    static TextView text(LinearLayout list, String s, int sp, boolean bold, int color) { TextView t = new TextView(null); t.setText(s); t.setTextColor(color); list.addView(t); return t; }
    static Switch switchRow(LinearLayout list, String label) { Switch s = new Switch(null); s.setText(label); list.addView(s); return s; }
    static int dp(Context c, int v) { return v; }
    static boolean narrow; static boolean narrow(Context c) { return narrow; }
    static RadioGroup segmented(Context c, String[] labels, String[] values, String chosen, boolean vertical) {
        RadioGroup g = new RadioGroup(c);
        for (int k = 0; k < labels.length; k++) { RadioButton b = new RadioButton(c); b.setId(k + 1); b.setTag(values[k]); g.addView(b); if (values[k].equals(chosen)) g.check(k + 1); }
        return g; }
    static EditText field(Context c, String hint) { return new EditText(c); }
    static final class Ask { static int shown; Ask(Activity a) {}
        Ask setTitle(String s) { return this; } Ask setMessage(String s) { FormTest.dialog = s; return this; }
        Ask setPositiveButton(String s, Object l) { return this; } void show() { shown++; } }
    abstract static class Job<T> { abstract T work() throws Exception; abstract void done(T result, Exception error);
        void start(Activity a) { Runnable j = new Runnable() { public void run() { T r = null; Exception e = null; try { r = work(); } catch (Exception x) { e = x; } done(r, e); } };
            if (later) jobs.add(j); else j.run(); } }
    /** jobs run later, as on a thread (later = true), when runJobs() says */
    static boolean later; static final java.util.List<Runnable> jobs = new java.util.ArrayList<Runnable>();
    static void runJobs() { while (!jobs.isEmpty()) jobs.remove(0).run(); }
}
