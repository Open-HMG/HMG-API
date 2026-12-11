// SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
// SPDX-License-Identifier: AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception

package libcore.io;

/**
 * Compile-only signature of the car's libcore.io.Libcore (core.jar, on the boot
 * classpath): never in hmgapi-hook.jar; the car's own class is used at run time.
 */
public final class Libcore {
    private Libcore() {}

    public static Os os;
}
