#!/bin/sh
# Off-car check: nothing that runs on the head unit (the hook jar's classes: hmgapi.engine, hmgapi.hook
# and the rest of core/runtime/java) uses a Java API the unit's Android 4.4 (API 19) doesn't have. javac
# builds them against a desktop JDK, so a call into java.nio.file (Files.readAllBytes, File.toPath) or
# java.util.function compiles and passes the off-car tests, then throws NoClassDefFoundError or
# NoSuchMethodError on the unit. Reads the constant pool of every class (javap -v): a class named there
# or a method called is what the unit has to resolve. A name only in a string (Class.forName, guarded
# off-car code) isn't in it, so FileMeta's reflection is fine.
# The engine package always (compiled here, as the other tests do); the whole runtime when ./build.sh
# runtime has left out/classes.
cd "$(dirname "$0")/../.."
CP=$(mktemp -d)
trap 'rm -rf "$CP"' EXIT
sh tools/engine-classes.sh "$CP"
fail=0
# what API 19 lacks, as constant-pool text (javap prints classes as a/b/C and methods as a/b/C.m:(...)...)
BAD='java/nio/file/|java/util/function/|java/util/stream/|java/util/Base64|java/time/|java/util/Optional|java/util/concurrent/CompletableFuture|java/io/File[.]toPath'
scan() {   # <what> <dir>
    list=$(cd "$2" && find . -name '*.class' | LC_ALL=C sort)
    [ -n "$list" ] || { echo "FAIL  $1: no classes in $2"; fail=1; return; }
    out=$(cd "$2" && javap -v -p $list 2>&1 | awk -v bad="$BAD" '
        /^Classfile / { c = $2; sub(/^.*\/hmgapi\//, "hmgapi/", c); sub(/^.*\/x\//, "x/", c) }
        / = (Class|Methodref|InterfaceMethodref|Fieldref) / && $0 ~ bad { m = $0; sub(/^.*\/\/ */, "", m); print c ": " m }' | LC_ALL=C sort -u)
    if [ -n "$out" ]; then
        echo "FAIL  $1: uses APIs Android 4.4 doesn't have:"; echo "$out" | sed 's/^/        /'; fail=1
    else
        echo "ok    $1: nothing newer than Android 4.4 ($(echo "$list" | grep -c .) classes)"
    fi
}
scan "the engine (hmgapi.engine)" "$CP"
if [ -d out/classes/hmgapi ]; then scan "the hook jar's classes (out/classes)" out/classes
else echo "skip  the hook jar's classes: no out/classes (./build.sh runtime)"; fi
# the check itself: a class that calls Files.readAllBytes is caught
T=$(mktemp -d); mkdir -p "$T/src/x" "$T/cls"
printf 'package x; public class Bad { static byte[] r(java.io.File f) throws Exception { return java.nio.file.Files.readAllBytes(f.toPath()); } }\n' > "$T/src/x/Bad.java"
javac -nowarn -d "$T/cls" "$T/src/x/Bad.java" 2>/dev/null
was=$fail; out=$(scan "a class using java.nio.file" "$T/cls"); fail=$was
case $out in *"java/nio/file/Files.readAllBytes"*"java/io/File.toPath"*|*"java/io/File.toPath"*"java/nio/file/Files"*) echo "ok    the check catches java.nio.file and File.toPath" ;; *) echo "FAIL  the check missed a java.nio.file call: $out"; fail=1 ;; esac
rm -rf "$T"
exit $fail
