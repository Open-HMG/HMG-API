package hmgapi.app;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;

/**
 * A row that shows only children that fit whole: one that doesn't fit is hidden, and later
 * (shorter) ones are still tried, so nothing is cut off mid-word ("Hooks on (map" at 1280).
 * Put the one that matters most first: it always shows, cut with "…" if the row is narrower than
 * it. Children it hid come back when there's room again. Tested by core/app/header-test.sh.
 */
final class FitRow extends LinearLayout {
    private final java.util.Set<View> hidden = new java.util.HashSet<View>();

    FitRow(Context c) {
        super(c);
        setOrientation(HORIZONTAL);
        setGravity(Gravity.CENTER_VERTICAL);
    }

    @Override
    protected void onMeasure(int ws, int hs) {
        if (MeasureSpec.getMode(ws) != MeasureSpec.UNSPECIFIED) {
            int room = MeasureSpec.getSize(ws) - getPaddingLeft() - getPaddingRight(), used = 0;
            int free = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED);
            boolean first = true;
            for (int i = 0; i < getChildCount(); i++) {
                View v = getChildAt(i);
                if (v.getVisibility() == GONE && !hidden.contains(v)) continue;   // gone for its own reasons
                v.measure(free, free);
                LayoutParams lp = (LayoutParams) v.getLayoutParams();
                int w = v.getMeasuredWidth() + lp.leftMargin + lp.rightMargin;
                boolean fits = first || used + w <= room;
                first = false;
                if (fits) used += w;
                if (fits && hidden.remove(v)) v.setVisibility(VISIBLE);
                else if (!fits && v.getVisibility() != GONE) {
                    hidden.add(v);
                    v.setVisibility(GONE);
                }
            }
        }
        super.onMeasure(ws, hs);
    }

    @Override
    public void removeAllViews() {
        hidden.clear();
        super.removeAllViews();
    }

    @Override
    public void removeView(View v) {
        hidden.remove(v);
        super.removeView(v);
    }
}
