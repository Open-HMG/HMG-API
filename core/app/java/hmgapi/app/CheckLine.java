package hmgapi.app;

/**
 * What Get mods and Updates say about the catalogue check: when the last one that worked was,
 * and, when this one failed, that what's below is that check's, not this one's (its notes and
 * every card come from the catalogue kept then). Plain Java, so core/app/check-line-test.sh
 * runs it off-car.
 */
final class CheckLine {
    private CheckLine() {}

    /** a time the engine saved, "Dec 23, 10:00"; null when the unit's clock wasn't set yet (2015, before GPS time) */
    static String when(long t) {
        if (t < 1735689600000L) return null;
        return new java.text.SimpleDateFormat("MMM d, HH:mm", java.util.Locale.US).format(new java.util.Date(t));
    }

    /** the line under the title: when the catalogue shown was checked */
    static String checked(long t) {
        if (t <= 0) return "Not checked yet.";
        String w = when(t);
        return w == null ? "Checked since the head unit started." : "Checked " + w + ".";
    }

    /** a check that failed: why, and whose catalogue is shown instead (the engine's "checked" stays the last good one) */
    static String failed(String error, long checked) {
        return failed(error, checked, null);
    }

    /** none: what the last good check found when nothing is shown below ("no updates"), else null */
    static String failed(String error, long checked, String none) {
        String e = error.trim();
        String s = "This check failed: " + e + (e.endsWith(".") ? "" : ".");
        if (checked <= 0) return s + " There's no earlier check to show.";
        String w = when(checked);
        String at = w == null ? "since the head unit started" : w;
        if (none != null) return s + " The last check that worked (" + at + ") found " + none + ".";
        return s + " What's below is from the last check that worked (" + at + "), not this one.";
    }

    /** for the test: failed <error> <checked ms> [<none>] | checked <ms> */
    public static void main(String[] a) {
        System.out.println("failed".equals(a[0]) ? failed(a[1], Long.parseLong(a[2]), a.length > 3 ? a[3] : null) : checked(Long.parseLong(a[1])));
    }
}
