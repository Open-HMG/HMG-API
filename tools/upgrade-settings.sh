#!/bin/sh
# A mod's settings.json to schema 2 (docs/settings.md): what each setting must say about itself.
#   tools/upgrade-settings.sh <mod dir>           shows what schema 2 makes of it
#   tools/upgrade-settings.sh <mod dir> --write   writes it (the old file stays as settings.json.v1)
# In the mod SDK it's bin/upgrade-settings.sh and uses lib/hmgapi-engine.jar.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
D=${1:?usage: upgrade-settings.sh <mod dir> [--write]}
if [ -f "$HERE/../lib/hmgapi-engine.jar" ]; then
    CP=$HERE/../lib/hmgapi-engine.jar
else
    CP=$HERE/../out/engine-host
    mkdir -p "$CP" && javac --release 8 -Xlint:-options -nowarn -d "$CP" "$HERE"/../core/runtime/java/hmgapi/engine/*.java 2>/dev/null
fi
shift
HMGAPI_HOST=1 exec java -cp "$CP" hmgapi.engine.Engine settings-upgrade "$D" "$@"
