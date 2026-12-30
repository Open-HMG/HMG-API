package hmgapi.app;

/**
 * What the Wi-Fi page says about home Wi-Fi now (public/wifi.json, docs/wifi-ap2.md) and about hmgapid's
 * answers. beside: the second hotspot (ap2 mode) runs next to home Wi-Fi; clash: off because the home network
 * uses that hotspot's addresses; on: home Wi-Fi has the car's client, joined or not. Plain Java, so
 * core/app/wifi-now-test.sh runs it off-car.
 */
final class WifiNow {
    String state = "off";
    int rssi, freq;
    boolean beside, clash, on;

    /** on a network: up, or joined with a route or DNS step refused */
    boolean joined() {
        return "up".equals(state) || "failed".equals(state);
    }

    /** there's something to go back from: from the first search on, not only once joined */
    boolean back() {
        return joined() || on;
    }

    /** Connect now can do something: not joined, not searching for it already, not refused for the addresses */
    boolean connect() {
        return !joined() && !(on && "searching".equals(state)) && !clash;
    }

    String words() {
        if (clash) return "off: your network uses the same addresses as the CarPlay and Android Auto hotspot. Restart the head unit, then both work";
        if ("up".equals(state)) return "connected, " + rssi + " dBm, " + freq + " MHz";
        if ("waiting".equals(state)) return beside ? "the car is on: home Wi-Fi joins once it's off, or with Connect now in P" : "the car is on: home Wi-Fi waits until it's off";
        if ("projection".equals(state)) return "waiting: the car's Wi-Fi is kept for CarPlay and Android Auto, for up to 30 minutes";
        if ("searching".equals(state)) return "looking for a saved network";
        if ("paused".equals(state)) return "paused: your network's channel can't be shared with the CarPlay and Android Auto hotspot. It joins again when projection ends, at the latest";
        if ("nonetworks".equals(state)) return "no saved networks yet";
        if ("nolease".equals(state)) return "joined, waiting for an address";
        if ("failed".equals(state)) return "joined, but its routes or DNS couldn't be set up, so mods have no internet through it (tried again at every check)";
        if ("stock".equals(state)) return "the car's own Wi-Fi settings have the Wi-Fi";
        if ("apply".equals(state)) return "on, but the car's Wi-Fi client isn't yet: tap Apply changes, then restart the head unit";
        return state;
    }

    /** what it means for the phone */
    String phone() {
        return beside ? "Wireless CarPlay and Android Auto keep their own hotspot." : back() ? "Wireless CarPlay and Android Auto are off until this ends."
                : "Wireless CarPlay and Android Auto work as usual.";
    }

    /** under Connect now: how long it lasts */
    String lasts() {
        return beside ? "Connect now starts in P. It looks for your network until you shift out of P, tap Back, the head unit restarts, or the minutes "
                + "are up; with a phone on the CarPlay and Android Auto hotspot, for 5 minutes at most. Once connected, it stays on while you drive. "
                + "You can leave this app meanwhile."
                : "Connect now works in P, until you shift out of P, tap Back, the head unit restarts, or the minutes are up. You can leave this app meanwhile.";
    }

    /** what the second hotspot still waits for (hmgapid ap2 waiting), or "" (nothing, or an hmgapid from before it) */
    static String second(String waiting) {
        if ("after-wifi".equals(waiting)) return "Waiting for home Wi-Fi: once it has connected, the second hotspot starts with the next restart. "
                + "Until then the car's own hotspot is used.";
        if ("after-restart".equals(waiting)) return "Starts with the next restart of the head unit. Until then the car's own hotspot is used.";
        return "";
    }

    /** hmgapid's answer to a switch says it takes a restart */
    static boolean restarts(String out) {
        return out.contains("next restart");
    }

    /** what hmgapid adds under "saved: ..." or "forgotten: ..." (the running client didn't take it) or a switch's "on" or "off", or "" */
    static String note(String out) {
        String s = out.trim();
        int n = s.indexOf('\n');
        if (n < 0) return "";
        s = s.substring(n).trim();
        return s.substring(0, 1).toUpperCase(java.util.Locale.ROOT) + s.substring(1) + (s.endsWith(".") ? "" : ".");
    }

    /** a network saved (hmgapid's answer) */
    String saved(String out) {
        String n = note(out);
        return "Saved. " + (!n.isEmpty() ? n : on && "searching".equals(state) ? "The head unit is looking for it now."
                : "The head unit joins it the next time the car is off in range, or with Connect now in P.");
    }

    /** for the test: words|phone|lasts|buttons|saved <state> <flags: b beside, c clash, o on> [<answer>] | note <answer> | second <waiting> | restarts <answer> */
    public static void main(String[] a) {
        if ("note".equals(a[0])) {
            System.out.println(note(a[1]));
            return;
        }
        if ("second".equals(a[0]) || "restarts".equals(a[0])) {
            System.out.println("second".equals(a[0]) ? second(a[1]) : String.valueOf(restarts(a[1])));
            return;
        }
        WifiNow w = new WifiNow();
        w.state = a[1];
        w.rssi = -61;
        w.freq = 5180;
        w.beside = a[2].contains("b");
        w.clash = a[2].contains("c");
        w.on = a[2].contains("o");
        System.out.println("words".equals(a[0]) ? w.words() : "phone".equals(a[0]) ? w.phone() : "lasts".equals(a[0]) ? w.lasts()
                : "saved".equals(a[0]) ? w.saved(a[3]) : (w.connect() ? "connect " : "") + (w.back() ? "back" : ""));
    }
}
