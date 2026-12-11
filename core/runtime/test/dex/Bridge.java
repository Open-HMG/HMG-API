// SPDX-FileCopyrightText: 2026 VysseCodes <https://github.com/VysseCodes>
// SPDX-License-Identifier: AGPL-3.0-or-later WITH LicenseRef-HMG-API-mod-exception

package t;

// A bridge method: call() returning Object (made by javac) beside call() returning Integer, the
// same name and parameters. Integer sorts first in the dex, so a key without the return type
// kept only the bridge, which names no field, and lost the real call()'s access of yes.
public class Bridge implements java.util.concurrent.Callable<Integer> {
    Integer yes;

    public Integer call() {
        return yes;
    }
}
