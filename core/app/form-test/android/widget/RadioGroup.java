package android.widget;
public class RadioGroup extends LinearLayout {
    public interface OnCheckedChangeListener { void onCheckedChanged(RadioGroup g, int id); }
    int checked = -1; OnCheckedChangeListener l;
    public RadioGroup(android.content.Context c) { super(c); }
    public int getCheckedRadioButtonId() { return checked; }
    public void check(int id) { checked = id; if (l != null) l.onCheckedChanged(this, id); }
    public void setOnCheckedChangeListener(OnCheckedChangeListener x) { l = x; }
}
