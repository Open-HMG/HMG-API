package android.widget;
import android.view.View; import java.util.*;
public class LinearLayout extends View {
    public static class LayoutParams { public static final int MATCH_PARENT=-1, WRAP_CONTENT=-2;
        public LayoutParams(int w,int h) {} public LayoutParams(int w,int h,float f) {} public void setMargins(int a,int b,int c,int d) {} }
    public final List<View> kids = new ArrayList<View>();
    public LinearLayout(android.content.Context c) { super(c); }
    public void addView(View v) { kids.add(v); } public void addView(View v, LayoutParams p) { kids.add(v); }
    public void removeView(View v) { kids.remove(v); } public void removeAllViews() { kids.clear(); }
    public int getChildCount() { return kids.size(); } public View getChildAt(int i) { return kids.get(i); }
    @Override public View findViewById(int i) { if (i == getId()) return this; for (View k : kids) { View f = k.findViewById(i); if (f != null) return f; } return null; }
}
