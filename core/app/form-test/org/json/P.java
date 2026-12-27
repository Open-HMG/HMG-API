package org.json;
import java.util.*;
final class P {
    final String s; int i;
    P(String s) { this.s = s; }
    void ws() { while (i < s.length() && Character.isWhitespace(s.charAt(i))) i++; }
    Object value() throws JSONException {
        ws(); if (i >= s.length()) throw new JSONException("end");
        char c = s.charAt(i);
        if (c == '{') { i++; JSONObject o = new JSONObject(); ws(); if (s.charAt(i) == '}') { i++; return o; }
            for (;;) { ws(); String k = (String) value(); ws(); if (s.charAt(i++) != ':') throw new JSONException("colon");
                o.put(k, value()); ws(); char d = s.charAt(i++); if (d == '}') return o; if (d != ',') throw new JSONException("comma"); } }
        if (c == '[') { i++; JSONArray a = new JSONArray(); ws(); if (s.charAt(i) == ']') { i++; return a; }
            for (;;) { a.l.add(value()); ws(); char d = s.charAt(i++); if (d == ']') return a; if (d != ',') throw new JSONException("comma"); } }
        if (c == '"') { i++; StringBuilder b = new StringBuilder();
            for (;;) { char d = s.charAt(i++); if (d == '"') return b.toString();
                if (d == '\\') { char e = s.charAt(i++);
                    if (e == 'n') b.append('\n'); else if (e == 't') b.append('\t'); else if (e == 'r') b.append('\r');
                    else if (e == 'u') { b.append((char) Integer.parseInt(s.substring(i, i + 4), 16)); i += 4; } else b.append(e);
                } else b.append(d); } }
        int st = i; while (i < s.length() && ",}] \n\t\r".indexOf(s.charAt(i)) < 0) i++;
        String t = s.substring(st, i);
        if (t.equals("true")) return Boolean.TRUE; if (t.equals("false")) return Boolean.FALSE; if (t.equals("null")) return JSONObject.NULL;
        try { long v = Long.parseLong(t); if (v == (int) v) return (int) v; return v; } catch (NumberFormatException x) {}
        try { return Double.parseDouble(t); } catch (NumberFormatException x) { throw new JSONException("bad " + t); }
    }
    static String q(String v) { StringBuilder b = new StringBuilder("\"");
        for (char c : v.toCharArray()) { if (c == '"' || c == '\\') b.append('\\').append(c); else if (c == '\n') b.append("\\n"); else if (c < 32) b.append(String.format("\\u%04x", (int) c)); else b.append(c); }
        return b.append('"').toString(); }
    static String w(Object v) { if (v instanceof String) return q((String) v); return String.valueOf(v); }
}
