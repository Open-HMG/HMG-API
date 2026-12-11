// SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
// SPDX-License-Identifier: AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception

package libcore.io;

/** Compile-only signature of the car's libcore.io.ErrnoException. */
public final class ErrnoException extends Exception {
    public ErrnoException(String functionName, int errno) {
        super(functionName);
    }
}
