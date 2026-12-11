package hmgapi.app;

import android.content.Context;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.List;
import java.util.Map;

/**
 * An engine plan or apply, for the owner: its lines grouped (PlanLines) under headings, each
 * group with a count, the longest cut to a few lines.
 */
final class PlanView {
    private PlanView() {}

    static final int MOST = 8;   // lines shown per group; the rest as "and N more"

    static View view(Context c, String out) {
        LinearLayout col = Ui.column(c);
        boolean any = false;
        for (Map.Entry<String, List<String>> e : PlanLines.groups(out).entrySet()) {
            List<String> ls = e.getValue();
            if (ls.isEmpty()) continue;
            any = true;
            boolean warn = e.getKey().equals("Warnings");
            TextView h = Ui.text(col, e.getKey() + "  (" + ls.size() + ")", 20, true, warn ? Ui.WARN : Ui.GREEN);
            h.setPadding(0, Ui.dp(c, 10), 0, Ui.dp(c, 4));
            LinearLayout k = Ui.card(col);
            for (int i = 0; i < ls.size() && i < MOST; i++) {
                LinearLayout r = Ui.row(c);
                r.setGravity(android.view.Gravity.TOP);
                View d = Ui.dot(c, warn ? Ui.WARN : Ui.OFF, 10);
                ((LinearLayout.LayoutParams) d.getLayoutParams()).setMargins(0, Ui.dp(c, 12), Ui.dp(c, 12), 0);
                r.addView(d);
                Ui.text(r, ls.get(i), 18, false, Ui.TEXT);
                k.addView(r);
            }
            if (ls.size() > MOST) Ui.text(k, "and " + (ls.size() - MOST) + " more (Logs, install.log)", 18, false, Ui.GREY);
        }
        if (!any) Ui.text(col, "Nothing to show.", 19, false, Ui.GREY);
        return col;
    }

}
