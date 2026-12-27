package android.widget;
import android.view.View;
public class TextView extends View {
    public interface OnEditorActionListener { boolean onEditorAction(TextView v, int action, android.view.KeyEvent e); }
    CharSequence text = ""; public int color; public OnEditorActionListener editor;
    public TextView(android.content.Context c) { super(c); }
    public void setText(CharSequence s) { text = s; } public CharSequence getText() { return text; }
    public void setTextColor(int c) { color = c; } public void setImeOptions(int o) {} public void setInputType(int t) {}
    public void setOnEditorActionListener(OnEditorActionListener l) { editor = l; }
}
