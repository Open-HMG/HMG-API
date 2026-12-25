package android.view;
public class View {
    public interface OnFocusChangeListener { void onFocusChange(View v, boolean has); }
    public interface OnClickListener { void onClick(View v); }
    Object tag; boolean enabled = true; int id = -1; public OnFocusChangeListener focus; public boolean focused;
    public View(android.content.Context c) {}
    public void setTag(Object t) { tag = t; } public Object getTag() { return tag; }
    public void setEnabled(boolean e) { enabled = e; } public boolean isEnabled() { return enabled; }
    public void setBackgroundColor(int c) {} public void setLayoutParams(Object p) {} public void setPadding(int a,int b,int c,int d) {}
    public void setOnFocusChangeListener(OnFocusChangeListener l) { focus = l; }
    public void setId(int i) { id = i; } public int getId() { return id; }
    public View findViewById(int i) { return i == id ? this : null; }
}
