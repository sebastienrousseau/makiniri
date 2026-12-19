// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What the person does is honoured: the window they use, the window they
// open, a width they drag or an app insists on, and the app the focus
// keys go to. Fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

@MainActor struct FrontAppTests {
    @Test func theAppInUseIsNeverMakiniri() {
        #expect(FrontApp.choose(frontmost: 10, own: 5, last: 7) == 10)
        #expect(FrontApp.choose(frontmost: 5, own: 5, last: 7) == 7)
        #expect(FrontApp.choose(frontmost: nil, own: 5, last: 7) == 7)
        #expect(FrontApp.choose(frontmost: 5, own: 5, last: nil) == nil)
        FrontApp.note(ProcessInfo.processInfo.processIdentifier)
        FrontApp.note(nil)
        FrontApp.noted(Notification(name: NSWorkspace.didActivateApplicationNotification))
        #expect(FrontApp.pid != ProcessInfo.processInfo.processIdentifier)
    }

    @Test func fixturesOpenWindowsAndRefuseNarrowWidths() {
        #expect(FixtureCommand.parse("window") == .window && FixtureCommand.parse("front") == .front)
        #expect(FixtureCommand.parse("close") == .close)
        #expect(FixtureCommand.parse("minwidth 300") == .limit(.minWidth(points: 300)))
        #expect(FixtureCommand.parse("minwidth x") == nil && FixtureCommand.parse("minwidth 9000") == nil)
    }

    @Test func aStrayIsNearOnlyWithinTwoPoints() {
        let frame = CGRect(x: 10, y: 20, width: 300, height: 400)
        #expect(Tiler.near(frame, frame.offsetBy(dx: 2, dy: -2)))
        #expect(!Tiler.near(frame, frame.offsetBy(dx: 3, dy: 0)))
        #expect(!Tiler.near(frame, CGRect(x: 10, y: 20, width: 300, height: 300)))
    }
}

extension WindowTests {
    private func fixturePid(_ name: FixtureName) throws -> pid_t {
        try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
    }

    private func tiler(_ pids: [pid_t], focused: @escaping () -> AXUIElement? = { nil }) throws -> Tiler {
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        return Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                     focused: focused)
    }

    private var area: CGRect {
        viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
    }

    @Test func aDraggedWidthIsKeptAndItsNeighbourMoves() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let tiler = try tiler([fixturePid(.a), fixturePid(.b)])
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let first = try #require(tiler.tiled[0]?.element)
        let placed = tiler.layout.windows[0]
        AXWindows.place(first, at: CGRect(origin: placed.origin, size: CGSize(width: 300, height: placed.height)))
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        #expect(abs(tiler.layout.windows[0].width - 300) < 1)
        #expect(abs(tiler.layout.windows[1].minX - (tiler.layout.windows[0].maxX + 12)) < 1)

        // A height that strays is put back, once.
        let column = tiler.layout.windows[0]
        AXWindows.place(first, at: CGRect(origin: column.origin, size: CGSize(width: column.width, height: 200)))
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        #expect(abs((AXWindows.frame(of: first)?.height ?? 0) - column.height) < 2)
        _ = tiler.restoreAll()
    }

    /// An app that lays itself out before it takes a new width (P0.7,
    /// F18): the old width still read back is not the person's, and the
    /// layout keeps the width it planned.
    @Test func aWidthTakenLateIsNotReadAsTheirs() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let tiler = try tiler([fixturePid(.a), fixturePid(.b)])
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler) // tiled before the app turns late
        let first = try #require(tiler.tiled[0]?.element)
        let before = tiler.layout.windows[0].width
        #expect(Fixtures.request("late 300", .a) == "late 300" && Fixtures.request("late 300", .b) == "late 300")
        #expect(throws: Never.self) { try tiler.perform("share 0.75 0").get() }
        try drain(tiler)
        let planned = tiler.layout.windows[0].width
        #expect(abs(planned - before) > 50)
        // Frames read back from here on answer the plan just written.
        let stamp = tiler.written
        #expect(stamp > 0)
        // The poll comes before the app has taken the width.
        #expect(throws: Never.self) { try tiler.refresh().get() }
        let taken = Date().addingTimeInterval(0.6)
        try pump("the late width") { Date() >= taken }
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(abs(tiler.layout.windows[0].width - planned) < 1)
        try pump("the layout's width", seconds: 3) { abs((AXWindows.frame(of: first)?.width ?? 0) - planned) < 2 }
        _ = tiler.restoreAll()
    }

    /// An app sized in whole steps, as a terminal is in character cells
    /// (P0.7): the width it takes is kept, once, and not fought.
    @Test func aSteppedWidthIsKeptWithoutAFight() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        #expect(Fixtures.request("step 50", .a) == "step 50")
        let tiler = try tiler([fixturePid(.a), fixturePid(.b)])
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let first = try #require(tiler.tiled[0]?.element)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        let kept = tiler.layout.windows[0].width
        #expect(kept.truncatingRemainder(dividingBy: 50) == 0)
        #expect(abs((AXWindows.frame(of: first)?.width ?? 0) - kept) < 2)
        for _ in 0..<3 {
            #expect(throws: Never.self) { try tiler.refresh().get() }
            #expect(tiler.layout.windows[0].width == kept)
        }
        _ = tiler.restoreAll()
    }

    /// A sheet is part of its window: never a window of its own to tile.
    /// The window server lists it as a window of its own, and macOS keeps
    /// it out of the app's Accessibility windows, which Makiniri reads:
    /// this pins both, so discovery moved to the window server's list
    /// would fail here. (Removing the subrole filter does not: AX never
    /// lists the sheet. Seen on 27.3, 2026-12-19.)
    @Test func aSheetIsNeverTiled() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.finish(.a, fixture) }
        let pid = try fixturePid(.a)
        #expect(Fixtures.request("sheet on", .a) == "sheet on")
        try pump("the sheet", seconds: 3) {
            AXWindows.windows(of: pid).contains { AXWindows.copy($0, kAXRoleAttribute) as? String == kAXSheetRole }
                || AXWindows.windows(of: pid).count == 1
        }
        #expect(RealWindows.candidates(pids: [pid], within: .infinite).count == 1)
        let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
        #expect(listed.filter { ($0[kCGWindowOwnerPID] as? pid_t) == pid }.count == 2)
        let tiler = try tiler([pid])
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        #expect(tiler.tiled.count == 1)
        #expect(Fixtures.request("sheet off", .a) == "sheet off")
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.count == 1)
        _ = tiler.restoreAll()
    }

    @Test func aWidthTheAppRefusesIsAdopted() throws {
        let fixture = try Fixtures.launch(.c)
        defer { Fixtures.finish(.c, fixture) }
        let tiler = try tiler([fixturePid(.c)])
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        #expect(Fixtures.request("minwidth 700", .c) == "minwidth 700")
        #expect(throws: Never.self) { try tiler.perform("share 0.25").get() }
        try drain(tiler)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(abs(tiler.layout.windows[0].width - 700) < 2)
        _ = tiler.restoreAll()
    }

    @Test func theWindowInUseIsFocusedAtStartAndANewWindowAfter() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [fixturePid(.a), fixturePid(.b)]
        var focused: AXUIElement? = AXWindows.windows(of: pids[0]).first
        let tiler = try tiler(pids) { focused }
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        #expect(tiler.focus.flatMap { tiler.tiled[$0]?.pid } == pids[0])
        // The menu bar says where: the app by name, then its column.
        #expect(tiler.layout.position == "MakiniriFixtureA · 1 of 2", "\(tiler.layout.position)")
        #expect(Fixtures.request("window", .b) == "2")
        try wait("B's second window", seconds: 5) { AXWindows.windows(of: pids[1]).count == 2 }
        focused = AXWindows.windows(of: pids[1]).first // B's new window is its front one
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.count == 3 && tiler.focus == 2)
        _ = tiler.restoreAll()
    }

    @Test func aNewWindowIsTiledAtOnce() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let only = TileOptions(pids: [try fixturePid(.d)], state: Scratch.state())
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: only) { _ in }
        #expect(controller.start(trusted: true) == nil && controller.windowCount == 1)
        #expect(controller.windows.watched == [try fixturePid(.d)])
        #expect(Fixtures.request("window", .d) == "2")
        // Well inside the backstop poll: the AX notification does it.
        try pump("the new window is tiled", seconds: 0.35) { controller.windowCount == 2 }
        // The new window's own notifications arrive, whichever came first
        // on a slow runner, the notification or the poll.
        try pump("the new window is signalled", seconds: 1) { controller.windows.signals > 0 }
        let signals = controller.windows.signals
        // A window closed in the background, the app's focus unchanged, is
        // let go of at once: its own close notification, not the poll.
        #expect(Fixtures.request("window", .d) == "3")
        try pump("the third window is tiled", seconds: 1) { controller.windowCount == 3 }
        #expect(Fixtures.request("close", .d) == "2")
        try pump("the closed window is let go", seconds: 0.5) { controller.windowCount == 2 }
        #expect(Fixtures.request("close", .d) == "1" && Fixtures.request("close", .d) == "1")
        try pump("the last extra window is let go", seconds: 0.5) { controller.windowCount == 1 }
        // Moving a tiled window by hand is noticed too, then settles.
        let moved = try #require(AXWindows.windows(of: try fixturePid(.d)).first)
        AXWindows.move(moved, to: CGPoint(x: 40, y: 300))
        try pump("the move is noticed", seconds: 1) { controller.windows.signals > signals }
        RunLoop.main.run(until: Date().addingTimeInterval(WindowWatch.settle * 4))
        controller.stop()
        #expect(controller.windows.watched.isEmpty)
    }

    @Test func raisingBringsABundledAppForward() throws {
        let pids = try [FixtureName.a, .b].map { try Fixtures.launchBundled($0) }
        defer { [FixtureName.a, .b].forEach(Fixtures.stop) }
        for pid in pids + [pids[0]] {
            let window = try #require(AXWindows.windows(of: pid).first)
            AXWindows.raise(window, pid: pid)
            try pump("pid \(pid) comes forward", seconds: 5) {
                NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
            }
        }
        #expect(FrontApp.pid == pids[0])
        AXWindows.raise(try #require(AXWindows.windows(of: pids[1]).first), pid: -1) // gone: nothing
    }
}
