package hmgapi.app;

import java.util.Arrays;
import java.util.List;

/**
 * Whether the change check's answer (engine plan) is still true when it's in: an install, a removal or a
 * switch may have started meanwhile, and "Apply these changes?" must never list less than Apply then
 * does. Every hmgapid call that changes something is counted, on whatever screen it was made (Hmgapid).
 * Plain Java, so core/app/wifi-test.sh runs it off-car.
 */
final class PlanTurn {
    /** ms: an engine run that may first wait for another one (15 minutes at most, Engine.lock), then works */
    static final int ENGINE_MS = 1800000;
    /** SHOW the answer; WAIT: a change is on its way; AGAIN: there was one, check again */
    static final int SHOW = 0, WAIT = 1, AGAIN = 2;

    private static int begun, going;
    private int from;

    /** what only reads: the engine's other runs count as changes */
    private static final List<String> READS = Arrays.asList("plan", "status", "map", "verify-map", "report", "catalog", "updates",
            "catalog-plan", "usb-scan", "problem", "rescue-stick", "boot-guard");

    /** can this hmgapid call change what a plan says? */
    static boolean changes(String... c) {
        if ("engine".equals(c[0])) return c.length > 1 && !READS.contains(c[1]);
        if ("allow".equals(c[0])) return c.length > 2;   // (two words: asks)
        return "enable".equals(c[0]) || "disable".equals(c[0]) || "setting-set".equals(c[0]);
    }

    static synchronized void begin() {
        begun++;
        going++;
    }

    static synchronized void end() {
        going--;
    }

    /** the check starts. A change on its way now may still come after it: then its answer is old either way */
    void start() {
        synchronized (PlanTurn.class) {
            from = going > 0 ? -1 : begun;
        }
    }

    /** its answer is in */
    int answer() {
        synchronized (PlanTurn.class) {
            return going > 0 ? WAIT : from != begun ? AGAIN : SHOW;
        }
    }

    /** for the test: check | begin | end | answer in turn, or changes <call...> */
    public static void main(String[] a) {
        if ("changes".equals(a[0])) {
            System.out.println(changes(Arrays.copyOfRange(a, 1, a.length)));
            return;
        }
        PlanTurn t = new PlanTurn();
        for (String s : a) {
            if ("check".equals(s)) t.start();
            else if ("begin".equals(s)) begin();
            else if ("end".equals(s)) end();
            else System.out.println(new String[] { "show", "wait", "again" }[t.answer()]);
        }
    }
}
