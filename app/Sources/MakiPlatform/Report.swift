// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The capability report: the menu's Capability Report and the baseline
// `Makiniri --report` prints (F50: no CLI needed). Window titles are
// never read or printed (F33); apps are named, windows only counted.

import Foundation

public struct ReportContext: Sendable {
    public let osVersion: String
    public let appVersion: String
    public let trusted: Bool

    public init(osVersion: String, appVersion: String, trusted: Bool) {
        self.osVersion = osVersion
        self.appVersion = appVersion
        self.trusted = trusted
    }
}

public enum Report {
    public static func render(
        _ context: ReportContext,
        apps: [AppCapability],
        surfaces: [(PrivateSurface, SurfaceState)]
    ) -> String {
        var lines = [
            "Makiniri \(context.appVersion) capability report",
            "macOS: \(context.osVersion)",
            "Accessibility granted to Makiniri: \(context.trusted ? "yes" : "no")",
            "",
            "Apps (\(apps.count)): access, windows, raw AXError, name, bundle id",
        ]
        lines += apps.map(line(for:))
        lines += ["", "Summary: " + summary(apps), "", "Private surfaces (none is called in this build):"]
        lines += surfaces.map { "  \($0.0.symbol): \($0.1.label); without it: \($0.0.baseline)" }
        return lines.joined(separator: "\n") + "\n"
    }

    static func line(for app: AppCapability) -> String {
        let access = app.access.rawValue.padding(toLength: 11, withPad: " ", startingAt: 0)
        return "  \(access) \(app.windows)\t\(app.axError)\t\(app.name)\t\(app.bundleID ?? "-")"
    }

    static func summary(_ apps: [AppCapability]) -> String {
        Access.allCases
            .map { access in "\(apps.filter { $0.access == access }.count) \(access.rawValue)" }
            .joined(separator: ", ")
    }
}
