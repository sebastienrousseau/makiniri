// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Mouse move and resize: the tap's own contract, then drags on fixture
// windows fed as clicks (never posted, so the person's pointer is left
// alone). The live tap in these tests only ever keeps a click at a point
// no screen has.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

/// Run the main queue for a moment, as the tap's follow-up work needs.
@MainActor func settle(_ seconds: Double = 0.2) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

@MainActor struct MouseTapTests {
    static let nowhere = CGPoint(x: -77_777, y: -77_777)

    @Test func theTapKeepsOnlyWhatItsHandlerClaimsAndRecovers() throws {
        #expect(MouseTap.mask == (1 << 1) | (1 << 2) | (1 << 6))
        #expect(MouseTap.warning(active: true).isEmpty && MouseTap.warning(active: false).contains("Accessibility"))
        let tap = MouseTap { $0.point == Self.nowhere }
        defer { tap.stop() }
        #expect(tap.isActive && MouseTap.current === tap)

        let proxy = try #require(OpaquePointer(bitPattern: 1))
        let claimed = try #require(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                           mouseCursorPosition: Self.nowhere, mouseButton: .left))
        let other = try #require(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                         mouseCursorPosition: .zero, mouseButton: .left))
        #expect(MouseTap.callback(proxy, .leftMouseDown, claimed, nil) == nil)
        #expect(MouseTap.callback(proxy, .leftMouseDown, other, nil) != nil)
        for disabled in [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput] {
            #expect(MouseTap.callback(proxy, disabled, claimed, nil) != nil)
        }
        #expect(tap.reenabled == 2 && tap.isActive)

        tap.stop()
        #expect(MouseTap.current == nil && !tap.isActive)
        #expect(MouseTap.callback(proxy, .leftMouseDown, claimed, nil) != nil, "a stopped tap keeps nothing")
        let click = Click(.leftMouseUp, claimed)
        #expect(click.point == Self.nowhere && click.type == .leftMouseUp)
    }
}

extension WindowTests {
    private func window(_ name: FixtureName) throws -> (pid: pid_t, element: AXUIElement) {
        let pid = try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
        return (pid, try #require(AXWindows.windows(of: pid).first))
    }

    private func centre(_ element: AXUIElement) throws -> CGPoint {
        let frame = try #require(AXWindows.frame(of: element))
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    @Test func dragsMoveAndSizeColumns() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let (a, b) = try (window(.a), window(.b))
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: [a.pid, b.pid], within: .infinite) },
                          focused: { nil })
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let points = try [centre(a.element)]
        let drags = Dragging(tiler: tiler) { $0 == points[0] ? a.element : nil }
        let held: CGEventFlags = [.maskAlternate, .maskCommand]
        let send = { (type: CGEventType, point: CGPoint, flags: CGEventFlags) in
            drags.handle(Click(type, at: point, flags: flags))
        }

        // Plain clicks and drags are the app's.
        #expect(!send(.leftMouseDown, points[0], []) && !send(.leftMouseDragged, points[0], []))

        // Option-Command-drag A past B's middle: A's column moves right.
        let spans = tiler.columnSpans()
        let pastB = CGPoint(x: spans[1].minX + spans[1].width * 0.75, y: points[0].y)
        #expect(send(.leftMouseDown, points[0], held))
        settle()
        #expect(drags.drag?.id != nil)
        #expect(send(.leftMouseDragged, pastB, held) && send(.leftMouseUp, pastB, held))
        settle()
        #expect(drags.drag == nil && !drags.held)
        let (aMoved, bMoved) = try (#require(AXWindows.frame(of: a.element)), #require(AXWindows.frame(of: b.element)))
        #expect(aMoved.minX > bMoved.minX)

        // And back left past B's middle.
        let backPoint = try centre(a.element)
        let drags2 = Dragging(tiler: tiler) { $0 == backPoint ? a.element : nil }
        #expect(drags2.handle(Click(.leftMouseDown, at: backPoint, flags: held)))
        settle()
        #expect(drags2.handle(Click(.leftMouseUp, at: CGPoint(x: bMoved.minX + 10, y: backPoint.y), flags: held)))
        settle()
        #expect(try #require(AXWindows.frame(of: a.element)).minX < (AXWindows.frame(of: b.element)?.minX ?? 0))

        // Option-Command-Shift-drag on A: its column takes the width.
        let width = aMoved.width
        let grip = try centre(a.element)
        let drags3 = Dragging(tiler: tiler) { $0 == grip ? a.element : nil }
        #expect(drags3.handle(Click(.leftMouseDown, at: grip, flags: held.union(.maskShift))))
        settle()
        let wider = CGPoint(x: grip.x + 100, y: grip.y)
        // Two drags before the queue runs: only the newest is applied.
        #expect(drags3.handle(Click(.leftMouseDragged, at: CGPoint(x: grip.x + 50, y: grip.y), flags: held)))
        #expect(drags3.handle(Click(.leftMouseDragged, at: wider, flags: held)))
        #expect(drags3.handle(Click(.leftMouseUp, at: wider, flags: held)))
        settle()
        #expect(abs((AXWindows.frame(of: a.element)?.width ?? 0) - (width + 100)) < 2)

        #expect(throws: Never.self) { try tiler.reorder(99, toward: 0).get() }
        _ = tiler.restoreAll()
    }

    @Test func dragsMoveAndSizeAnyOtherWindowFreely() throws {
        let fixture = try Fixtures.launch(.c)
        defer { Fixtures.finish(.c, fixture) }
        let c = try window(.c)
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { [] }, focused: { nil })
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let points = try [CGPoint.zero, centre(c.element)]
        let drags = Dragging(tiler: tiler) { $0 == points[1] ? c.element : nil }
        let held: CGEventFlags = [.maskAlternate, .maskCommand]
        let send = { (type: CGEventType, point: CGPoint, flags: CGEventFlags) in
            drags.handle(Click(type, at: point, flags: flags))
        }

        // C is not tiled: it moves and resizes freely.
        let before = try #require(AXWindows.frame(of: c.element))
        #expect(send(.leftMouseDown, points[1], held))
        settle()
        #expect(send(.leftMouseUp, CGPoint(x: points[1].x + 30, y: points[1].y + 20), held))
        settle()
        let moved = try #require(AXWindows.frame(of: c.element))
        #expect(abs(moved.minX - (before.minX + 30)) < 2 && abs(moved.minY - (before.minY + 20)) < 2)
        let grabC = CGPoint(x: moved.midX, y: moved.midY)
        let drags4 = Dragging(tiler: tiler) { $0 == grabC ? c.element : nil }
        #expect(drags4.handle(Click(.leftMouseDown, at: grabC, flags: held.union(.maskShift))))
        settle()
        #expect(drags4.handle(Click(.leftMouseUp, at: CGPoint(x: grabC.x + 40, y: grabC.y + 30), flags: held)))
        settle()
        let sized = try #require(AXWindows.frame(of: c.element))
        #expect(abs(sized.width - (moved.width + 40)) < 2 && abs(sized.height - (moved.height + 30)) < 2)

        // Over no window: the click is kept, and nothing moves.
        #expect(send(.leftMouseDown, MouseTapTests.nowhere, held))
        settle()
        #expect(drags.drag == nil && send(.leftMouseUp, MouseTapTests.nowhere, held))
        settle()
        #expect(AXWindows.frame(of: c.element) == sized)
    }

    @Test func theWindowUnderThePointerIsFoundAndTheControllerTaps() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.finish(.a, fixture) }
        let (pid, element) = try window(.a)
        #expect(Fixtures.request("front", .a) == "front")
        try pump("A is the top window at its centre") { AXWindows.owner(at: (try? centre(element)) ?? .zero) == pid }
        let found = try #require(AXWindows.window(at: try centre(element)))
        #expect(CFEqual(found, element))
        #expect(AXWindows.window(at: MouseTapTests.nowhere) == nil)

        // A window of this process over A, as Makiniri's ring would be,
        // is passed over: the window under it is still A.
        let point = try centre(element)
        let primary = NSScreen.screens.first?.frame.height ?? 0
        let cover = NSWindow(contentRect: NSRect(x: point.x - 50, y: primary - point.y - 50, width: 100, height: 100),
                             styleMask: .borderless, backing: .buffered, defer: false)
        cover.isReleasedWhenClosed = false
        cover.orderFrontRegardless()
        defer { cover.orderOut(nil) }
        try pump("the cover is on screen") {
            (CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])?.first {
                $0[kCGWindowOwnerPID as String] as? pid_t == getpid()
            } != nil
        }
        #expect(AXWindows.owner(at: point) == pid)

        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip),
                                          options: TileOptions(pids: [pid], state: Scratch.state())) { _ in }
        #expect(controller.start(trusted: true) == nil)
        #expect(controller.mouse?.isActive == true && controller.drags != nil)
        // A Option-Command click on the tiled window finds it through the
        // real lookup, and lets go again.
        let drags = try #require(controller.drags)
        // Under load the glide into the tile, or the window list behind it,
        // can lag: click once A rests where it was tiled and is found there.
        try pump("A has stopped gliding") { controller.session?.tiler.motion?.isRunning != true }
        try drain(controller.session?.tiler)
        let grip = try centre(element)
        try pump("A is the window at its centre") { AXWindows.owner(at: grip) == pid }
        #expect(drags.handle(Click(.leftMouseDown, at: grip, flags: [.maskAlternate, .maskCommand])))
        settle()
        #expect(drags.drag?.id != nil)
        #expect(drags.handle(Click(.leftMouseUp, at: grip, flags: [])))
        settle()
        controller.stop()
        #expect(controller.mouse == nil && MouseTap.current == nil)
    }
}

@MainActor struct DragEdgeTests {
    @Test func theEdgeZoneIsFortyPointsInsideEachSide() {
        let area = CGRect(x: 0, y: 0, width: 1000, height: 600)
        #expect(Dragging.edge(of: 10, in: area) == -1 && Dragging.edge(of: 990, in: area) == 1)
        #expect(Dragging.edge(of: 500, in: area) == 0)
        #expect(Dragging.edge(of: 30, in: CGRect(x: 0, y: 0, width: 60, height: 60)) == 0, "both edges: stay")
    }
}

extension WindowTests {
    private func strip(_ names: [FixtureName], width: CGFloat? = nil) throws -> (tiler: Tiler, windows: [AXUIElement]) {
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil })
        var area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        area.size.width = width ?? area.width
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        return (tiler, try pids.map { try #require(AXWindows.windows(of: $0).first) })
    }

    private func minX(_ element: AXUIElement) -> CGFloat {
        AXWindows.frame(of: element)?.minX ?? .nan
    }

    @Test func aColumnHeldAtTheScreenEdgeTravelsAlongTheStrip() throws {
        // Four half-width columns on a 1000-point strip, the view at the
        // start: a long trip, so the camera moves well away from where the
        // drag began.
        let names = FixtureName.allCases
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let (tiler, windows) = try strip(names, width: 1000)
        let first = try #require(tiler.tiled.first { CFEqual($0.value.element, windows[0]) }?.key)
        #expect(throws: Never.self) { try tiler.perform("focus \(first)").get() }
        try drain(tiler)
        let others = windows.dropFirst()
        let grip = CGPoint(x: 500_000, y: 300) // any point the lookup maps to A
        let drags = Dragging(tiler: tiler) { $0 == grip ? windows[0] : nil }
        let held: CGEventFlags = [.maskAlternate, .maskCommand]
        let right = CGPoint(x: tiler.area.maxX - 10, y: 300)
        #expect(drags.handle(Click(.leftMouseDown, at: grip, flags: held)))
        settle()
        #expect(drags.handle(Click(.leftMouseDragged, at: right, flags: held)))
        settle(0.05)
        #expect(drags.edge == 1)
        #expect(drags.handle(Click(.leftMouseDragged, at: right, flags: held))) // still there: one timer
        settle(1.5)
        #expect(others.allSatisfy { minX(windows[0]) > minX($0) }, "A reached the end")

        // Out of the edge zone, a little way back: the pointer holds A where
        // the edge left it, so A stays at the end.
        let back = CGPoint(x: tiler.area.maxX - 150, y: 300)
        #expect(drags.handle(Click(.leftMouseDragged, at: back, flags: held)))
        settle()
        #expect(drags.edge == 0)
        #expect(others.allSatisfy { minX(windows[0]) > minX($0) }, "A stays at the end")

        let left = CGPoint(x: tiler.area.minX + 10, y: 300)
        #expect(drags.handle(Click(.leftMouseDragged, at: left, flags: held)))
        settle(1.5)
        #expect(drags.edge == -1)
        #expect(others.allSatisfy { minX(windows[0]) < minX($0) }, "and back to the start")
        #expect(drags.handle(Click(.leftMouseUp, at: left, flags: held)))
        settle()
        #expect(drags.edge == 0 && drags.drag == nil)
        _ = tiler.restoreAll()
    }

    @Test func aStackedRowTakesTheHeightDraggedOrSetByHand() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let (tiler, windows) = try strip(names)
        #expect(throws: Never.self) { try tiler.perform("consume-or-expel-left").get() } // B under A
        try drain(tiler)
        let (upper, lower) = try (#require(AXWindows.frame(of: windows[0])), #require(AXWindows.frame(of: windows[1])))
        #expect(lower.minY > upper.maxY)

        // Option-Command-Shift-drag B up 100 points: B loses them, A gains them.
        let grip = CGPoint(x: lower.midX, y: lower.midY)
        let drags = Dragging(tiler: tiler) { $0 == grip ? windows[1] : nil }
        let resize: CGEventFlags = [.maskAlternate, .maskCommand, .maskShift]
        #expect(drags.handle(Click(.leftMouseDown, at: grip, flags: resize)))
        settle()
        #expect(drags.handle(Click(.leftMouseUp, at: CGPoint(x: grip.x, y: grip.y - 100), flags: resize)))
        settle()
        let shorter = try #require(AXWindows.frame(of: windows[1]))
        #expect(abs(shorter.height - (lower.height - 100)) < 2)
        #expect(abs((AXWindows.frame(of: windows[0])?.height ?? 0) - (upper.height + 100)) < 2)

        // Resized the ordinary way (A's bottom edge, a person's drag): the
        // stack keeps it, and B makes room.
        let taller = try #require(AXWindows.frame(of: windows[0]))
        AXWindows.resize(windows[0], to: CGSize(width: taller.width, height: taller.height - 60))
        #expect(throws: Never.self) { try tiler.refresh().get() }
        let (top, bottom) = (AXWindows.frame(of: windows[0]), AXWindows.frame(of: windows[1]))
        #expect(abs((top?.height ?? 0) - (taller.height - 60)) < 2, "\(String(describing: top))")
        #expect(abs((bottom?.height ?? 0) - (shorter.height + 60)) < 2, "\(String(describing: bottom))")
        _ = tiler.restoreAll()
    }
}
