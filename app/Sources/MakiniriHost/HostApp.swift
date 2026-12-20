// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Makiniri: with no option, the menu-bar app that tiles (D17).
// `--report` prints the capability report and exits, which records the
// macOS baseline from the signed binary without any interaction (and
// moves nothing). Other options are the tiling command line.

import AppKit
import MakiniriPlatform
import Tiling

@MainActor
public enum HostApp {
    /// What Makiniri is, in one paragraph: the welcome, Settings and
    /// About all say it.
    static let about = "Makiniri places your windows side by side in a row that scrolls, "
        + "so every window keeps its size and none hides another."

    /// Whether `bundle` is the App Store's build (its Info.plist says
    /// so): the App Store then updates it.
    static func fromStore(_ bundle: Bundle) -> Bool {
        bundle.object(forInfoDictionaryKey: "MakiniriDistribution") as? String == "App Store"
    }

    /// Makiniri's website.
    static let home = "makiniri.com"

    /// Show `window` in front of every app's. Asking macOS to make
    /// Makiniri the active app is not enough: it may say no while another
    /// app is in front, and the window then opens behind it.
    static func bringFront(_ window: NSWindow) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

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

    /// The layout model beside this binary, or `MAKINIRI_STRIP`.
    static var strip: URL {
        TileApp.enginePath(ProcessInfo.processInfo.environment, CommandLine.arguments[0])
    }

    /// Run Makiniri. Returns an exit status when a command-line mode ends;
    /// the menu-bar app ends the process itself.
    public static func run(_ arguments: [String]) -> Int32 {
        if arguments.contains("--report") {
            print(report(), terminator: "")
            return 0
        }
        if arguments.count > 1 {
            let outcome = TileApp.run(arguments: arguments, environment: ProcessInfo.processInfo.environment,
                                      executable: arguments[0])
            FileHandle.standardError.write(Data((outcome.message.isEmpty ? "" : "Makiniri: \(outcome.message)\n").utf8))
            return outcome.status
        }
        let app = NSApplication.shared
        let delegate = HostDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        return 0
    }
}
