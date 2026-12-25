package android.widget;
import android.view.View; import java.util.*;
public class LinearLayout extends View {
    public static class LayoutParams { public static final int MATCH_PARENT=-1, WRAP_CONTENT=-2;
        public LayoutParams(int w,int h) {} public LayoutParams(int w,int h,float f) {} public void setMargins(int a,int b,int c,int d) {} }
    public final List<View> kids = new ArrayList<View>();
    public LinearLayout(android.content.Context c) { super(c); }
    public void addView(View v) { kids.add(v); } public void addView(View v, LayoutParams p) { kids.add(v); }
    public void removeView(View v) { kids.remove(v); } // as Android: a descendant that has the focus loses it during the call, and its listener runs then
    public void removeAllViews() { List<View> had = new ArrayList<View>(); focused(this, had); kids.clear();
        for (View v : had) { v.focused = false; if (v.focus != null) v.focus.onFocusChange(v, false); } }
    static void focused(LinearLayout l, List<View> out) { for (View v : l.kids) { if (v.focused) out.add(v); if (v instanceof LinearLayout) focused((LinearLayout) v, out); } }
    public int getChildCount() { return kids.size(); } public View getChildAt(int i) { return kids.get(i); }
    @Override public View findViewById(int i) { if (i == getId()) return this; for (View k : kids) { View f = k.findViewById(i); if (f != null) return f; } return null; }
}
