#!/bin/sh
# Off-car test of what the Logs tab's filters show, the sources' names and its line about the
# log keeper (core/app/java/hmgapi/app/LogFilter.java).
set -e
cd "$(dirname "$0")/../.."
CP=$(mktemp -d); trap 'rm -rf "$CP"' EXIT
mkdir -p "$CP/src"
cat > "$CP/src/LogsTest.java" <<'J'
package hmgapi.app;

public class LogsTest {
    public static void main(String[] a) {
        if ("keeper".equals(a[0])) {
            System.out.println(LogFilter.keeperProblem(a[1]));
            return;
        }
        StringBuilder b = new StringBuilder(LogFilter.label(a[1])).append(':');   // the filters that show a line from a[1] at level a[2]
        for (int i = 0; i < LogFilter.FILTERS.length; i++) if (LogFilter.shows(i, a[1], a[2].charAt(0))) b.append(' ').append(LogFilter.FILTERS[i]).append(',');
        System.out.println(b);
    }
}
J
javac -encoding UTF-8 --release 8 -Xlint:-options -nowarn -d "$CP" core/app/java/hmgapi/app/LogFilter.java "$CP/src/LogsTest.java"
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$2], got [$3]"; fail=1; fi; }
has() { case "$3" in *"$2"*) echo "ok    $1" ;; *) echo "FAIL  $1: wanted [$2] in [$3]"; fail=1 ;; esac; }
t() { java -cp "$CP" hmgapi.app.LogsTest "$@"; }

check "HMG-API's own line" "HMG-API: Everything, HMG-API," "$(t shows hmgapi I)"
check "the Wi-Fi keeper's" "Wi-Fi: Everything, HMG-API, Wi-Fi," "$(t shows hmgapi:wifi I)"
check "the network keeper's warning" "Network: Everything, HMG-API, Network, Warnings," "$(t shows hmgapi:net W)"
check "hmgapid's" "hmgapid: Everything, HMG-API, Services," "$(t shows hmgapi:daemon I)"
check "a mod's error" "wireless: Everything, Mods, Warnings," "$(t shows wireless E)"
check "a mod whose name starts like HMG-API's: a mod" "hmgapi-extra: Everything, Mods," "$(t shows hmgapi-extra I)"
check "the log keeper runs: nothing to say" null "$(t keeper "hmgapi net running 310 0
hmgapi log running 321 0")"
has "... given up: said, with its state" "isn't running (failed)" "$(t keeper "hmgapi log failed 0 5")"
has "... not listed: said" "isn't running (hmgapid doesn't list it)" "$(t keeper "hmgapi net running 310 0
other log running 5 0")"
# above the log, not in it: the log opens at its end, so its first line would be out of sight
if grep -q 'notice.setText(keeper' core/app/java/hmgapi/app/LogsTab.java && ! grep -q 'append(s, keeper' core/app/java/hmgapi/app/LogsTab.java; then
    echo "ok    the log keeper's line is above the log"
else
    echo "FAIL  LogsTab: the log keeper's line belongs in its own view above the log"; fail=1
fi
[ $fail = 0 ] && echo "all logs tab checks passed"
exit $fail
