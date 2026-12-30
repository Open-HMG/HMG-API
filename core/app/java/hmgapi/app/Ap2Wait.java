package hmgapi.app;

import java.util.Locale;

/**
 * What the second hotspot (ap2 mode), when it's on, still waits for, from hmgapid ap2 waiting: after-wifi (the owner's
 * option ap2_after_wifi: home Wi-Fi's first connection, then a restart), after-restart (the next one starts it) or no.
 * And hmgapid's answer when that option is changed. Plain Java, so core/app/wifi-test.sh runs it off-car.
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
        return WIFI.equals(word) ? "Waiting for home Wi-Fi: once it has connected, the second hotspot starts with the next restart. "
                + "Until then the car's own hotspot is used."
                : RESTART.equals(word) ? "The second hotspot starts when the head unit restarts. Until then the car's own hotspot is used. "
                + "Switching the car off and on may not restart it."
                : null;
    }

    /** connected: what's added when a restart starts it, or "" */
    static String connected(String word) {
        return RESTART.equals(word) ? "\n\nThe second hotspot, which keeps wireless CarPlay and Android Auto on next to home Wi-Fi, starts when "
                + "the head unit restarts." : "";
    }

    /** the option changed: hmgapid's answer says it takes a restart */
    static boolean restarts(String out) {
        return out.contains("next restart");
    }

    /** ... and what it says under "on" or "off", as a sentence, or "" */
    static String note(String out) {
        String s = out.trim();
        int n = s.indexOf('\n');
        if (n < 0) return "";
        s = s.substring(n).trim();
        return s.substring(0, 1).toUpperCase(Locale.ROOT) + s.substring(1) + (s.endsWith(".") ? "" : ".");
    }

    /** for the test: <exit code> <answer> | option <answer> */
    public static void main(String[] a) {
        if ("option".equals(a[0])) {
            System.out.println(restarts(a[1]) + "|" + note(a[1]));
            return;
        }
        String w = word(Integer.parseInt(a[0]), a[1]);
        System.out.println(w + "|" + text(w) + "|" + connected(w).trim());
    }
}
