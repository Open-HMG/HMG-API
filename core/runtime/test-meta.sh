# SPDX-FileCopyrightText: 2026 AwsomeFox <https://github.com/AwsomeFox>
# SPDX-License-Identifier: AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception

# Sourced by the engine's off-car tests (engine-test.sh, safety-test.sh, overlap-test.sh), with $R the
# simulated root. Off the unit the engine (FileMeta) keeps a file's real mode, and its owner and SELinux
# label in $R/meta.txt, one "<path> <uid> <gid> <context|->" per line.

# own <path>: "<mode> <uid> <gid> <context>" of $R<path>; a file with no meta.txt line is "0 0 -"
own() {
    m=$(python3 -c 'import os, sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o7777)[2:])' "$R$1")
    o=$(grep "^$1 " "$R/meta.txt" 2>/dev/null | sed "s#^$1 ##")
    echo "$m ${o:-0 0 -}"
}
