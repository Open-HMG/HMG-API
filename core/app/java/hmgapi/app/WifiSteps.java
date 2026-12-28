package hmgapi.app;

/**
 * Connecting to home Wi-Fi, step by step: what the keeper's state (wifi.json) and the joined network
 * (hmgapid wifi current) say about a request, how long each step may take, and the words for it, with
 * the page's other texts. It never claims a step the keeper didn't report. Plain Java, so
 * core/app/wifi-test.sh runs it off-car.
 */
final class WifiSteps {
    static final int GOING = 0, DONE = 1, FAILED = 2;
    /** seconds: the whole try; joined with no internet (the keeper tries again every 10 s); not started; a state that won't pass by itself */
    static final int LIMIT = 90, ADDRESS = 30, START = 30, SETTLE = 10;

    private final String name;     // null: any saved network
    private final int believe;     // "up" doesn't count before this second (a changed password: it's still the old connection)
    private String was = null;
    private long since;
    private boolean begun;
    /** what to show: the step now, or why it failed */
    String text = "Starting the car's Wi-Fi…";
    /** a failure a new password may fix */
    boolean password;

    WifiSteps(String name, boolean rejoin) {
        this.name = name;
        believe = rejoin ? 12 : 0;
    }

    /** sec: since the request; state: wifi.json's; current: the joined network, "" none, null when hmgapid can't tell */
    int look(long sec, String state, String current) {
        if (!state.equals(was)) {
            was = state;
            since = sec;
        }
        long held = sec - since;
        String it = name == null ? "a saved network" : name;
        // "" while it's up: the two are read a moment apart, but not for long
        boolean there = name == null || current == null || name.equals(current) || (current.isEmpty() && held >= SETTLE);
        if ("up".equals(state) || "failed".equals(state) || "nolease".equals(state)) {
            if (!there || sec < believe) {
                text = "Switching to " + it + "…";
            } else {
                begun = true;
                if ("up".equals(state)) return DONE;
                text = "Joined. Getting an address and internet…";
                if (held >= ADDRESS) {
                    return fail((name == null ? "The car joined your network" : "The car joined " + name) + ", but got no address or no internet "
                            + "through it. Restarting the router often helps.");
                }
            }
        } else if ("searching".equals(state)) {
            begun = true;
            text = "Looking for " + it + " and joining it…";
        } else if ("stock".equals(state)) {
            if (held >= SETTLE) return fail("The car's own Wi-Fi settings are using the Wi-Fi. Turn Wi-Fi off there, then try again.");
        } else if ("nonetworks".equals(state)) {
            if (held >= SETTLE) return fail("No network is saved yet. Choose one from the list.");
        } else if ("apply".equals(state)) {
            if (held >= SETTLE) return fail("The car's Wi-Fi isn't available yet. Tap Apply changes, then restart the head unit.");
        } else if ("clash".equals(state)) {
            if (held >= SETTLE) return fail("This network uses the same addresses as the car's own Wi-Fi (192.168.0.x), so it can't be used.");
        } else if ("paused".equals(state)) {
            if (held >= SETTLE) {
                return fail("This network's channel can't be shared with wireless CarPlay and Android Auto. Disconnect the phone, or "
                        + "turn on 2.4 GHz on your router, then try again.");
            }
        } else if (begun) {
            // waiting, off, projection: it was at it, and isn't any more
            if (held >= SETTLE) return fail("The car stopped connecting. Keep it in P, then try again.");
        } else if (sec >= START) {
            return fail("Home Wi-Fi didn't start. Try again. If that doesn't help, turn Home Wi-Fi off and on again.");
        }
        if (sec < LIMIT) return GOING;
        password = name != null;
        return fail(name == null ? "No saved network answered within " + LIMIT + " seconds. Is the car near one of them, and is its password still right?"
                : name + " didn't let the car in within " + LIMIT + " seconds. The password may be wrong, or the network too far away.");
    }

    private int fail(String why) {
        text = why;
        return FAILED;
    }

    /** a request the keeper works on (or has done): what "Back to the car's Wi-Fi" ends */
    static boolean active(String state) {
        return "up".equals(state) || "failed".equals(state) || "nolease".equals(state) || "searching".equals(state) || "paused".equals(state)
                || "clash".equals(state);
    }

    /** what it means for the phone. beside: the second hotspot (ap2 mode) runs next to home Wi-Fi */
    static String phone(boolean beside, boolean active) {
        if (beside) return "Wireless CarPlay and Android Auto keep working on the second hotspot. They can drop for a moment while home Wi-Fi connects.";
        return active ? "Wireless CarPlay and Android Auto are off until this ends." : "Wireless CarPlay and Android Auto work as usual. "
                + "They go off while home Wi-Fi is connected.";
    }

    /** under the Home Wi-Fi switch */
    static String about(boolean beside) {
        return "When the car has been off for 30 seconds, the head unit joins your home Wi-Fi, for the catalogue and updates. "
                + (beside ? "Wireless CarPlay and Android Auto keep working on the second hotspot; a short drop can happen. "
                : "The car's Wi-Fi for wireless CarPlay and Android Auto goes off meanwhile and comes back when you switch on. "
                + "If your phone is still using it with the car's screen on, home Wi-Fi waits, for up to 30 minutes. ");
    }

    /** connected: how long it stays */
    static String stays(int minutes) {
        return minutes == 0 ? "It stays connected until you shift out of P or tap Back to the car's Wi-Fi."
                : "It stays connected for up to " + minutes + " minutes.";
    }

    /** what's wrong with a typed password, or null. optional: an empty one means a network without */
    static String check(String key, boolean optional) {
        if (key.isEmpty()) return optional ? null : "Type the network's password.";
        return key.length() < 8 ? "Wi-Fi passwords have at least 8 characters. This one has " + key.length() + "." : null;
    }

    /** one of hmgapid's answers as a sentence: "shift to P first" is "Shift to P first." */
    static String sentence(String out) {
        String s = out.trim().replaceAll("\\s*\n\\s*", ". ").replace("..", ".");
        if (s.isEmpty()) return "HMG-API gave no reason.";
        s = s.substring(0, 1).toUpperCase(java.util.Locale.ROOT) + s.substring(1);
        return s.matches("(?s).*[.!?…]$") ? s : s + ".";
    }

    /** elapsed time: "12 s", then "1:40" */
    static String clock(long sec) {
        return sec < 60 ? Math.max(0, sec) + " s" : sec / 60 + ":" + (sec % 60 < 10 ? "0" : "") + sec % 60;
    }

    /**
     * for the test: clock <s> | check <key> | sentence <out> | phone <beside> <active> | connect <name|-> <rejoin>
     * <sec>:<state>[:<current>]... (the last look's result and text)
     */
    public static void main(String[] a) throws java.io.IOException {
        java.io.PrintStream out = new java.io.PrintStream(System.out, true, "UTF-8");   // whatever the test's locale
        if ("clock".equals(a[0])) out.println(clock(Long.parseLong(a[1])));
        else if ("check".equals(a[0])) out.println(check(a[1], a.length > 2));
        else if ("sentence".equals(a[0])) out.println(sentence(a[1]));
        else if ("phone".equals(a[0])) out.println(phone("true".equals(a[1]), "true".equals(a[2])));
        else if ("active".equals(a[0])) out.println(active(a[1]));
        else {
            WifiSteps w = new WifiSteps("-".equals(a[1]) ? null : a[1], "true".equals(a[2]));
            int r = GOING;
            for (int i = 3; i < a.length && r == GOING; i++) {
                String[] f = a[i].split(":", 3);
                r = w.look(Long.parseLong(f[0]), f[1], f.length > 2 ? f[2] : null);
            }
            out.println((r == DONE ? "done" : r == FAILED ? "failed" + (w.password ? " (password)" : "") + ": " + w.text : w.text));
        }
    }
}
