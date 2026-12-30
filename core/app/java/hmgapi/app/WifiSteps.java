package hmgapi.app;

/**
 * Connecting to home Wi-Fi, step by step: what the keeper's state (wifi.json) and the joined network
 * (hmgapid wifi current) say about a request, how long each step may take, and the words for it, with
 * the page's other texts. It never claims a step the keeper didn't report. Plain Java, so
 * core/app/wifi-test.sh runs it off-car.
 */
final class WifiSteps {
    /** SAVED: a changed password the car hasn't tried (it never left the old connection) */
    static final int GOING = 0, DONE = 1, FAILED = 2, SAVED = 3;
    /**
     * seconds: the whole try; joined with no internet (the keeper tries again every 10 s); not started; a state that
     * won't pass by itself; the same for one from before the request (the keeper looks about every 10 s, and has to
     * look twice); a changed password on the joined network, for the car to leave it
     */
    static final int LIMIT = 90, ADDRESS = 30, START = 30, SETTLE = 10, BEFORE = 25, REJOIN = 12;
    /** look's current when hmgapid gave no answer this time (no network has this name) */
    static final String NO_ANSWER = "\n";

    private final String name;     // null: any saved network
    private final boolean rejoin;  // a changed password, and joined with the old one: "up" counts only once it has left
    private boolean left;
    private String was = null;
    private long since;
    private boolean moved;         // the state is one from after the request
    private boolean begun;
    private long inSince = -1;     // joined, with no address or internet yet, or -1
    /** what to show: the step now, or why it failed */
    String text = "Starting the car's Wi-Fi…";
    /** a failure a new password may fix */
    boolean password;

    WifiSteps(String name, boolean rejoin) {
        this.name = name;
        this.rejoin = rejoin;
    }

    /** sec: since the request; state: wifi.json's; current: the joined network, "" none, null when hmgapid can't tell */
    int look(long sec, String state, String current) {
        if (!state.equals(was)) {
            moved = was != null;
            was = state;
            since = sec;
        }
        long held = sec - since;
        boolean settled = held >= (moved ? SETTLE : BEFORE), joined = "up".equals(state) || "failed".equals(state) || "nolease".equals(state);
        if (rejoin && !left) {
            left = !joined || (current != null && current.isEmpty());
            if (!left) {
                text = "Password saved. Waiting for the car to connect with it…";
                if (sec < REJOIN) return GOING;
                text = "The password is saved, but not tried yet: the car didn't connect again. It uses it the next time it connects. "
                        + "To try it now, tap Back to the car's Wi-Fi, then connect again.";
                return SAVED;
            }
        }
        // joined, and the router has given no address yet: the keeper says "searching" until it has
        boolean in = "searching".equals(state) && current != null
                && (NO_ANSWER.equals(current) ? inSince >= 0 : name == null ? !current.isEmpty() : name.equals(current));
        String it = name == null ? "a saved network" : name;
        // "" while it's up: the two are read a moment apart, but not for long
        boolean there = name == null || current == null || name.equals(current) || (current.isEmpty() && settled);
        if (joined) {
            if (!there) {
                text = "Switching to " + it + "…";
            } else {
                begun = true;
                if ("up".equals(state)) return DONE;
                in = true;
            }
        } else if ("searching".equals(state)) {
            begun = true;
            text = "Looking for " + it + " and joining it…";
        } else if ("stock".equals(state)) {
            if (settled) return fail("The car's own Wi-Fi settings are using the Wi-Fi. Turn Wi-Fi off there, then try again.");
        } else if ("nonetworks".equals(state)) {
            if (settled) return fail("No network is saved yet. Choose one from the list.");
        } else if ("apply".equals(state)) {
            if (settled) return fail("The car's Wi-Fi isn't available yet. Tap Apply changes, then restart the head unit.");
        } else if ("clash".equals(state)) {
            if (settled) return fail("This network uses the same addresses as the car's own Wi-Fi (192.168.0.x), so it can't be used.");
        } else if (SAME.equals(state)) {
            if (settled) return fail("Your network uses the same addresses as the car's hotspot. Restart the head unit, then both work, or "
                    + "tap Move the hotspot in Settings > Wi-Fi.");
        } else if ("paused".equals(state)) {
            if (settled) {
                return fail("This network's channel can't be shared with wireless CarPlay and Android Auto. Disconnect the phone, or "
                        + "turn on 2.4 GHz on your router, then try again.");
            }
        } else if (begun) {
            // waiting, off, projection: it was at it, and isn't any more
            if (settled) return fail("The car stopped connecting. Keep it in P, then try again.");
        } else if (sec >= START) {
            return fail("Home Wi-Fi didn't start. Try again. If that doesn't help, turn Home Wi-Fi off and on again.");
        }
        if (in) text = "Joined. Getting an address and internet…";
        inSince = !in ? -1 : inSince < 0 ? sec : inSince;
        // at the limit too: the car is in, so neither the password nor the distance is why
        if (in && (sec - inSince >= ADDRESS || sec >= LIMIT)) {
            return fail((name == null ? "The car joined your network" : "The car joined " + name) + ", but got no address or no internet "
                    + "through it. Restarting the router often helps.");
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

    /** paused because the network uses the hotspot's own addresses (wifi.json's "clash"), not for its channel */
    static final String SAME = "same";

    /** wifi.json's state, with that told apart */
    static String state(String state, boolean clash) {
        return clash && "paused".equals(state) ? SAME : state;
    }

    /** a request the keeper works on (or has done): what "Back to the car's Wi-Fi" ends */
    static boolean active(String state) {
        return "up".equals(state) || "failed".equals(state) || "nolease".equals(state) || "searching".equals(state) || "paused".equals(state)
                || "clash".equals(state) || SAME.equals(state);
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
                + "If your phone is still using it with the car's screen on, home Wi-Fi waits, for up to 30 minutes. ")
                + "Only HMG-API and mods that ask use it. The switch takes effect by itself; only with \"Make the car's Wi-Fi available\" (below) "
                + "off does turning it on need applying and a restart.";
    }

    /** connected: how long it stays */
    static String stays(int minutes, boolean beside) {
        return minutes == 0 && beside ? "It stays connected, also while you drive, until you tap Back to the car's Wi-Fi."
                : minutes == 0 ? "It stays connected until you shift out of P or tap Back to the car's Wi-Fi."
                : "It stays connected for up to " + minutes + " minutes." + (beside ? " If you shift out of P before that, it stays on while you drive." : "");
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

    /**
     * The fixed first words of an answer's line (docs/mod-reference.md): what only a restart of the head unit brings,
     * and that the client left its network to try the new password. The words after them may change.
     */
    static final String AFTER_RESTART = "after-restart:", RECONNECTING = "reconnecting:";

    /** the rest of the line that starts with word, or null */
    static String line(String out, String word) {
        for (String l : out.split("\n")) if (l.startsWith(word)) return l.substring(word.length()).trim();
        return null;
    }

    /** no use connecting before a restart: why, or null */
    static String later(String out) {
        String l = line(out, AFTER_RESTART);
        return l == null ? null : sentence(l);
    }

    static String forgotten(String name, String out) {
        String n = later(out);
        return name + " is forgotten." + (n == null ? "" : " " + n);
    }

    static final int LIST = 0, OLD = 1, HINT = 2, ASK = 3, SAY = 4, TAP = 5;

    /**
     * what hmgapid wifi scan's exit code (-1: no answer) leads to. LIST: show it; OLD: this hmgapid can't scan; HINT:
     * it could disturb a phone and nobody tapped Scan (asked), so it's only said; TAP: nobody did, and it would turn the
     * car's own hotspot off; ASK: the owner is asked first; SAY: why not
     */
    static int scanned(int code, boolean asked) {
        return code == 0 ? LIST : code == 2 ? OLD : code == 4 ? TAP : code != 3 ? SAY : asked ? ASK : HINT;
    }

    /** HINT's words (the car's client is on then, so the hotspot stays: only the radio leaves its channel for a moment), or TAP's */
    static String scanHint(boolean tap) {
        return tap ? "Tap Scan to look for networks. The car's Wi-Fi goes off for about half a minute meanwhile, and a phone on it disconnects."
                : "Not scanned yet: a phone may be using the car's Wi-Fi, and its sound can break up for a few seconds during a scan. Tap Scan to look anyway.";
    }

    /** ASK's: what a scan costs the phone */
    static String scanAsk(boolean beside) {
        return beside ? "The hotspot stays on, but the car's radio leaves its channel for a few seconds. Sound from wireless CarPlay or Android Auto can "
                + "break up meanwhile, and the phone may drop for a moment."
                : "The car's Wi-Fi goes off for the scan, for about half a minute. Wireless CarPlay or Android Auto disconnects, and can connect "
                + "again afterwards.";
    }

    /** when the list is asked for again: something moved. While a scan runs that waits until it's over */
    static final class Reload {
        private boolean owed;

        boolean look(boolean moved, boolean scanning) {
            owed |= moved;
            return !scanning && take();
        }

        /** the scan is over: did something move meanwhile? */
        boolean take() {
            boolean o = owed;
            owed = false;
            return o;
        }
    }

    /** elapsed time: "12 s", then "1:40" */
    static String clock(long sec) {
        return sec < 60 ? Math.max(0, sec) + " s" : sec / 60 + ":" + (sec % 60 < 10 ? "0" : "") + sec % 60;
    }

    /**
     * for the test: clock <s> | check <key> | sentence <out> | later <out> | forgotten <name> <out> | phone <beside> <active>
     * | scanhint <tap> | scanask <beside> | stays <minutes> <beside> | state <state> <clash> | scanned <code> <asked> | reload <moved>:<scanning>|over... | connect
     * <name|-> <rejoin> <sec>:<state>[:<current>]... (the last look's result and text)
     */
    public static void main(String[] a) throws java.io.IOException {
        java.io.PrintStream out = new java.io.PrintStream(System.out, true, "UTF-8");   // whatever the test's locale
        if ("clock".equals(a[0])) out.println(clock(Long.parseLong(a[1])));
        else if ("check".equals(a[0])) out.println(check(a[1], a.length > 2));
        else if ("sentence".equals(a[0])) out.println(sentence(a[1]));
        else if ("phone".equals(a[0])) out.println(phone("true".equals(a[1]), "true".equals(a[2])));
        else if ("scanhint".equals(a[0])) out.println(scanHint("true".equals(a[1])));
        else if ("scanask".equals(a[0])) out.println(scanAsk("true".equals(a[1])));
        else if ("active".equals(a[0])) out.println(active(a[1]));
        else if ("later".equals(a[0])) out.println(later(a[1]));
        else if ("forgotten".equals(a[0])) out.println(forgotten(a[1], a[2]));
        else if ("stays".equals(a[0])) out.println(stays(Integer.parseInt(a[1]), "true".equals(a[2])));
        else if ("state".equals(a[0])) out.println(state(a[1], "true".equals(a[2])));
        else if ("scanned".equals(a[0])) out.println(new String[] { "list", "old", "hint", "ask", "say", "tap" }[scanned(Integer.parseInt(a[1]), "true".equals(a[2]))]);
        else if ("reload".equals(a[0])) {
            Reload l = new Reload();
            for (int i = 1; i < a.length; i++) {
                String[] f = a[i].split(":");
                out.println("over".equals(f[0]) ? l.take() : l.look("true".equals(f[0]), "true".equals(f[1])));
            }
        } else {
            WifiSteps w = new WifiSteps("-".equals(a[1]) ? null : a[1], "true".equals(a[2]));
            int r = GOING;
            for (int i = 3; i < a.length && r == GOING; i++) {
                String[] f = a[i].split(":", 3);
                r = w.look(Long.parseLong(f[0]), f[1], f.length > 2 ? f[2] : null);
            }
            out.println((r == DONE ? "done" : r == SAVED ? "saved: " + w.text : r == FAILED ? "failed" + (w.password ? " (password)" : "") + ": " + w.text : w.text));
        }
    }
}
