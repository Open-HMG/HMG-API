# Shared build settings, sourced by build.sh and the tests.
SDK=${ANDROID_HOME:-$HOME/Android}
BT=$(ls -d "$SDK"/build-tools/* 2>/dev/null | tail -1)
D8="$BT/d8"
ANDROID_JAR=$(ls "$SDK"/platforms/android-*/android.jar 2>/dev/null | tail -1)   # compile only; code uses API 19
# freestanding static ARM (no libc): hmgapid, the zygote wrapper, lpatch
ARM_STATIC="--target=armv7a-linux-gnueabi -mthumb -march=armv7-a -mfloat-abi=soft -Os \
  -ffreestanding -fno-builtin -nostdlib -static -fno-stack-protector -fuse-ld=lld \
  -Wl,-e,_start -Wl,--build-id=none"
APP_KEY=${HMGAPI_KEY:-$HOME/hmg-private/keys/leafia-app.p12}
# javac: JDK 17, as CI. javac 21 and later write a MethodParameters entry with no names for an
# inner class's constructor (even with --release 8), and d8 8.2 (build-tools 34) crashes on it
# ("String.length()" ... is null). The code targets Android 4.4 through --release 8 and
# --min-api 19 either way. JAVAC overrides; otherwise the first JDK 17 found, else plain javac
# (jdk_check says so before a build).
# "command": JAVAC=javac (or a second source of this file) names the program on PATH, never the
# javac function below, which would call itself
javac_major() { command "$1" -version 2>&1 | while read -r n v; do [ "$n" = javac ] && echo "${v%%.*}"; done; }
if [ -z "${JAVAC:-}" ]; then
    for j in "${JAVA17_HOME:-}" "${JAVA_HOME:-}" /usr/lib/jvm/temurin-17-jdk /usr/lib/jvm/java-17-openjdk \
        /usr/lib/jvm/java-17-openjdk-amd64 /usr/lib/jvm/java-17 \
        "$( [ -x /usr/libexec/java_home ] && /usr/libexec/java_home -v 17 2>/dev/null)"; do
        [ -n "$j" ] && [ -x "$j/bin/javac" ] && [ "$(javac_major "$j/bin/javac")" = 17 ] && { JAVAC=$j/bin/javac; break; }
    done
    JAVAC=${JAVAC:-$(command -v javac || echo javac)}
fi
javac() { command "$JAVAC" "$@"; }   # every javac below (build.sh, build-mod.sh, the tests) is this one
jdk_check() {   # before a build that runs d8
    m=$(javac_major "$JAVAC")
    case $m in
        ''|1[0-9]|20) ;;
        *) echo "javac $m: d8 can't read what javac 21 and later write. Install JDK 17 (CI uses it), or point JAVAC (or JAVA17_HOME) at one."; return 1 ;;
    esac
}
