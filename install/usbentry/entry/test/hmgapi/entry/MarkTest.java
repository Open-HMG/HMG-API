package hmgapi.entry;

/** The setup app's armed-once mark (Mark), on a plain JVM: install/usbentry/test.sh runs it. */
final class MarkTest {
    static boolean failed;

    public static void main(String[] a) {
        String b1 = "0b6ef7c2-1111-4c4e-9a0b-000000000001", b2 = "0b6ef7c2-2222-4c4e-9a0b-000000000002";

        check("no mark: arm", null, Mark.refuse(null, b1, false));
        check("... and the mark counts one arm on this boot", b1 + " 1", Mark.next(null, b1));
        has("no mark with the trigger set (a restart before the agent took it away, or its own re-arm): nothing to do",
                "trigger is already set", Mark.refuse(null, b1, true));
        has("... this boot's id unreadable too", "trigger is already set", Mark.refuse(null, null, true));

        has("a mark from this boot: already armed", "on this boot", Mark.refuse(b1 + " 1", b1, false));
        check("a mark from an earlier boot, no trigger (a run cut off before the agent removed the app): arm again",
                null, Mark.refuse(b1 + " 1", b2, false));
        check("... and the mark counts the second arm, on the new boot", b2 + " 2", Mark.next(b1 + " 1", b2));
        has("a mark from an earlier boot with the trigger set (the agent runs this boot): nothing to do",
                "trigger is set", Mark.refuse(b1 + " 1", b2, true));
        check("the second cut-off run arms a third time", null, Mark.refuse(b1 + " 2", b2, false));
        has("after " + Mark.MAX_ARMS + " arms, no more", "not arming again", Mark.refuse(b1 + " " + Mark.MAX_ARMS, b2, false));

        check("an older setup app's mark (\"1\") counts as one arm on another boot: armed again",
                null, Mark.refuse("1", b2, false));
        check("... and counted on from there", b2 + " 2", Mark.next("1", b2));
        check("an empty mark (cut off while written) counts as one arm", null, Mark.refuse("", b2, false));
        check("a count that isn't a number counts as one", 1, Mark.arms(b1 + " x"));

        has("this boot's id unreadable: a mark stops it, as before", "can't read this boot's id",
                Mark.refuse(b1 + " 1", null, false));
        check("... and with no mark it still arms", null, Mark.refuse(null, null, false));
        check("... writing a mark no boot matches", "- 1", Mark.next(null, null));

        System.out.println(failed ? "MarkTest: some checks FAILED" : "MarkTest: all checks passed");
        System.exit(failed ? 1 : 0);
    }

    static void check(String what, Object want, Object got) {
        boolean ok = want == null ? got == null : want.equals(got);
        System.out.println((ok ? "ok    " : "FAIL  ") + what + (ok ? "" : ": wanted [" + want + "], got [" + got + "]"));
        failed |= !ok;
    }

    static void has(String what, String part, String got) {
        boolean ok = got != null && got.contains(part);
        System.out.println((ok ? "ok    " : "FAIL  ") + what + (ok ? "" : ": wanted [" + part + "] in [" + got + "]"));
        failed |= !ok;
    }
}
