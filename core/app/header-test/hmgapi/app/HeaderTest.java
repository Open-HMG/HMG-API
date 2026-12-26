package hmgapi.app;

import android.content.Context;
import android.text.TextUtils;
import android.view.View;
import android.view.View.MeasureSpec;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * The main screen's header measured at the head units' sizes, as MainActivity builds it (HeaderRow,
 * FitRow) and as it was before (a plain row), with sizes from Ui.dp at 240 dpi: 1 dp is a pixel.
 */
public class HeaderTest {
    static int fails;

    static void check(String what, boolean ok) {
        System.out.println((ok ? "ok    " : "FAIL  ") + what);
        if (!ok) fails++;
    }

    static final Context C = new Context();
    /** the main screen's room beside the rail and its padding (MainActivity: 104 + 2 + 2 * 32) */
    static int room(int screen) {
        return screen - 170;
    }

    static TextView text(LinearLayout in, String s, float size) {
        TextView t = new TextView(C);
        t.setText(s);
        t.setTextSize(size);
        in.addView(t);
        return t;
    }

    static LinearLayout button(LinearLayout in, String s, int right) {
        TextView t = text(in, s, 20);
        t.setPadding(24, 12, 24, 12);
        t.setMinHeight(64);
        ((LinearLayout.LayoutParams) t.getLayoutParams()).rightMargin = right;
        return in;
    }

    /** the header's parts and the row they're in */
    static final class Header {
        final LinearLayout title = new LinearLayout(C), actions = new LinearLayout(C), row;
        final LinearLayout pills;

        Header(boolean plain, String sub, String... status) {
            title.setOrientation(LinearLayout.VERTICAL);
            text(title, "Car Report", 28);
            text(title, sub, 18);
            pills = plain ? new LinearLayout(C) : new FitRow(C);
            pills.setPadding(28, 0, 12, 0);
            for (String s : status) {
                TextView t = text(pills, s, 18);
                t.setPadding(16 + 24, 8, 18, 8);   // its square and the gap after it
                if (!plain) t.setSingleLine(true);   // 1.1.0's status was plain text
                ((LinearLayout.LayoutParams) t.getLayoutParams()).rightMargin = 10;
            }
            button(button(actions, "Restart unit", 12), "Apply changes", 0);
            if (plain) {
                row = new LinearLayout(C);
                row.addView(title);
                row.addView(pills, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
                row.addView(actions);
            } else {
                row = new HeaderRow(C, title, pills, actions);
            }
        }

        /** measured as the screen's column does; how far right it reaches */
        int measure(int width, int height) {
            row.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(height, MeasureSpec.AT_MOST));
            return title.getMeasuredWidth() + pills.getMeasuredWidth() + actions.getMeasuredWidth();
        }
    }

    static String times(String s, int letters) {
        StringBuilder b = new StringBuilder();
        while (b.length() < letters) b.append(s);
        return b.substring(0, letters);
    }

    /** the two buttons' own width: their letters, padding and the gap between */
    static final int BUTTONS = 12 * 10 + 48 + 12 + 13 * 10 + 48;
    static final String RAY = "1.1.0  \u00b7  Kia K3, K8, Carnival, Sportage, Niro, Mohave, Seltos, Ray, Bongo III EV (KOR 260902)";
    static final String TUCSON = "2.0.0-alpha.1  \u00b7  Hyundai Tucson (and Hybrid, Plug-in Hybrid), Santa Cruz, Palisade 2023, Kona Electric "
            + "2022-23, Kona N, Elantra N, Venue (USA 260903)";
    /** what the pills say (MainActivity), and longer */
    static final String[] STATUS = { "In P", "Hooks on (map checked)", "12 mods' changes not applied", "Don't restart: ask for help first",
            "NEMESIS removed: HMG-API checked", "\ud6c5 \ucf1c\uc9d0 (\uc774 \ucc28\uc5d0\uc11c \ub9f5 \ud655\uc778\ub428), \ub2e4\uc2dc \uc2dc\uc791 \ud544\uc694", times("status ", 200) };

    public static void main(String[] a) {
        // the stand-ins give out the room as Android does: the header before the fix fails as it did on the car
        Header was = new Header(true, times("Kia K3, K8, ", 130), "Hooks on (map checked)");
        int end = was.measure(room(1280), 630);
        check("a plain row, as before, shows #495: status " + was.pills.getMeasuredWidth() + " px wide, the header " + was.row.getMeasuredHeight()
                + " px tall, its buttons end at " + end + " of " + room(1280), was.pills.getMeasuredWidth() == 0 && was.row.getMeasuredHeight() > 500 && end > room(1280));

        for (int screen : new int[] { 1024, 1280, 1920 }) {
            int width = room(screen), n = 0, tall = 0;
            String bad = null;
            for (String letters : new String[] { "Kia K3, K8, ", "\uae30\uc544 \ub808\uc774, ", "W" }) {
                for (int len = 0; len <= 400; len += len < 160 ? 1 : 20) {
                    for (String s : STATUS) {
                        Header h = new Header(false, times(letters, len), s, "In P", "Restart needed");
                        int right = h.measure(width, 630);
                        TextView first = (TextView) h.pills.getChildAt(0);
                        int want = (int) Math.ceil(first.getText().length() * 9f) + 58, left = h.pills.getMeasuredWidth() - 40 - 10;
                        String why = right > width ? "reaches " + right + " of " + width
                                : h.actions.getMeasuredWidth() != BUTTONS ? "buttons " + h.actions.getMeasuredWidth() + " px"
                                : h.row.getMeasuredHeight() > 100 ? h.row.getMeasuredHeight() + " px tall"
                                : first.getVisibility() != View.VISIBLE ? "status hidden"
                                : first.getMeasuredWidth() < Math.min(want, left) ? "status " + first.getMeasuredWidth() + " px" : null;
                        if (why != null && bad == null) bad = "[" + times(letters, len) + "] [" + s + "]: " + why;
                        tall = Math.max(tall, h.row.getMeasuredHeight());
                        n++;
                    }
                }
            }
            check(screen + " wide: " + n + " car names and statuses of every length, English and Korean: the header is never over 100 px tall (" + tall
                    + "), its buttons whole and on the screen, its first status shown" + (bad == null ? "" : ": " + bad), bad == null);
        }

        // real names: two lines at most, cut with "…"; a short one keeps its own width and the pills the rest
        for (String car : new String[] { RAY, TUCSON }) {
            Header h = new Header(false, car, STATUS[2], STATUS[1]);
            h.measure(room(1280), 630);
            TextView sub = (TextView) h.title.getChildAt(1);
            check("1280 wide, \"" + car + "\": " + sub.getLineCount() + " lines beside \"" + STATUS[2] + "\"", sub.getLineCount() == 2
                    && sub.cut == TextUtils.TruncateAt.END && h.pills.getChildAt(0).getMeasuredWidth() == STATUS[2].length() * 9 + 58);
        }
        Header h = new Header(false, "1.1.0  \u00b7  Kia EV6", STATUS[2], STATUS[1], "Restart needed");
        h.measure(room(1920), 630);
        check("a short car name takes only its width, the statuses the rest", h.title.getMeasuredWidth() == 17 * 9
                && h.pills.getMeasuredWidth() == room(1920) - 17 * 9 - BUTTONS && h.pills.getChildAt(1).getVisibility() == View.VISIBLE);
        h.measure(room(1280), 630);
        boolean hid = h.pills.getChildAt(0).getVisibility() == View.VISIBLE && h.pills.getChildAt(1).getVisibility() == View.GONE
                && h.pills.getChildAt(2).getVisibility() == View.VISIBLE;
        h.measure(room(1920), 630);
        check("a status after the first that doesn't fit whole is hidden, and back when there's room", hid && h.pills.getChildAt(1).getVisibility() == View.VISIBLE);

        check("the region in capitals, not a bracket in the car's name", MapLine.upRegion("Kia EV6 (usa 260903)").equals("Kia EV6 (USA 260903)")
                && MapLine.upRegion("Tucson (and Hybrid), Venue (usa 260903)").equals("Tucson (and Hybrid), Venue (USA 260903)")
                && MapLine.upRegion("Kia EV6").equals("Kia EV6"));

        System.out.println(fails == 0 ? "all header checks passed" : fails + " failed");
        System.exit(fails == 0 ? 0 : 1);
    }
}
