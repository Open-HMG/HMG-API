#!/bin/sh
# HMG-API's icon (its app-menu tile and the app's own icon) in the stock tile style
# (tools/mkicon.sh): the logo's H as seven cells, its centre cell round (docs/img/hmgapi-glyph.svg),
# and the same with the centre hollow while something waits for the owner (safe mode on, updates
# found: docs/img/hmgapi-glyph-attention.svg, served by the launcher hook, HmgApi.icon). Day and
# night, normal and greyed out, for hdpi (the head units' density, as the launcher's own tiles).
set -e
cd "$(dirname "$0")/.."
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
tools/mkicon.sh docs/img/hmgapi-glyph.svg "$W/full" 66 >/dev/null
tools/mkicon.sh docs/img/hmgapi-glyph-attention.svg "$W/attention" 66 >/dev/null
R=core/app/res
mkdir -p $R/drawable-hdpi $R/drawable-night-hdpi
cp "$W/full/icon.png" $R/drawable-hdpi/ic_hmgapi.png
cp "$W/full/icon_disabled.png" $R/drawable-hdpi/ic_hmgapi_disabled.png
cp "$W/attention/icon.png" $R/drawable-hdpi/ic_hmgapi_attention.png
cp "$W/full/icon_night.png" $R/drawable-night-hdpi/ic_hmgapi.png
cp "$W/full/icon_disabled_night.png" $R/drawable-night-hdpi/ic_hmgapi_disabled.png
cp "$W/attention/icon_night.png" $R/drawable-night-hdpi/ic_hmgapi_attention.png
echo "$R/drawable-hdpi, $R/drawable-night-hdpi: ic_hmgapi.png ic_hmgapi_disabled.png ic_hmgapi_attention.png"
