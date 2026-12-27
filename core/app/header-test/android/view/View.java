package android.view;
import android.content.Context;
/** a view that measures as Android's does (no drawing, no layout) */
public class View {
    public static final int VISIBLE = 0, GONE = 8;
    public static class MeasureSpec {
        public static final int UNSPECIFIED = 0, EXACTLY = 1 << 30, AT_MOST = 2 << 30, MASK = 3 << 30;
        public static int makeMeasureSpec(int size, int mode) { return (size & ~MASK) | mode; }
        public static int getMode(int s) { return s & MASK; }
        public static int getSize(int s) { return s & ~MASK; }
    }
    private int visibility, w, h; protected int left, top, right, bottom; private ViewGroup.LayoutParams params;
    public View(Context c) {}
    public int getVisibility() { return visibility; } public void setVisibility(int v) { visibility = v; }
    public void setPadding(int l, int t, int r, int b) { left = l; top = t; right = r; bottom = b; }
    public int getPaddingLeft() { return left; } public int getPaddingRight() { return right; }
    public ViewGroup.LayoutParams getLayoutParams() { return params; } public void setLayoutParams(ViewGroup.LayoutParams p) { params = p; }
    public int getMeasuredWidth() { return w; } public int getMeasuredHeight() { return h; }
    public final void measure(int ws, int hs) { onMeasure(ws, hs); }
    protected void onMeasure(int ws, int hs) { setMeasuredDimension(resolve(0, ws), resolve(0, hs)); }
    protected final void setMeasuredDimension(int w, int h) { this.w = w; this.h = h; }
    /** the size taken when "want" is wanted under a spec */
    public static int resolve(int want, int spec) {
        int mode = MeasureSpec.getMode(spec), size = MeasureSpec.getSize(spec);
        return mode == MeasureSpec.EXACTLY ? size : mode == MeasureSpec.AT_MOST ? Math.min(want, size) : want;
    }
}
