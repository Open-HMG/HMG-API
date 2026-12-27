package org.json;
import java.util.*;
public class JSONObject {
    public static final Object NULL = new Object() { @Override public String toString() { return "null"; } @Override public boolean equals(Object o) { return o == this || o == null; } };
    final LinkedHashMap<String, Object> m = new LinkedHashMap<String, Object>();
    public JSONObject() {}
    public JSONObject(String s) throws JSONException { Object o = new P(s).value(); if (!(o instanceof JSONObject)) throw new JSONException("not an object"); m.putAll(((JSONObject) o).m); }
    public Object opt(String k) { return m.get(k); }
    public boolean has(String k) { return m.containsKey(k); }
    public boolean isNull(String k) { Object v = m.get(k); return v == null || v == NULL; }
    public Object get(String k) throws JSONException { if (!m.containsKey(k)) throw new JSONException("no " + k); return m.get(k); }
    public JSONObject put(String k, Object v) throws JSONException { if (v == null) m.remove(k); else m.put(k, v); return this; }
    public JSONObject put(String k, boolean v) throws JSONException { m.put(k, v); return this; }
    public Object remove(String k) { return m.remove(k); }
    public Iterator<String> keys() { return new ArrayList<String>(m.keySet()).iterator(); }
    public String optString(String k) { return optString(k, ""); }
    public String optString(String k, String d) { Object v = m.get(k); return v == null ? d : String.valueOf(v); }
    public int optInt(String k, int d) { Object v = m.get(k); if (v instanceof Number) return ((Number) v).intValue();
        if (v instanceof String) try { return (int) Double.parseDouble((String) v); } catch (NumberFormatException x) {} return d; }
    public boolean optBoolean(String k) { Object v = m.get(k); return Boolean.TRUE.equals(v) || "true".equalsIgnoreCase(String.valueOf(v)); }
    public JSONArray optJSONArray(String k) { Object v = m.get(k); return v instanceof JSONArray ? (JSONArray) v : null; }
    public JSONObject optJSONObject(String k) { Object v = m.get(k); return v instanceof JSONObject ? (JSONObject) v : null; }
    public int length() { return m.size(); }
    @Override public String toString() { StringBuilder b = new StringBuilder("{"); boolean f = true;
        for (Map.Entry<String, Object> e : m.entrySet()) { if (!f) b.append(','); f = false; b.append(P.q(e.getKey())).append(':').append(P.w(e.getValue())); }
        return b.append('}').toString(); }
}
