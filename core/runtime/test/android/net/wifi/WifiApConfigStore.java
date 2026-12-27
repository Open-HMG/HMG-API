package android.net.wifi;

/** Off-car stand-in for tcc897x builds' framework class: only its Apple element builder, which the stock service
 *  never calls (WifiAp.builtIe). The constructor throws: the builder must run on a bare instance. */
public class WifiApConfigStore {
    public WifiApConfigStore() {
        throw new IllegalStateException("needs Android's Wi-Fi service");
    }

    /** Apple's OUI in front, as the real builder's may have */
    public String setDefaultCarPlayIE() {
        return "00a0400000020077";
    }
}
