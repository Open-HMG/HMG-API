package hmgapi.vehicle;

/** The cluster's shared battery-info reply and request cooldown. */
final class BatteryInfo {
    private static final long INTERVAL_MS = 2000;
    private int[] packet;
    private long receivedAt;
    private long requestedAt = -INTERVAL_MS;

    synchronized void received(int[] values, long now) {
        if (packet == null) {
            System.out.println("vehicle: battery info, first values: " + java.util.Arrays.toString(values));
        }
        packet = values;
        receivedAt = now;
    }

    synchronized void clear() {
        packet = null;
    }

    synchronized int[] fresh(long now) {
        return now - receivedAt < INTERVAL_MS ? packet : null;
    }

    /** Claim the request before calling the cluster, so a failed call also observes the cooldown. */
    synchronized boolean beginRequest(long now) {
        if (fresh(now) != null || now - requestedAt < INTERVAL_MS) return false;
        requestedAt = now;
        return true;
    }

    static int packTempMin(int[] values) {
        // Pack temperature remains usable while the energy and range fields are waking up, except a
        // 0 then: it can't be told from a placeholder, and a false 0 C would read as a cold pack.
        if (!hasData(values) || values[1] < -40 || values[1] > 60) return Integer.MIN_VALUE;
        if (values[2] == 0xffff && values[1] == 0) return Integer.MIN_VALUE;
        return values[1];
    }

    static int rangeKm(int[] values) {
        if (!hasData(values) || values[2] == 0xffff || values[6] < 0 || values[6] >= 0xffff) return -1;
        return values[6];
    }

    /** Wh per HEV BMS_EVENERGYCAPA unit: 2 (E-GMP: 38700 on a 77.4 kWh Ioniq 5); 1 on the Creta Electric (51400 on its 51.4 kWh pack). */
    static int capacityWhPerUnit(String model) {
        return model.startsWith("SU2IEV") ? 1 : 2;
    }

    /**
     * A car whose cluster battery info never carries the range (the Creta Electric: its range,
     * energy and SOC bytes are always 0xff), and whose EV app reads it from HEV
     * ADDED_DIST_DATC_OFF instead.
     */
    static boolean rangeFromHev(String model) {
        return model.startsWith("SU2IEV");
    }

    /**
     * The range in HEV ADDED_DIST_DATC_OFF (bits 8-23, km; bits 0-7 are what turning the climate
     * off would add, as the EV app's dte_tot), -1 if unknown: not read, 0, over 1000, or hidden
     * (DISPLAY_DTE_OFF 1).
     */
    static int hevRangeKm(int added, int dteOff) {
        if (added <= 0 || dteOff == 1) return -1;
        int km = (added >> 8) & 0xffff;
        return km > 0 && km <= 1000 ? km : -1;
    }

    private static boolean hasData(int[] values) {
        if (values == null || values.length != 8) return false;
        // The cluster can send an all-zero packet before the BMS has reported after startup.
        for (int value : values) if (value != 0) return true;
        return false;
    }
}
