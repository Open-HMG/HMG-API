#!/bin/sh
# Off-car test of the engine's HTTPS pieces (Http, NativeFetch.Web, Sha256, DnsLookup), then the
# library itself (core/fetch/fetch.c) built for this computer (-DHOST: Linux binds PAN tests to lo,
# other hosts run the portable cases, no SO_MARK or wlan0 here)
# against a local TLS server, when there's a C compiler, the JDK's jni.h and an OpenSSL 1.1+/3
# libssl (HMGAPI_TEST_SSL, or Homebrew's or the system's); skipped otherwise.
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
sh tools/engine-classes.sh "$CP" 2>/dev/null
javac --release 8 -nowarn -cp "$CP" -d "$CP" core/runtime/test/hmgapi/engine/FetchTest.java core/runtime/test/hmgapi/engine/FetchNativeTest.java 2>/dev/null
java -cp "$CP" hmgapi.engine.FetchTest

JH=$(java -XshowSettings:properties -version 2>&1 | sed -n 's/^ *java.home = //p')
SSL=${HMGAPI_TEST_SSL:-}
for s in /opt/homebrew/opt/openssl@3/lib/libssl.dylib /usr/local/opt/openssl@3/lib/libssl.dylib /usr/lib/x86_64-linux-gnu/libssl.so.3 /usr/lib/aarch64-linux-gnu/libssl.so.3 /usr/lib64/libssl.so.3; do
    [ -n "$SSL" ] || { [ -f "$s" ] && SSL=$s; }
done
case $(uname) in Darwin) OS=darwin EXT=dylib ;; *) OS=linux EXT=so ;; esac
if ! command -v cc >/dev/null || [ ! -f "$JH/include/jni.h" ] || [ -z "$SSL" ] || ! command -v keytool >/dev/null; then
    echo "skip  the library on this computer: needs cc, the JDK's jni.h, keytool and an OpenSSL 1.1+/3 libssl (HMGAPI_TEST_SSL)"
    exit 0
fi
cc -DHOST -shared -fPIC -Wall -Werror -I"$JH/include" -I"$JH/include/$OS" -o "$CP/libhmgapi_fetch.$EXT" core/fetch/fetch.c
keytool -genkeypair -alias t -keyalg EC -groupname secp256r1 -dname CN=localhost -validity 2 -storetype PKCS12 \
    -keystore "$CP/ks.p12" -storepass fetchtest -keypass fetchtest >/dev/null 2>&1
java -cp "$CP" hmgapi.engine.FetchNativeTest "$CP/libhmgapi_fetch.$EXT" "$SSL" "$CP/ks.p12" fetchtest

# An interrupted install can leave the previous engine calling the new .so.
# Load the old ABI in its own JVM. Bad addresses fail locally after JNI dispatch.
mkdir "$CP/old"
cat > "$CP/old/NativeFetch.java" <<'JAVA'
package hmgapi.engine;
class NativeFetch {
    static native int fetch(String ssl, String libc, String host, String port, byte[] req, String path, int max, int ms);
    static native int dns(String libc, String server, String port, byte[] query, String path, int ms);
    public static void main(String[] args) {
        System.load(args[0]);
        byte[] data = {1};
        if (fetch(args[1], "libc", "localhost", "443", data, args[2], 1000, 5000) != -11)
            throw new AssertionError("legacy fetch");
        if (dns("libc", "dns.example", "53", data, args[2], 1000) != -3)
            throw new AssertionError("legacy dns");
        System.out.println("ok    previous engine can call both Wi-Fi entry points");
    }
}
JAVA
javac --release 8 -nowarn -d "$CP/old" "$CP/old/NativeFetch.java"
java -cp "$CP/old" hmgapi.engine.NativeFetch "$CP/libhmgapi_fetch.$EXT" "$SSL" "$CP/old/result"
