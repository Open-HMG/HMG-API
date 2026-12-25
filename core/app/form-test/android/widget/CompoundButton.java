package android.widget;
public class CompoundButton extends TextView {
    public interface OnCheckedChangeListener { void onCheckedChanged(CompoundButton b, boolean on); }
    boolean checked; OnCheckedChangeListener l;
    public CompoundButton(android.content.Context c) { super(c); }
    public void setChecked(boolean c) { boolean ch = c != checked; checked = c; if (ch && l != null) l.onCheckedChanged(this, c); }
    public boolean isChecked() { return checked; }
    public void setOnCheckedChangeListener(OnCheckedChangeListener x) { l = x; }
}
