// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's focus-follows-mouse and warp-mouse-to-focus, on fixture windows.
// The pointer itself is never moved: where it is, what macOS has under
// it and the warp are each given to `Pointer`, so the test only reads
// what it would have done.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

extension WindowTests {
    /// Two fixture apps' windows tiled side by side, every write done.
    private func tiledPair(_ pids: [pid_t], on screen: CGRect) throws -> Tiler {
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          animate: false, budget: 1)
        try wait("both windows listed") { pids.allSatisfy { !AXWindows.windows(of: $0).isEmpty } }
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        try drain(tiler)
        return tiler
    }

    @Test func focusFollowsThePointerAndThePointerFollowsTheFocus() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        let tiler = try tiledPair(pids, on: screen)
        defer { _ = tiler.restoreAll() }
        let a = try #require(AXWindows.windows(of: pids[0]).first)
        let idA = try #require(tiler.tiled.values.first { CFEqual($0.element, a) }?.id)
        let idB = try #require(tiler.tiled.keys.first { $0 != idA })
        #expect(throws: Never.self) { try tiler.perform("focus \(idB)").get() }
        let frameA = try #require(tiler.placed[idA])

        var spot: CGPoint? = CGPoint(x: frameA.midX, y: frameA.midY)
        var top: AXUIElement? = a
        var warped: [CGPoint] = []
        let pointer = Pointer(tiler: tiler, windowAt: { _ in top }, location: { spot }, warp: { warped.append($0) })

        pointer.moved()
        #expect(tiler.focus == idB, "off by default, as niri's")
        pointer.follows = true
        top = AXUIElementCreateApplication(pids[1]) // something else on top, as a floating window
        pointer.moved()
        #expect(tiler.focus == idB, "a window above is never passed over")
        spot = CGPoint(x: screen.minX + 1, y: screen.minY + 1) // in the gap: no window
        pointer.moved()
        spot = nil
        pointer.moved()
        #expect(tiler.focus == idB)
        (spot, top) = (CGPoint(x: frameA.midX, y: frameA.midY), a)
        pointer.moved()
        #expect(tiler.focus == idA, "the window under the pointer is focused")
        pointer.moved() // already focused: nothing more

        pointer.focusMoved()
        #expect(warped.isEmpty, "off by default, as niri's")
        pointer.warps = true
        pointer.focusMoved()
        #expect(warped.isEmpty, "the pointer is already in the focused window")
        #expect(throws: Never.self) { try tiler.perform("focus \(idB)").get() }
        pointer.focusMoved()
        let frameB = try #require(tiler.placed[idB])
        #expect(warped == [CGPoint(x: frameB.midX, y: frameB.midY)], "to the middle of the focused window")

        // B widened to three quarters pushes A partly off screen: following
        // it would scroll the strip under the pointer, so it is not.
        #expect(throws: Never.self) { try tiler.perform("share 0.75").get() }
        let partial = try #require(tiler.placed[idA])
        #expect(partial.minX < screen.minX)
        (spot, top) = (CGPoint(x: screen.minX + 2, y: partial.midY), a)
        pointer.moved()
        #expect(tiler.focus == idB, "a window partly off screen is not followed")

        // A key that moves the focus brings the pointer along.
        let session = TileSession(tiler: tiler) { _ in }
        #expect(!session.pointer.follows && !session.pointer.warps, "the session's own: both off")
        // Its system calls, with no visible effect: a read, and the
        // pointer put where it already is.
        let here = try #require(session.pointer.location())
        _ = session.pointer.windowAt(here)
        session.pointer.warp(here)
        session.pointer = pointer
        spot = CGPoint(x: screen.maxX - 2, y: screen.maxY - 2)
        warped.removeAll()
        session.handle(.focusLeft)
        let now = try #require(tiler.focus.flatMap { tiler.placed[$0] })
        #expect(tiler.focus == idA && warped == [CGPoint(x: now.midX, y: now.midY)])
    }

    /// The system calls behind `Pointer`, with no visible effect: the
    /// pointer is read, and put where it already is.
    @Test func thePointerIsReadAndPutBackWhereItIs() throws {
        let here = try #require(Pointer.location())
        Pointer.warp(to: here)
        #expect(Pointer.location().map { abs($0.x - here.x) < 1 && abs($0.y - here.y) < 1 } == true)
    }
}

extension WindowTests {
    /// niri's hot corners: the pointer reaching a display's corner opens
    /// the overview once, until it leaves; a point beside the corner (the
    /// Apple menu's) does not; none are hot when the file says `off`.
    @Test func aHotCornerOpensTheOverviewOnceUntilThePointerLeaves() throws {
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { [] }, animate: false, budget: 1)
        var spot: CGPoint?
        let pointer = Pointer(tiler: tiler, windowAt: { _ in nil }, location: { spot }, warp: { _ in })
        pointer.screens = { [CGRect(x: 0, y: 0, width: 100, height: 50), CGRect(x: 100, y: 0, width: 80, height: 50)] }
        var opened = 0
        pointer.onCorner = { opened += 1 }
        let path: [CGPoint?] = [CGPoint(x: 0, y: 0), nil]
        for point in path {
            spot = point
            pointer.moved()
        }
        #expect(opened == 0, "no corner is hot")
        pointer.corners = [.topLeft, .bottomRight]
        let moves: [(CGPoint, Int)] = [((0, 0), 1), ((1, 1), 1), ((10, 10), 1), ((0, 0), 2), ((20, 0), 2),
                                       ((179, 49), 3), ((50, 25), 3)].map { (CGPoint(x: $0.0.0, y: $0.0.1), $0.1) }
        for (point, count) in moves {
            spot = point
            pointer.moved()
            #expect(opened == count, "\(point)")
        }
        let frame = CGRect(x: 10, y: 20, width: 30, height: 40)
        #expect(Corner.allCases.map { $0.point(of: frame) }
                == [CGPoint(x: 10, y: 20), CGPoint(x: 40, y: 20), CGPoint(x: 10, y: 60), CGPoint(x: 40, y: 60)])

        // The session's: top-left unless the file says otherwise, opening its overview.
        let session = TileSession(tiler: tiler) { _ in }
        var overview = 0
        session.onOverview = { overview += 1 }
        session.adopt(Behaviour())
        #expect(session.pointer.corners == [.topLeft])
        session.pointer.onCorner()
        #expect(overview == 1)
        let off = ConfigFile.parse("set hot-corners off").overlaid(on: Behaviour())
        let two = ConfigFile.parse("set hot-corners top-right bottom-left").overlaid(on: Behaviour())
        #expect(off.hotCorners.isEmpty && two.hotCorners == [.topRight, .bottomLeft])
        #expect(ConfigFile().overlaid(on: Behaviour()).hotCorners == [.topLeft])
    }
}
