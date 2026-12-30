package hmgapi.engine;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * HMG-API's log keeper, run by hmgapid as HMG-API's own service "log" from boot: its
 * output is HMG-API's log tag (every process: the zygote's hooks, system_server, apps,
 * mods' "[mod] ..." lines) as logcat sees it, which hmgapid keeps in
 * /data/hmgapi/logs/hmgapi/log.log (256 KB, then .1). logcat itself holds only seconds
 * on these units (the CAN status lines fill it), so this is what the app's Logs tab
 * and the Car Report read. Lines are kept as they are: the Car Report scrubs what it
 * takes from them.
 *
 * A mod logging on a hot path mustn't push HMG-API's own lines out of the file: each mod's
 * lines ("[<id>] ...") are kept up to MOD_LINES a minute, the rest of that minute left out
 * with one line saying so. The same goes for HMG-API's parts with a source of their own
 * ("[hmgapi:net]" and the like), and a line one of them says again and again (a rule iptables
 * refuses at every pass, every 10 s; DHCP that keeps dying, started again every minute) is kept SAME
 * times, then once an hour until it has stopped for 2 minutes, or it would fill the file and the Car
 * Report's errors. HMG-API's other lines are
 * always kept. hmgapid caps the file itself (256 KB, then .1; at most 256 KB a minute).
 */
public final class LogKeeper {
    private LogKeeper() {}

    static final int MOD_LINES = 300;
    static final long WINDOW = 60000000000L;   // ns
    /** a part's same line, again within SAME_WINDOW of the last: kept this many times, then once in SAME_AGAIN */
    static final int SAME = 3;
    /** longer than the Wi-Fi keeper's tries are apart: a minute, and up to a pass more */
    static final long SAME_WINDOW = 2 * WINDOW;
    static final long SAME_AGAIN = 60 * WINDOW;
    /** different lines remembered for that: past it, the ones not said for SAME_WINDOW go; with none to go, a new line isn't remembered */
    static final int SAME_MAX = 256;

    public static void main(String[] a) throws Exception {
        Process p = new ProcessBuilder("/system/bin/logcat", "-v", "time", "-s", "HMG-API:V").redirectErrorStream(true).start();
        BufferedReader in = new BufferedReader(new InputStreamReader(p.getInputStream(), "UTF-8"));
        Throttle t = new Throttle(MOD_LINES);
        String l;
        while ((l = in.readLine()) != null) {
            if (l.startsWith("---------")) continue;   // logcat's buffer headers
            for (String out : t.line(l, System.nanoTime())) System.out.println(out);
        }
        System.exit(p.waitFor());   // restarted by hmgapid
    }

    /** "[<id>]" for a mod's line ("... I/HMG-API( 123): [<id>] text") or a part's ("[hmgapi:net]"), null for HMG-API's own */
    static String source(String l) {
        int i = l.indexOf("): ");
        if (i < 0 || i + 3 >= l.length() || l.charAt(i + 3) != '[') return null;
        int e = l.indexOf(']', i + 3);
        if (e < 0 || e - i > 72) return null;
        String id = l.substring(i + 4, e);
        return id.matches("(hmgapi:)?[a-z0-9][a-z0-9-]*") && !"hmgapi".equals(id) ? id : null;
    }

    /** each mod's and part's lines up to max per window, a part's same line SAME times; what to print for each line read */
    static final class Throttle {
        final int max;
        final Map<String, int[]> counts = new LinkedHashMap<String, int[]>();   // id -> {kept, left out}
        final Map<String, long[]> same = new java.util.HashMap<String, long[]>();   // a part's line without its time -> {last said, times in a row, last kept}
        long start = Long.MIN_VALUE;

        Throttle(int max) {
            this.max = max;
        }

        java.util.List<String> line(String l, long now) {
            java.util.List<String> out = new java.util.ArrayList<String>(2);
            if (start == Long.MIN_VALUE || now - start >= WINDOW) {
                for (Map.Entry<String, int[]> c : counts.entrySet()) {
                    if (c.getValue()[1] > 0) out.add("HMG-API log keeper: [" + c.getKey() + "] " + c.getValue()[1] + " lines left out");
                }
                counts.clear();
                start = now;
            }
            String id = source(l);
            if (id == null) {
                out.add(l);
                return out;
            }
            // home Wi-Fi's info lines (up, lost) are what happened, in order: never left out for coming again
            int again = !id.startsWith("hmgapi:") || ("hmgapi:wifi".equals(id) && l.contains(" I/HMG-API")) ? 1 : again(l.substring(l.indexOf("): ")), now);
            if (again == 0) return out;
            int[] c = counts.get(id);
            if (c == null) counts.put(id, c = new int[2]);
            if (c[0] < max) {
                c[0]++;
                out.add(l);
                if (again == SAME) out.add("HMG-API log keeper: [" + id + "] says that again and again: from here once an hour, until it has stopped for 2 minutes");
            } else {
                if (c[1]++ == 0) out.add("HMG-API log keeper: [" + id + "] logs more than " + max + " lines a minute: the rest of this minute is left out");
            }
            return out;
        }

        /** how many times in a row a part has said this (at most SAME + 1), 0 when it's one to leave out */
        private int again(String text, long now) {
            long[] s = same.get(text);
            if (s == null || now - s[0] >= SAME_WINDOW) {
                if (s == null && same.size() >= SAME_MAX) {
                    for (java.util.Iterator<long[]> i = same.values().iterator(); i.hasNext(); ) if (now - i.next()[0] >= SAME_WINDOW) i.remove();
                    if (same.size() >= SAME_MAX) return 1;
                }
                same.put(text, new long[] { now, 1, now });
                return 1;
            }
            s[0] = now;
            if (s[1] <= SAME) s[1]++;
            if (s[1] > SAME && now - s[2] < SAME_AGAIN) return 0;
            s[2] = now;
            return (int) s[1];
        }
    }
}
