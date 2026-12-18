// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Per-app widths (niri's default-column-width): the rules file, the
// menu, and a fixture window opening and resizing at its app's width.

import AppKit
import ApplicationServices
import FixtureKit
import Foundation
import Testing
@testable import MakiniriHost
@testable import Tiling

@MainActor struct AppWidthTests {
    @Test func rulesAreReadLineByLine() {
        let rules = AppWidths.parse("""
            # Safari fills the screen
            com.apple.Safari   FULL
            com.apple.Terminal 1/2   # half
            com.example.bad    5/7
            com.example.short
            com.apple.Terminal 1/3
            """)
        #expect(rules == ["com.apple.Safari": 1, "com.apple.Terminal": 1.0 / 3.0], "the last rule wins")
        #expect(AppWidths.name(of: 0.75) == "3/4" && AppWidths.name(of: 0.6) == nil)
        #expect(AppWidths.file(environment: ["MAKINIRI_CONFIG": "/tmp/x"]).path == "/tmp/x/apps.conf")
        #expect(AppWidths.file(environment: [:]).path.hasSuffix("/.config/makiniri/apps.conf"))
        #expect(AppWidths.read(URL(fileURLWithPath: "/nonexistent/apps.conf")).isEmpty)
    }

    @Test func theMenuKeepsAChoiceOverTheFileAndFallsBackToIt() throws {
        let folder = Scratch.state()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("apps.conf")
        try "com.example.app 2/3\ncom.example.other 1/2\n".write(to: file, atomically: true, encoding: .utf8)
        let suite = "makiniri-widths-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["com.example.other": 0.25], forKey: WidthMenu.key)
        let tiling = TilingController(strip: URL(fileURLWithPath: Binaries.strip)) { _ in }
        let menu = WidthMenu(tiling: tiling, defaults: defaults, file: file)
        #expect(tiling.appWidths == ["com.example.app": 2.0 / 3.0, "com.example.other": 0.25], "the menu wins")

        menu.update(for: nil)
        #expect(menu.item.title == "Width" && !menu.item.isEnabled)
        menu.update(for: (name: "Example", bundleID: "com.example.app"))
        let entries = try #require(menu.item.submenu?.items)
        #expect(menu.item.title == "Width for Example" && menu.item.isEnabled)
        #expect(entries.map(\.title) == ["Full Width", "3/4", "2/3", "1/2", "1/3", "1/4", "Default"])
        #expect(entries.filter { $0.state == .on }.map(\.title) == ["2/3"])

        menu.choose(entries[0])
        #expect(tiling.appWidths["com.example.app"] == 1)
        #expect((defaults.dictionary(forKey: WidthMenu.key) as? [String: Double])?["com.example.app"] == 1)
        menu.choose(entries[6])
        #expect(tiling.appWidths["com.example.app"] == 2.0 / 3.0, "Default: the file's rule again")
        menu.choose(NSMenuItem())
        #expect(tiling.appWidths.count == 2, "an item naming no app changes nothing")
    }
}

extension WindowTests {
    @Test func aWindowOpensAndResizesAtItsAppsWidth() throws {
        // Bundled, so each has its own bundle ID, as a rule names one.
        var pids = try [FixtureName.a, .b].map { try Fixtures.launchBundled($0) }
        defer { [FixtureName.a, .b].forEach(Fixtures.stop) }
        // C has no bundle ID: RealWindows names it "-", which no rule reaches.
        let plain = try Fixtures.launch(.c)
        defer { Fixtures.finish(.c, plain) }
        pids.append(try #require(Fixtures.request("pid", .c).flatMap { pid_t($0) }))
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          animate: false, budget: 1)
        defer { _ = tiler.restoreAll() }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        tiler.widths = [RealWindows.app(of: pids[0]): 1, "-": 1]
        #expect(throws: Never.self) { try tiler.start(displays: [screen]).get() }
        let width = { (pid: pid_t) in AXWindows.windows(of: pid).first.flatMap(AXWindows.frame)?.width ?? 0 }
        #expect(abs(width(pids[0]) - (screen.width - 24)) <= 2, "A opens at full width")
        #expect(width(pids[1]) < screen.width / 2 + 2, "B, with no rule, at half")
        #expect(width(pids[2]) < screen.width / 2 + 2, "C, without a bundle ID, at half")
        #expect(throws: Never.self) { try tiler.resize(app: RealWindows.app(of: pids[1]), share: 1).get() }
        #expect(abs(width(pids[1]) - (screen.width - 24)) <= 2, "B takes the new width at once")
        #expect(throws: Never.self) { try tiler.resize(app: "com.example.none", share: 1).get() }
        #expect(throws: Never.self) { try tiler.resize(app: "-", share: 0.25).get() }
        #expect(width(pids[2]) < screen.width / 2 + 2, "no rule for an app without a bundle ID")
    }
}
