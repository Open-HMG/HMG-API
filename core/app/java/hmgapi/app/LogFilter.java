package hmgapi.app;

/** What the Logs tab shows of HMG-API's log: its filters, the names of the sources, and what's wrong with the log keeper. No Android in it, for the off-car test. */
final class LogFilter {
    private LogFilter() {}

    static final String[] FILTERS = { "Everything", "HMG-API", "Wi-Fi", "Network", "Services", "Mods", "Warnings" };
    /** the parts of HMG-API with lines of their own, by filter: their source and the name shown */
    static final String[][] PARTS = { { "hmgapi:wifi", "Wi-Fi" }, { "hmgapi:net", "Network" }, { "hmgapi:daemon", "hmgapid" } };

    /** from `hmgapid services hmgapi` ("<mod> <name> <state> <pid> <fails>" lines): why the log keeper isn't keeping the log, null when it is */
    static String keeperProblem(String services) {
        for (String l : services.split("\n")) {
            String[] f = l.trim().split(" +");
            if (f.length < 3 || !"hmgapi".equals(f[0]) || !"log".equals(f[1])) continue;
            if ("running".equals(f[2])) return null;
            return notKept(f[2]);
        }
        return notKept("hmgapid doesn't list it");
    }

    static String notKept(String why) {
        return "HMG-API's log keeper isn't running (" + why + "): nothing new is kept, so what's below is older, or only the"
                + " few seconds logcat still holds. A restart of the head unit starts it again; if this is still here after one,"
                + " a Car Report says why.";
    }

    /** a line's source ("hmgapi", "hmgapi:wifi", a mod's id) and the name the list shows for it */
    static String label(String src) {
        if ("hmgapi".equals(src)) return "HMG-API";
        for (String[] p : PARTS) if (p[0].equals(src)) return p[1];
        return src;
    }

    /** whether a line from src at this level is shown with filter f */
    static boolean shows(int f, String src, char level) {
        boolean own = "hmgapi".equals(src) || src.startsWith("hmgapi:");
        switch (f) {
            case 1: return own;
            case 2: case 3: case 4: return PARTS[f - 2][0].equals(src);
            case 5: return !own;
            case 6: return level == 'W' || level == 'E';
            default: return true;
        }
    }
}
