package hmgapi.app;

/**
 * What the Wi-Fi page says about home Wi-Fi now (public/wifi.json, docs/wifi-ap2.md) and which buttons it has.
 * beside: the second hotspot (ap2 mode) runs next to home Wi-Fi; clash: off because the home network uses that
 * hotspot's addresses; on: home Wi-Fi has the car's client, joined or not. Plain Java, so
 * core/app/wifi-now-test.sh runs it off-car.
 */
final class WifiNow {
    String state = "off";
    int rssi, freq;
    boolean beside, clash, on;

    /** the state for WifiSteps, which tells the two reasons for "paused" apart */
    String step() {
        return WifiSteps.state(state, clash);
    }

    /** on a network: up, or joined with a route or DNS step refused */
    boolean joined() {
        return "up".equals(state) || "failed".equals(state);
    }

    /** there's something to go back from: from the first search on, not only once joined */
    boolean back() {
        return on || WifiSteps.active(step());
    }

    /** Connect now can do something: not joined, not searching for it already, not refused for the addresses */
    boolean connect() {
        return !joined() && !"nolease".equals(state) && !"searching".equals(state) && !clash;
    }

    /** current: the network it's on, or "" */
    String words(String current) {
        if (clash) return "off: your network uses the same addresses as the CarPlay and Android Auto hotspot. Restart the head unit, then both work";
        if ("up".equals(state)) return "connected" + (current.isEmpty() ? "" : " to " + current) + ", " + (freq < 3000 ? "2.4" : "5") + " GHz, " + rssi + " dBm";
        if ("waiting".equals(state)) return beside ? "the car is on: home Wi-Fi joins once it's off, or when you connect here in P" : "the car is on: home Wi-Fi waits until it's off";
        if ("projection".equals(state)) return "waiting: the car's Wi-Fi is kept for CarPlay and Android Auto, for up to 30 minutes";
        if ("searching".equals(state)) return "looking for your network";
        if ("paused".equals(state)) return "paused: your network's channel can't be shared with the CarPlay and Android Auto hotspot. It joins again when projection ends, at the latest";
        if ("nonetworks".equals(state)) return "no saved networks yet";
        if ("nolease".equals(state)) return "joined, waiting for an address";
        if ("failed".equals(state)) return "joined, but its routes or DNS couldn't be set up, so mods have no internet through it (tried again at every check)";
        if ("stock".equals(state)) return "the car's own Wi-Fi settings have the Wi-Fi";
        if ("apply".equals(state)) return "on, but the car's Wi-Fi client isn't yet: tap Apply changes, then restart the head unit";
        return state;
    }

    /** under the time limit: when connecting here works, and how long it lasts */
    String lasts() {
        return beside ? "It starts in P, with the car on or off, and looks for your network until you shift out of P, tap Back, the head unit restarts, or the "
                + "time is up; with a phone on the CarPlay and Android Auto hotspot, for 5 minutes at most. Once connected, it stays on while you drive. "
                + "You can leave this app meanwhile."
                : "It works in P, with the car on or off, until you shift out of P, tap Back, the head unit restarts, or the time is up. You can leave this app meanwhile.";
    }

    /** for the test: words|lasts|buttons|step <state> <flags: b beside, c clash, o on> [<network>] */
    public static void main(String[] a) {
        WifiNow w = new WifiNow();
        w.state = a[1];
        w.rssi = -61;
        w.freq = 5180;
        w.beside = a[2].contains("b");
        w.clash = a[2].contains("c");
        w.on = a[2].contains("o");
        System.out.println("words".equals(a[0]) ? w.words(a.length > 3 ? a[3] : "") : "lasts".equals(a[0]) ? w.lasts() : "step".equals(a[0]) ? w.step()
                : (w.connect() ? "connect " : "") + (w.back() ? "back" : ""));
    }
}
