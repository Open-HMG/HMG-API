package hmgapi.app;

/**
 * What the second hotspot (ap2 mode) waits for, from hmgapid ap2 waiting: after-wifi (on by default, and it
 * comes on with the restart after home Wi-Fi first connects), after-restart (the next one starts it) or no.
 * Plain Java, so core/app/wifi-test.sh runs it off-car.
 */
final class Ap2Wait {
    static final String WIFI = "after-wifi", RESTART = "after-restart", NO = "no";

    /** hmgapid's answer; an older one doesn't know the question (exit 2) */
    static String word(int code, String out) {
        String w = out.trim();
        return code == 0 && (WIFI.equals(w) || RESTART.equals(w)) ? w : NO;
    }

    /** under its switch, or null */
    static String text(String word) {
        return WIFI.equals(word) ? "Comes on by itself with the restart after home Wi-Fi first connects. Turn it on to have it sooner."
                : RESTART.equals(word) ? "The second hotspot starts when the head unit restarts. Switching the car off and on may not restart it."
                : null;
    }

    /** a way to say no to it: the switch shows off already while it comes by itself */
    static boolean refusable(String word, boolean on) {
        return WIFI.equals(word) || (RESTART.equals(word) && !on);
    }

    /** connected: what's added when a restart starts it, or "" */
    static String connected(String word) {
        return RESTART.equals(word) ? "\n\nThe second hotspot, which keeps wireless CarPlay and Android Auto on next to home Wi-Fi, starts when "
                + "the head unit restarts." : "";
    }

    /** for the test: <exit code> <answer> <the switch: on|off> */
    public static void main(String[] a) {
        String w = word(Integer.parseInt(a[0]), a[1]);
        System.out.println(w + "|" + text(w) + "|" + refusable(w, "on".equals(a[2])) + "|" + connected(w).trim());
    }
}
