// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Where a person allows Makiniri to control windows. macOS 27.3 renamed
// the list: its Privacy & Security pane calls it "System & App
// Protection Override", and "Accessibility" now lists only assistive
// tools, where Makiniri cannot be added (read from the pane's own
// strings on 27.3, 2026-12-20). The link `Privacy_Accessibility` opens
// the right list on both.

import Foundation

public enum PrivacyPane {
    /// The list's name on `version`, the running macOS by default.
    public static func name(on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion)
        -> String {
        let renamed = (version.majorVersion, version.minorVersion) >= (27, 3)
        return renamed ? "System & App Protection Override" : "Accessibility"
    }

    /// Its place in System Settings.
    public static func path(on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion)
        -> String {
        "System Settings > Privacy & Security > \(name(on: version))"
    }
}
