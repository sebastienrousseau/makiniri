// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import MakiniriPlatform
import Testing

struct PrivacyPaneTests {
    static func macOS(_ major: Int, _ minor: Int) -> OperatingSystemVersion {
        OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
    }

    @Test func theListIsNamedAsTheRunningMacOSNamesIt() {
        #expect(PrivacyPane.name(on: Self.macOS(26, 4)) == "Accessibility")
        #expect(PrivacyPane.name(on: Self.macOS(27, 2)) == "Accessibility")
        #expect(PrivacyPane.name(on: Self.macOS(27, 3)) == "System & App Protection Override")
        #expect(PrivacyPane.name(on: Self.macOS(28, 0)) == "System & App Protection Override")
        #expect(PrivacyPane.path(on: Self.macOS(27, 3))
            == "System Settings > Privacy & Security > System & App Protection Override")
    }
}
