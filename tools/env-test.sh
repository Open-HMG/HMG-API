#!/bin/sh
# tools/env.sh's javac choice and check, with fake javacs: JAVAC=javac (the program on PATH, not
# env.sh's own javac function), JAVAC as a path, JAVA17_HOME, and a javac 21+ refused.
# Each case under every shell here (sh, bash, dash), with a time limit: a javac that calls itself
# never ends.
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
fake() {   # dir, major version: a javac that says its version and, when compiling, "compiled"
    mkdir -p "$1/bin"
    printf '#!/bin/sh\n[ "$1" = -version ] && { echo "javac %s.0.9" >&2; exit 0; }\necho compiled\n' "$2" > "$1/bin/javac"
    chmod 755 "$1/bin/javac"
}
fake "$T/j17" 17
fake "$T/j25" 25
ENV=$PWD/tools/env.sh
TO=; command -v timeout > /dev/null && TO="timeout 20"   # none on macOS: a loop there ends in a stack overflow
# run: shell, PATH dir, extra env..., -- script
run() {
    s=$1 p=$2; shift 2
    out=$(env -i HOME="$T" PATH="$p:/usr/bin:/bin" "$@" $TO "$s" -c '. "$0"; '"$SCRIPT" "$ENV" 2>&1); rc=$?
}
for s in sh bash dash; do
    command -v $s > /dev/null || { echo "skip  $s (not here)"; continue; }
    SCRIPT='jdk_check && javac -d x A.java'
    run $s "$T/j17/bin" JAVAC=javac
    check "$s: JAVAC=javac runs the javac on PATH" "0 compiled" "$rc $out"
    run $s "$T/j17/bin" JAVAC="$T/j17/bin/javac"
    check "$s: JAVAC as a path" "0 compiled" "$rc $out"
    run $s /nonexistent JAVA17_HOME="$T/j17" JAVA_HOME=/nonexistent
    check "$s: JAVA17_HOME's javac 17" "0 compiled" "$rc $out"
    SCRIPT='jdk_check'
    run $s "$T/j25/bin" JAVAC=javac
    check "$s: javac 25 refused" "1 javac 25: d8 can't read what javac 21 and later write. Install JDK 17 (CI uses it), or point JAVAC (or JAVA17_HOME) at one." "$rc $out"
done
exit $fail
