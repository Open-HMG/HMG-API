package org.json;
import java.util.*;
public class JSONArray {
    final List<Object> l = new ArrayList<Object>();
    public int length() { return l.size(); }
    public Object opt(int i) { return i < l.size() ? l.get(i) : null; }
    public JSONObject optJSONObject(int i) { Object v = opt(i); return v instanceof JSONObject ? (JSONObject) v : null; }
    public String optString(int i) { Object v = opt(i); return v == null ? "" : String.valueOf(v); }
    @Override public String toString() { StringBuilder b = new StringBuilder("["); for (int i = 0; i < l.size(); i++) { if (i > 0) b.append(','); b.append(P.w(l.get(i))); } return b.append(']').toString(); }
}
