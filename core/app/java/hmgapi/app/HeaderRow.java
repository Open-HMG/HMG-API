package hmgapi.app;

import android.content.Context;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * The main screen's header: the title's lines (the screen's name, HMG-API's version and car),
 * the status pills, the buttons. No text in it can take the others' room, or the screen's below
 * it. A plain row gives its first child all it asks for: at 1280x720 a long car name left the
 * status 0 px wide and pushed the buttons past the screen's edge, and 1.1.0's status, broken
 * after every letter, made the header as tall as the screen (#495). Here the buttons get the
 * width they need first, the title at most half of what's left, the pills the rest; the title's
 * first line stays one line, the others two at most, cut with "…" (the whole car name is in
 * Settings, Hook map). Tested by core/app/header-test.sh.
 */
final class HeaderRow extends LinearLayout {
    private final LinearLayout title;
    private final View actions;

    HeaderRow(Context c, LinearLayout title, View pills, View actions) {
        super(c);
        this.title = title;
        this.actions = actions;
        setOrientation(HORIZONTAL);
        setGravity(Gravity.CENTER_VERTICAL);
        for (int i = 0; i < title.getChildCount(); i++) {
            TextView t = (TextView) title.getChildAt(i);
            if (i == 0) t.setSingleLine(true);
            else t.setMaxLines(2);
            t.setEllipsize(TextUtils.TruncateAt.END);
        }
        addView(title, new LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT));
        addView(pills, new LayoutParams(0, LayoutParams.WRAP_CONTENT, 1));
        addView(actions, new LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT));
    }

    /** the most the title may take of a row room wide whose buttons need actions */
    static int titleMost(int room, int actions) {
        return Math.max(0, room - actions) / 2;
    }

    @Override
    protected void onMeasure(int ws, int hs) {
        if (MeasureSpec.getMode(ws) != MeasureSpec.UNSPECIFIED) {
            int room = Math.max(0, MeasureSpec.getSize(ws) - getPaddingLeft() - getPaddingRight());
            int free = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED);
            actions.measure(MeasureSpec.makeMeasureSpec(room, MeasureSpec.AT_MOST), free);
            title.measure(MeasureSpec.makeMeasureSpec(titleMost(room, actions.getMeasuredWidth()), MeasureSpec.AT_MOST), free);
            title.getLayoutParams().width = title.getMeasuredWidth();   // the field only: no new layout asked for
        }
        super.onMeasure(ws, hs);
    }
}
