// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The scratchpad, on fixture windows: the focused window leaves the strip
// and goes out of sight, comes up floating in the middle of the display,
// goes away again, and Stop Tiling puts it back where it was. A window
// that closes while in the scratchpad is forgotten.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

extension WindowTests {
    @Test func theScratchpadHidesAWindowBringsItBackAndRestoresIt() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        try wait("both windows listed") { pids.allSatisfy { !AXWindows.windows(of: $0).isEmpty } }
        let before = Fixtures.request("frame", .a)
        var focused: AXUIElement?
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { focused }, animate: false, budget: 1)
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        defer { _ = tiler.restoreAll() }
        try drain(tiler)
        tiler.toggleScratchpad() // nothing focused: nothing to send
        #expect(tiler.scratch == nil)

        let a = try #require(AXWindows.windows(of: pids[0]).first)
        focused = a
        let frame = { AXWindows.frame(of: a) ?? .zero }
        tiler.toggleScratchpad()
        try drain(tiler)
        #expect(tiler.id(of: a) == nil && tiler.scratch?.shown == false, "out of the strip")
        #expect(!screen.intersects(frame().insetBy(dx: 2, dy: 2)), "and out of sight: \(frame())")
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.id(of: a) == nil, "and not tiled again")

        tiler.toggleScratchpad()
        try drain(tiler)
        #expect(abs(frame().midX - screen.midX) < 2 && abs(frame().midY - screen.midY) < 2, "up in the middle")
        #expect(tiler.scratch?.shown == true)
        tiler.toggleScratchpad()
        try drain(tiler)
        #expect(!screen.intersects(frame().insetBy(dx: 2, dy: 2)) && tiler.scratch?.shown == false)

        #expect(tiler.restoreAll() == 1)
        #expect(Fixtures.request("frame", .a) == before && tiler.scratch == nil, "back where it was")
    }

    @Test func aScratchpadWindowThatClosedIsForgotten() throws {
        let fixture = try Fixtures.launch(.c)
        let pid = try #require(Fixtures.request("pid", .c).flatMap { pid_t($0) })
        try wait("the window listed") { !AXWindows.windows(of: pid).isEmpty }
        let window = try #require(AXWindows.windows(of: pid).first)
        var focused: AXUIElement? = window
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { [] }, focused: { focused }, animate: false, budget: 1)
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        TileSession(tiler: tiler) { _ in }.handle(.scratchpad) // a window not in the strip goes too
        try drain(tiler)
        #expect(tiler.scratch.map { CFEqual($0.element, window) } == true)
        Fixtures.finish(.c, fixture)
        try wait("the window closed") { AXWindows.frame(of: window) == nil }
        focused = nil
        tiler.toggleScratchpad()
        #expect(tiler.scratch == nil, "forgotten, and nothing focused to send")
        _ = tiler.releaseAll()
    }
}
