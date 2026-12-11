// SPDX-FileCopyrightText: 2026 AwsomeFox <https://github.com/AwsomeFox>
// SPDX-License-Identifier: MPL-2.0

package android.net;

/** test stand-in */
public class LocalSocketAddress {
    public enum Namespace { ABSTRACT, RESERVED, FILESYSTEM }

    final String name;

    public LocalSocketAddress(String name, Namespace ns) {
        this.name = name;
    }
}
