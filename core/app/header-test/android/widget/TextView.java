package android.widget;
import android.content.Context; import android.view.View;
/** text of a rough width (half its size per letter, all of it for a Korean one), broken after any letter */
public class TextView extends View {
    private String text = ""; private float size = 20; private boolean single; private int maxLines = Integer.MAX_VALUE, minHeight, lines;
    public android.text.TextUtils.TruncateAt cut;
    public TextView(Context c) { super(c); }
    public void setText(CharSequence s) { text = s.toString(); } public CharSequence getText() { return text; }
    public void setTextSize(float px) { size = px; } public void setMinHeight(int h) { minHeight = h; }
    public void setSingleLine(boolean b) { single = b; } public void setMaxLines(int n) { maxLines = n; }
    public void setEllipsize(android.text.TextUtils.TruncateAt t) { cut = t; }
    public int getLineCount() { return lines; }
    private float letter(int i) { return text.charAt(i) >= 0x1100 && text.charAt(i) != '\u2026' ? size : size / 2; }
    @Override protected void onMeasure(int ws, int hs) {
        float all = 0;
        for (int i = 0; i < text.length(); i++) all += letter(i);
        int w = resolve((int) Math.ceil(all) + left + right, ws);
        lines = 1;
        float room = w - left - right, x = 0;
        for (int i = 0; i < text.length() && !single; i++) {
            if (x > 0 && x + letter(i) > room) { lines++; x = 0; }
            x += letter(i);
        }
        lines = Math.min(lines, maxLines);
        setMeasuredDimension(w, resolve(Math.max(minHeight, (int) Math.ceil(lines * size * 1.3f) + top + bottom), hs));
    }
}
