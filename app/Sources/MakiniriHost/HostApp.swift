// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The 0.0.1 host: a menu-bar app that observes and can always stop.
// It changes no window (plan P0.1). `--report` prints the capability
// report and exits, which records the macOS baseline from the signed
// binary without any interaction.

import AppKit
import MakiniriPlatform

@MainActor
public enum HostApp {
    /// The bundle's version, or "dev" for an unbundled build.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    /// The capability report as it stands now.
    static func report() -> String {
        let context = ReportContext(
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            appVersion: version,
            trusted: Observer.isTrusted()
        )
        return Report.render(context, apps: Observer.survey(), surfaces: PrivateSurfaces.inventory())
    }

    /// Print the report for `--report`; otherwise run the menu-bar app.
    public static func run(_ arguments: [String]) {
        if arguments.contains("--report") {
            print(report(), terminator: "")
            return
        }
        let app = NSApplication.shared
        let delegate = HostDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
