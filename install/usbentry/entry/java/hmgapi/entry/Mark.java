package hmgapi.entry;

/**
 * The setup app's "armed once" mark (Boot.DONE): "<boot id> <arms>", written once the trigger
 * took. The agent takes it away when its run ends (and as soon as it has removed this app), so
 * a mark that is still there at a later boot, with this app still installed, means a run that
 * was cut off before that: the unit restarted in the seconds between the arming and the agent
 * removing this app. That run gets armed again, a few times at most.
 *
 * No Android here, so install/usbentry/test.sh can check it on a plain JVM.
 */
final class Mark {
    /** arms for one staging before the app stops trying: each one needs a restart in that window */
    static final int MAX_ARMS = 3;

    private Mark() {
    }

    /**
     * Why not to arm, or null to arm (then write {@link #next}). Asked with or without a mark.
     *
     * @param mark       the mark's first line, or null when there is none
     * @param bootId     this boot's id (/proc/sys/kernel/random/boot_id), or null if unreadable
     * @param triggerSet the agent's trigger (persist.sys.swverify=mat) is already set this boot
     */
    static String refuse(String mark, String bootId, boolean triggerSet) {
        // the trigger set means the agent runs this boot (a restart just before it took the trigger
        // away, or its own re-arm): arming again would only set it for the next boot too, mark or not
        if (mark == null) return triggerSet ? "the agent's trigger is already set for this boot: nothing to do" : null;
        String[] f = mark.trim().split("\\s+");
        if (bootId == null) return "already armed once, nothing to do (can't read this boot's id)";
        if (f[0].equals(bootId)) return "already armed once on this boot, nothing to do";
        if (triggerSet) return "already armed once, and the agent's trigger is set for this boot: nothing to do";
        int n = arms(mark);
        if (n >= MAX_ARMS) {
            return "armed " + n + " times for this staging and the agent never got to remove this app;"
                    + " not arming again";
        }
        return null;
    }

    /** the arms the mark counts: 1 for a mark without a count (an older setup app's "1") */
    static int arms(String mark) {
        if (mark == null) return 0;
        String[] f = mark.trim().split("\\s+");
        try {
            return f.length > 1 ? Math.max(1, Integer.parseInt(f[1])) : 1;
        } catch (NumberFormatException e) {
            return 1;
        }
    }

    /** the mark to write after arming this boot */
    static String next(String mark, String bootId) {
        return (bootId == null ? "-" : bootId) + " " + (arms(mark) + 1);
    }
}
