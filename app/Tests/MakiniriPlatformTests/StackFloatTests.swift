// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Stacked columns and floating windows, on fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

@MainActor struct FrontAppNameTests {
    @Test func anAppIsNamedOnlyWithABundleIDAndAName() throws {
        #expect(TilingController.describe(nil) == nil)
        let finders = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")
        let finder = try #require(finders.first)
        #expect(TilingController.describe(finder)?.bundleID == "com.apple.finder")
    }
}

/// The owner (2026-12-20): CleanMyMac centres its own window, so it
/// floats without being asked, its helpers too; other apps tile.
@MainActor struct FloatByDefaultTests {
    @Test func appsThatPlaceTheirOwnWindowFloat() {
        #expect(Tiler.floatsByDefault("com.macpaw.CleanMyMac5"))
        #expect(Tiler.floatsByDefault("com.macpaw.CleanMyMac5.Menu"))
        #expect(!Tiler.floatsByDefault("net.kovidgoyal.kitty"))
        #expect(!Tiler.floatsByDefault("com.macpaw"), "a part of a name is not the name")
        #expect(!Tiler.floatsByDefault("com.macpaw.CleanMyMac5Other"), "nor is a longer name")
    }
}

extension WindowTests {
    private func pid(_ name: FixtureName) throws -> pid_t {
        try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
    }

    private var screen: CGRect {
        viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
    }

    @Test func windowsStackInAColumnAndFloatOutOfTheStrip() throws {
        let names = [FixtureName.a, .b, .c]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map(pid)
        var focused: AXUIElement?
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { focused })
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        try drain(tiler)
        let b = try #require(AXWindows.windows(of: pids[1]).first)
        let c = try #require(AXWindows.windows(of: pids[2]).first)

        // C, focused last, joins B's column: one above the other, each half.
        #expect(throws: Never.self) { try tiler.perform("consume-or-expel-left").get() }
        try drain(tiler)
        let (upper, lower) = try (#require(AXWindows.frame(of: b)), #require(AXWindows.frame(of: c)))
        let half = (screen.height - 36) / 2
        #expect(abs(upper.minX - lower.minX) < 1 && abs(lower.minY - (upper.maxY + 12)) < 1)
        #expect(abs(upper.height - half) < 2 && abs(lower.height - half) < 2)
        #expect(tiler.layout.windows.count == 3 && tiler.layout.columns == 2)

        // Floating C: back where it was first seen, B has the column again.
        focused = c
        let original = try #require(tiler.tiled.values.first { CFEqual($0.element, c) }).original
        #expect(throws: Never.self) { try tiler.toggleFloat().get() }
        #expect(tiler.tiled.count == 2 && tiler.floating.count == 1)
        let floated = try #require(AXWindows.frame(of: c))
        #expect(abs(floated.minX - original.minX) < 2 && abs(floated.width - original.width) < 2)
        try drain(tiler) // B's glide back to the full column ends before its height is read
        #expect(AXWindows.frame(of: b).map { abs($0.height - (screen.height - 24)) < 2 } == true)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.count == 2, "a floating window stays out")

        // Floating it again tiles it, focused.
        #expect(throws: Never.self) { try tiler.toggleFloat().get() }
        #expect(tiler.tiled.count == 3 && tiler.floating.isEmpty)
        #expect(tiler.focus.flatMap { tiler.tiled[$0] }.map { CFEqual($0.element, c) } == true)

        // Nothing focused, or a focused window the tiler does not hold: no change.
        for other in [nil, AXUIElementCreateApplication(getpid())] {
            focused = other
            #expect(throws: Never.self) { try tiler.toggleFloat().get() }
            #expect(tiler.tiled.count == 3)
        }

        // A floating window that closes is forgotten.
        focused = c
        #expect(throws: Never.self) { try tiler.toggleFloat().get() }
        Fixtures.stop(.c)
        try wait("C closes") { AXWindows.windows(of: pids[2]).isEmpty }
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.floating.isEmpty && tiler.tiled.count == 2)
        _ = tiler.restoreAll()
    }

    /// niri's switch-focus-between-floating-and-tiling: from the strip
    /// to the window floated last, and back to the strip's focus.
    @Test func focusSwitchesBetweenFloatingAndTiledWindows() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map(pid)
        var focused: AXUIElement?
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { focused })
        var activated: [pid_t] = []
        tiler.activate = { activated.append($0) }
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        try drain(tiler)
        let a = try #require(AXWindows.windows(of: pids[0]).first)
        let b = try #require(AXWindows.windows(of: pids[1]).first)

        // Nothing floats: nothing to switch to.
        focused = a
        tiler.switchFloatingFocus()
        try drain(tiler)
        activated = []
        focused = b
        #expect(throws: Never.self) { try tiler.toggleFloat().get() }
        try drain(tiler)
        activated = []

        // From the strip to the floating window, its app brought forward.
        focused = a
        tiler.switchFloatingFocus()
        try drain(tiler)
        #expect(activated == [pids[1]] && tiler.raising == nil)

        // From the floating window back to the strip's focus.
        focused = b
        tiler.switchFloatingFocus()
        try drain(tiler)
        #expect(activated == [pids[1], pids[0]])

        // A raise that followed it wins: the floating one's app stays behind.
        focused = a
        tiler.switchFloatingFocus()
        tiler.raising = a
        try drain(tiler)
        #expect(activated == [pids[1], pids[0]])
        _ = tiler.restoreAll()
    }

    @Test func anAppThatAlwaysFloatsIsNeverTiled() throws {
        let pids = try [FixtureName.a, .b].map { try Fixtures.launchBundled($0) }
        defer { [FixtureName.a, .b].forEach(Fixtures.stop) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, animate: true)
        tiler.reduceMotion = { false } // glide whatever the host's setting (CI runners turn it on)
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        try drain(tiler)
        #expect(tiler.tiled.count == 2)
        let app = try #require(NSRunningApplication(processIdentifier: pids[0])?.bundleIdentifier)
        let window = try #require(tiler.tiled.values.first { $0.pid == pids[0] })

        // A width change sets a glide going; floating the app mid-glide
        // stops moving its window and puts it back.
        #expect(throws: Never.self) { try tiler.perform("cycle-width").get() }
        try drain(tiler)
        #expect(throws: Never.self) { try tiler.floatApps([app]).get() }
        #expect(tiler.tiled.count == 1 && tiler.motion?.moves.contains { CFEqual($0.element, window.element) } != true)
        #expect(AXWindows.frame(of: window.element).map { abs($0.minX - window.original.minX) < 2 } == true)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.count == 1)
        #expect(throws: Never.self) { try tiler.floatApps([]).get() }
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.count == 2)
        _ = tiler.restoreAll()
    }

    /// An app that places its own window floats from the start, with no
    /// one asking: here fixture A stands in for CleanMyMac.
    @Test func anAppFloatingByDefaultIsNeverTiled() throws {
        let pids = try [FixtureName.a, .b].map { try Fixtures.launchBundled($0) }
        defer { [FixtureName.a, .b].forEach(Fixtures.stop) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, animate: false)
        let app = try #require(NSRunningApplication(processIdentifier: pids[0])?.bundleIdentifier)
        tiler.defaultFloats = [app]
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        try drain(tiler)
        #expect(tiler.tiled.values.map(\.pid) == [pids[1]], "A floats, B is tiled")
        _ = tiler.restoreAll()
    }

    @Test func theFloatKeyAndAppListReachTheTiler() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip),
                                          options: TileOptions(pids: [try pid(.d)], state: Scratch.state())) { _ in }
        controller.floatingApps = ["com.example.never"]
        #expect(controller.start(trusted: true) == nil)
        // Pressed twice, the key floats the window in use and tiles it again
        // (or does nothing twice, when the app in front is not the fixture).
        Hotkeys.handler?(.float)
        Hotkeys.handler?(.float)
        #expect(controller.windowCount == 1)
        controller.floatingApps = []
        controller.stop()
    }
}
