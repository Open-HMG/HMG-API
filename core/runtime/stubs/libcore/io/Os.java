// SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
// SPDX-License-Identifier: AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception

package libcore.io;

/** Compile-only: the one call HMG-API uses of the car's libcore.io.Os. */
public interface Os {
    void close(java.io.FileDescriptor fd) throws ErrnoException;
}
