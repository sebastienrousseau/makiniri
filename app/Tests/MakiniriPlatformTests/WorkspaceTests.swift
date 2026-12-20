// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Workspaces and displays: hidden windows parked in a corner, shown again
// when their workspace is, and two halves of the screen standing in for
// two displays. Fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Foundation
import Testing
@testable import Tiling

@MainActor struct ParkingTests {
    @Test func theReplyNamesHiddenWindowsAndTheirDisplay() {
        var state = StripState()
        for line in ["hidden 4 1", "hidden 4", "hidden x 1", "hidden 4 y"] {
            StripEngine.parse(line, into: &state)
        }
        #expect(state.hidden.map(\.id) == [4] && state.hidden.map(\.display) == [1])
        for line in ["tabs 2 3 1", "tabs 2 3", "tabs x 3 1", "tabs 2 y 1", "tabs 2 3 z"] {
            StripEngine.parse(line, into: &state)
        }
        #expect(state.tabs.map(\.id) == [2] && state.tabs.map(\.count) == [3] && state.tabs.map(\.index) == [1])
    }

    @Test func aTabBarSitsInTheGapLeftOfItsColumn() throws {
        let bars = TabIndicator()
        let bar = TabBar(frame: CGRect(x: 100, y: 50, width: 400, height: 298), count: 3, index: 1)
        bars.show([bar], primaryHeight: 1000)
        let window = try #require(bars.windows.first)
        #expect(window.isVisible && window.ignoresMouseEvents && !window.canBecomeKey)
        #expect(window.frame == CGRect(x: 92, y: 652, width: 4, height: 298))
        let segments = try #require(window.contentView?.layer?.sublayers)
        #expect(segments.count == 3 && segments.map(\.opacity) == [0.35, 1, 0.35])
        #expect(segments.map(\.frame.width) == [2, 4, 2] && segments.map(\.frame.midX) == [2, 2, 2],
                "the tab showing is told by its shape too")
        #expect(segments.map(\.frame.height) == [98, 98, 98], "two-point spaces between")
        #expect(segments[0].frame.minY == 200, "the first tab at the top")
        bars.show([], primaryHeight: 1000)
        #expect(!window.isVisible && bars.windows.count == 1, "kept for the next bar")
    }

    @Test func aHiddenWindowParksInACornerNoOtherDisplayShows() {
        let size = CGSize(width: 400, height: 300)
        let left = CGRect(x: 0, y: 25, width: 1000, height: 700)
        let middle = CGRect(x: 1000, y: 25, width: 800, height: 700)
        let right = CGRect(x: 1800, y: 25, width: 800, height: 700)
        #expect(Tiler.corner(for: size, on: left, among: [left]) == CGPoint(x: 999, y: 724))
        #expect(Tiler.corner(for: size, on: left, among: [left, middle]) == CGPoint(x: -399, y: 724))
        #expect(Tiler.corner(for: size, on: right, among: [left, middle, right]) == CGPoint(x: 2599, y: 724))
        // Displays both sides: the bottom-right corner, as with none.
        #expect(Tiler.corner(for: size, on: middle, among: [left, middle, right]) == CGPoint(x: 1799, y: 724))
    }

    @Test func displaysGoLeftToRightThenTopToBottom() throws {
        let below = CGRect(x: 0, y: 900, width: 800, height: 600)
        let top = CGRect(x: 0, y: 0, width: 800, height: 600)
        let side = CGRect(x: -800, y: 300, width: 800, height: 600)
        let keyed = [below, top, side].enumerated().map { DisplayArea(key: UInt64($0.offset), area: $0.element) }
        #expect(Screens.ordered(keyed).map(\.key) == [2, 1, 0])
        #expect(Screens.keyed.map(\.area) == Screens.areas && !Screens.keyed.isEmpty)
        let number = NSDeviceDescriptionKey("NSScreenNumber")
        #expect(Screens.key([number: NSNumber(value: 69_734_272)], index: 0) == 69_734_272)
        #expect(Screens.key([:], index: 2) == (1 << 32) + 2, "a display with no number")
        let idle = Tiler(engine: try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip))),
                         discover: { [] })
        #expect(idle.area == .zero && idle.screen(at: .zero) == .zero, "no displays yet")
    }
}

extension WindowTests {
    private func tiled(_ names: [FixtureName], on displays: [CGRect], animate: Bool = false,
                       focused: @escaping () -> AXUIElement? = { nil }) throws -> (Tiler, [AXUIElement]) {
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: focused, animate: animate, budget: 1)
        tiler.reduceMotion = { false } // glide whatever the host's setting (CI runners turn it on)
        #expect(throws: Never.self) { try tiler.start(displays: displays).get() }
        try drain(tiler)
        return (tiler, try pids.map { try #require(AXWindows.windows(of: $0).first) })
    }

    private var screen: CGRect {
        viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
    }

    private func id(_ tiler: Tiler, _ element: AXUIElement) throws -> Int {
        try #require(tiler.id(of: element))
    }

    @Test func aColumnSentDownAWorkspaceIsParkedAndComesBack() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        var front: AXUIElement?
        let (tiler, windows) = try tiled(names, on: [screen], animate: true) { front }
        let idA = try id(tiler, windows[0])
        let idB = try id(tiler, windows[1])
        // B goes down a workspace and the focus follows it, as in niri: A,
        // left behind on the workspace above, is parked.
        #expect(throws: Never.self) { try tiler.perform("focus \(idB)", "move-to-workspace-down").get() }
        try drain(tiler)
        let parked = try #require(AXWindows.frame(of: windows[0]))
        #expect(!parked.intersects(screen.insetBy(dx: 2, dy: 2)), "A is out of sight: \(parked)")
        #expect(tiler.focus == idB && tiler.columnSpans().count == 1, "a parked window is no column")
        #expect(tiler.layout.workspace == ColumnPlace(index: 1, count: 2), "the indicator: 2 of 2")

        // Resized while parked (by an app, say): not taken as the person's
        // width, so A comes back as wide as it went.
        settle(0.4) // B's glide over: honouring runs
        AXWindows.resize(windows[0], to: CGSize(width: parked.width - 120, height: parked.height))
        #expect(abs((AXWindows.frame(of: windows[0])?.width ?? 0) - (parked.width - 120)) < 2)
        #expect(throws: Never.self) { try tiler.refresh().get() }

        #expect(throws: Never.self) { try tiler.perform("workspace-up").get() }
        try drain(tiler)
        let shownA = AXWindows.frame(of: windows[0])
        #expect(tiler.focus == idA && (shownA?.intersects(screen) ?? false))
        #expect(abs((shownA?.width ?? 0) - parked.width) < 2, "\(String(describing: shownA))")
        #expect(tiler.motion?.shown(windows[0]) == nil, "from its corner A is placed, not glided")
        #expect(!(AXWindows.frame(of: windows[1])?.intersects(screen.insetBy(dx: 2, dy: 2)) ?? true), "B parked")
        // B brought forward as Command-Tab would: its workspace shows.
        front = windows[1]
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.focus == idB && (AXWindows.frame(of: windows[1])?.intersects(screen) ?? false))
        _ = tiler.restoreAll()
    }

    /// P0.6: a column more than a screen beyond the edge is parked in the
    /// corner, not left wherever macOS clamps it, and moved no more until
    /// the strip brings it near; the menu bar still counts every column.
    @Test func aColumnFarOffScreenIsParkedUntilTheStripComesBack() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.finish(.a, fixture) }
        let pid = try #require(Fixtures.request("pid", .a).flatMap { pid_t($0) })
        for count in 2...6 { #expect(Fixtures.request("window", .a) == "\(count)") }
        try wait("six windows", seconds: 5) { AXWindows.windows(of: pid).count == 6 }
        let (tiler, _) = try tiled([.a], on: [screen])
        let inSight = { (id: Int) in
            tiler.tiled[id].flatMap { AXWindows.frame(of: $0.element) }?.intersects(screen.insetBy(dx: 2, dy: 2))
                ?? false
        }
        #expect(throws: Never.self) { try tiler.perform("focus-first").get() }
        try drain(tiler)
        let far = Set(tiler.parked.keys)
        #expect(!far.isEmpty && far.count < 6, "the far end parked: \(far.count)")
        #expect(far.allSatisfy { !inSight($0) && tiler.parked[$0] == 0 })
        #expect(tiler.layout.position.hasSuffix("1 of 6"), "\(tiler.layout.position)")
        #expect(throws: Never.self) { try tiler.perform("focus-last").get() }
        try drain(tiler)
        let last = try #require(tiler.focus)
        #expect(far.contains(last) && inSight(last) && tiler.parked[last] == nil, "back on screen")
        #expect(!tiler.parked.isEmpty && Set(tiler.parked.keys).isDisjoint(with: [last]), "the first end parked")
        #expect(tiler.layout.position.hasSuffix("6 of 6"), "\(tiler.layout.position)")
        _ = tiler.restoreAll()
    }

    @Test func aTabbedColumnParksItsOtherTabs() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let (tiler, windows) = try tiled(names, on: [screen])
        let idB = try id(tiler, windows[1])
        let inSight = { (window: AXUIElement) in
            AXWindows.frame(of: window)?.intersects(screen.insetBy(dx: 2, dy: 2)) ?? false
        }
        // B stacked under A, then the column tabbed: only B shows, full height.
        #expect(throws: Never.self) {
            try tiler.perform("focus \(idB)", "consume-or-expel-left", "toggle-tabbed").get()
        }
        try drain(tiler) // the writes run on the executor
        #expect(!inSight(windows[0]) && inSight(windows[1]))
        let bar = try #require(tiler.layout.tabs.first)
        #expect(bar.count == 2 && bar.index == 1 && bar.frame == AXWindows.frame(of: windows[1]))
        let height = AXWindows.frame(of: windows[1])?.height ?? 0
        #expect(abs(height - (screen.height - 24)) < 2, "full height, 12-point gaps")
        #expect(throws: Never.self) { try tiler.perform("focus-up").get() }
        try drain(tiler)
        #expect(inSight(windows[0]) && !inSight(windows[1]), "the other tab")
        #expect(throws: Never.self) { try tiler.perform("toggle-tabbed").get() }
        try drain(tiler)
        #expect(inSight(windows[0]) && inSight(windows[1]), "both rows again")
        #expect(tiler.layout.tabs.isEmpty)
        _ = tiler.restoreAll()
    }

    @Test func eachHalfOfTheScreenTilesAsADisplay() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let (left, right) = screen.divided(atDistance: screen.width / 2, from: .minXEdge)
        // A on the left half, B on the right, before tiling starts.
        AXWindows.move(try #require(firstWindow(.a)), to: CGPoint(x: left.minX + 20, y: left.minY + 20))
        AXWindows.move(try #require(firstWindow(.b)), to: CGPoint(x: right.minX + 20, y: right.minY + 20))
        let (tiler, windows) = try tiled(names, on: [left, right])
        #expect(left.contains(try #require(AXWindows.frame(of: windows[0])).origin))
        #expect(right.contains(try #require(AXWindows.frame(of: windows[1])).origin))
        #expect(tiler.display(at: CGPoint(x: right.midX, y: right.midY)) == 1)
        #expect(tiler.screen(at: CGPoint(x: -90_000, y: 0)) == left, "on no display: the first")

        // A moves to the right half; the left one is empty.
        let idA = try id(tiler, windows[0])
        #expect(throws: Never.self) { try tiler.perform("focus \(idA)", "move-to-display-right").get() }
        try drain(tiler)
        #expect(right.contains(try #require(AXWindows.frame(of: windows[0])).origin))
        #expect(throws: Never.self) { try tiler.perform("focus-display-left").get() }
        try drain(tiler)
        #expect(tiler.focus == nil)
        _ = tiler.restoreAll()
    }

    private func firstWindow(_ name: FixtureName) -> AXUIElement? {
        Fixtures.request("pid", name).flatMap { pid_t($0) }.flatMap { AXWindows.windows(of: $0).first }
    }

    @Test func aDisplayChangeKeepsTheLayoutOrTilesAgainOrSaysWhyItCannot() throws {
        let fixture = try Fixtures.launch(.c)
        defer { Fixtures.finish(.c, fixture) }
        let pid = try #require(Fixtures.request("pid", .c).flatMap { pid_t($0) })
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("makiniri-strip-\(UUID().uuidString)")
        try FileManager.default.copyItem(atPath: Binaries.strip, toPath: copy.path)
        var stops: [Stopped] = []
        let only = TileOptions(pids: [pid], state: Scratch.state())
        let controller = TilingController(strip: copy, options: only) { stops.append($0) }
        #expect(controller.start(trusted: true) == nil && controller.windowCount == 1)
        let before = try #require(controller.drags)
        // Several notifications in a row: the layout follows once, after
        // they stop, in the same session.
        for _ in 0..<3 {
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        }
        #expect(controller.settling?.isValid == true, "waiting for the displays to stay put")
        settle(TilingController.settle * 2)
        #expect(controller.settling == nil)
        #expect(controller.isTiling && controller.windowCount == 1 && stops.isEmpty, "followed, quietly")
        #expect(controller.drags === before, "the same session: the layout kept")

        // The model refuses the arrangement: every window goes back and
        // tiling starts again.
        let twice = DisplayArea(key: 1, area: Screens.area)
        controller.rearrange([twice, twice])
        #expect(controller.isTiling && stops.isEmpty && controller.drags !== before, "a new session")

        try FileManager.default.removeItem(at: copy) // the model cannot start again
        controller.rearrange([twice, twice])
        #expect(!controller.isTiling)
        #expect(stops.map(\.restored) == [1] && stops.first?.reason?.hasPrefix("cannot start") == true)
        controller.displaysChanged() // not tiling: nothing
        controller.rearrange()
        settle(TilingController.settle * 2)
        #expect(stops.count == 1)
    }
}
