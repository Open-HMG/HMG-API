package android.widget;
import android.content.Context; import android.view.View; import android.view.ViewGroup; import java.util.*;
/** a row or a column that hands out its room as Android's LinearLayout does (a column: no weights) */
public class LinearLayout extends View {
    public static final int HORIZONTAL = 0, VERTICAL = 1;
    public static class LayoutParams extends ViewGroup.LayoutParams { public float weight; public int leftMargin, topMargin, rightMargin, bottomMargin;
        public LayoutParams(int w, int h) { super(w, h); } public LayoutParams(int w, int h, float weight) { super(w, h); this.weight = weight; } }
    private final List<View> kids = new ArrayList<View>(); private int orientation;
    public LinearLayout(Context c) { super(c); }
    public void setOrientation(int o) { orientation = o; } public void setGravity(int g) {}
    public void addView(View v) { addView(v, v.getLayoutParams() != null ? v.getLayoutParams()
            : new LayoutParams(orientation == VERTICAL ? LayoutParams.MATCH_PARENT : LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)); }
    public void addView(View v, ViewGroup.LayoutParams p) { v.setLayoutParams(p); kids.add(v); }
    public void removeView(View v) { kids.remove(v); } public void removeAllViews() { kids.clear(); }
    public int getChildCount() { return kids.size(); } public View getChildAt(int i) { return kids.get(i); }

    /** ViewGroup.getChildMeasureSpec */
    static int childSpec(int spec, int used, int want) {
        int mode = MeasureSpec.getMode(spec), room = Math.max(0, MeasureSpec.getSize(spec) - used);
        if (want >= 0) return MeasureSpec.makeMeasureSpec(want, MeasureSpec.EXACTLY);
        if (mode == MeasureSpec.UNSPECIFIED) return MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED);
        return MeasureSpec.makeMeasureSpec(room, want == LayoutParams.MATCH_PARENT ? mode : MeasureSpec.AT_MOST);
    }

    @Override protected void onMeasure(int ws, int hs) {
        int across = left + right, down = top + bottom, total = orientation == VERTICAL ? down : across, most = 0;
        if (orientation == VERTICAL) {
            for (View v : kids) {
                if (v.getVisibility() == GONE) continue;
                LayoutParams p = (LayoutParams) v.getLayoutParams();
                int m = p.leftMargin + p.rightMargin;
                v.measure(childSpec(ws, across + m, p.width), childSpec(hs, total + p.topMargin + p.bottomMargin, p.height));
                total += v.getMeasuredHeight() + p.topMargin + p.bottomMargin;
                most = Math.max(most, v.getMeasuredWidth() + m);
            }
            setMeasuredDimension(resolve(most + across, ws), resolve(total, hs));
            return;
        }
        boolean exact = MeasureSpec.getMode(ws) == MeasureSpec.EXACTLY;
        int free = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED);
        float weights = 0;
        for (View v : kids) {
            if (v.getVisibility() == GONE) continue;
            LayoutParams p = (LayoutParams) v.getLayoutParams();
            int m = p.leftMargin + p.rightMargin;
            weights += p.weight;
            if (exact && p.width == 0 && p.weight > 0) {
                v.measure(free, free);   // for its baseline
                total += m;
                continue;
            }
            // after a child with a weight, all the row's room: the weighted ones are to give it back
            v.measure(childSpec(ws, across + m + (weights == 0 ? total - across : 0), p.width), childSpec(hs, down + p.topMargin + p.bottomMargin, p.height));
            total += v.getMeasuredWidth() + m;
        }
        int width = resolve(total, ws), rest = width - total;
        for (View v : kids) {
            if (v.getVisibility() == GONE) continue;
            LayoutParams p = (LayoutParams) v.getLayoutParams();
            if (p.weight > 0 && rest != 0) {
                int share = (int) (p.weight * rest / weights);
                rest -= share; weights -= p.weight;
                int w = p.width != 0 || !exact ? v.getMeasuredWidth() + share : share;
                v.measure(MeasureSpec.makeMeasureSpec(Math.max(0, w), MeasureSpec.EXACTLY), childSpec(hs, down + p.topMargin + p.bottomMargin, p.height));
            }
            most = Math.max(most, v.getMeasuredHeight() + p.topMargin + p.bottomMargin);
        }
        setMeasuredDimension(width, resolve(most + down, hs));
    }
}
