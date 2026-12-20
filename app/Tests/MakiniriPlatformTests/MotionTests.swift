// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What tiling shows and how it moves: the focus ring, the menu-bar strip,
// the trackpad gesture and the glide. Values are tested directly; the
// glide on fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

@MainActor struct OverlayTests {
    let left = CGRect(x: 0, y: 0, width: 100, height: 50)
    let right = CGRect(x: 112, y: 0, width: 200, height: 50)

    @Test func aLayoutNamesTheFocusedFrameOnlyWhenItExists() {
        #expect(TileLayout(windows: [left, right], focus: 1).focusedFrame == right)
        #expect(TileLayout(windows: [left], focus: 3).focusedFrame == nil)
        #expect(TileLayout().focusedFrame == nil)
    }

    @Test func theIconDrawsOneBarPerColumnInProportion() {
        let bounds = CGRect(origin: .zero, size: StripIcon.size)
        #expect(StripIcon.bars(TileLayout(), in: bounds).isEmpty)
        let bars = StripIcon.bars(TileLayout(windows: [left, right], focus: 0), in: bounds)
        #expect(bars.count == 2 && bars[0].minX == 1 && bars[1].width > bars[0].width)
        #expect(bars[1].maxX <= bounds.maxX)
        let image = StripIcon.image(TileLayout(windows: [left, right], focus: 0))
        #expect(image.isTemplate && image.accessibilityDescription == "Makiniri: 1 of 2")
        #expect(image.tiffRepresentation != nil) // draws it

        // Two windows stacked in the right column: one bar each, one above
        // the other (the icon's origin is at the bottom), and still two
        // columns.
        let upper = CGRect(x: 112, y: 0, width: 200, height: 19)
        let lower = CGRect(x: 112, y: 31, width: 200, height: 19)
        let stacked = TileLayout(windows: [left, upper, lower], focus: 2)
        let rows = StripIcon.bars(stacked, in: bounds)
        #expect(rows[1].minX == rows[2].minX && rows[1].minY > rows[2].maxY)
        #expect(rows[0].height > rows[1].height && rows[1].maxY <= bounds.maxY - 2 && rows[2].minY >= 2)
        #expect(stacked.columns == 2 && StripIcon.image(stacked).accessibilityDescription == "Makiniri: 2 of 2")
        // The bar's words, as niri's would say them: the app, then where.
        var named = stacked
        named.focusedApp = "Safari"
        #expect(named.position == "Safari · 2 of 2")
        // The model's count wins over the frames: far columns have none.
        named.column = ColumnPlace(index: 6, count: 40)
        #expect(named.position == "Safari · 7 of 40")
        #expect(TileLayout(windows: [left, right]).position == "2 columns")
        #expect(TileLayout(windows: [left], focus: 4, focusedApp: "Mail").position == "1 column")
    }

    /// beonux fits its symbols to the pixel grid: the menu-bar icons'
    /// straight edges land on whole pixels at 1x and 2x, so the row
    /// through their middle is ink or not, never a blur between.
    @Test func theMenuBarIconsAreSharpAtEverySize() throws {
        #expect(NSGraphicsContext.current == nil && StripIcon.pixels() == 2, "no context: a Retina menu bar")
        let strip = StripIcon.image(TileLayout(windows: [left, right], focus: 0))
        for (icon, scale) in [(strip, 1), (strip, 2), (StripIcon.mark(), 1), (StripIcon.mark(), 2)] {
            let wide = Int(icon.size.width) * scale, high = Int(icon.size.height) * scale
            let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high,
                                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                       isPlanar: false, colorSpaceName: .deviceRGB,
                                                       bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            icon.draw(in: NSRect(x: 0, y: 0, width: wide, height: high))
            NSGraphicsContext.restoreGraphicsState()
            let row = (0..<wide).map { bitmap.colorAt(x: $0, y: high / 2)?.alphaComponent ?? 0 }
            #expect(row.contains { $0 > 0.8 } && row.allSatisfy { $0 < 0.2 || $0 > 0.8 },
                    "\(icon.accessibilityDescription ?? "") at \(scale)x: \(row.map { Int($0 * 9) })")
        }
        #expect(StripIcon.fitted(CGRect(x: 1.3, y: 2.6, width: 4.5, height: 0.1), line: 1, scale: 1)
                    == CGRect(x: 1.5, y: 2.5, width: 4, height: 1))
        #expect(StripIcon.fitted(CGRect(x: 1.3, y: 2.6, width: 4.5, height: 3), line: 0, scale: 2)
                    == CGRect(x: 1.5, y: 2.5, width: 4.5, height: 3))
    }

    @Test func theIdleIconIsTheMarkTheLogoDraws() throws {
        let icon = StripIcon.mark()
        #expect(icon.isTemplate && icon.accessibilityDescription == "Makiniri")
        #expect(icon.size == NSSize(width: 28, height: 16), "the logo's proportions at menu-bar height")
        // Drawn at 2x: every column an outline glazed at 18% of the ink,
        // as beonux draws closed shapes and the logo does.
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 56, pixelsHigh: 32,
                                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                   isPlanar: false, colorSpaceName: .deviceRGB,
                                                   bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        icon.draw(in: NSRect(x: 0, y: 0, width: 56, height: 32))
        NSGraphicsContext.restoreGraphicsState()
        let alpha = { (x: Int, y: Int) in bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0 }
        let glazed = { (x: Int) in abs(alpha(x, 16) - 0.18) < 0.03 }
        #expect(glazed(28) && glazed(5) && glazed(51), "every column glazed: \(alpha(28, 16))")
        #expect(alpha(1, 16) > 0.5 && alpha(18, 16) > 0.5 && alpha(54, 16) > 0.5, "and outlined")
        #expect(alpha(15, 16) < 0.1, "a gap between columns")
    }

    @Test func theRingSitsJustOutsideTheFocusedWindowAndHides() {
        let ring = FocusRing()
        ring.show(around: CGRect(x: 100, y: 50, width: 400, height: 300), primaryHeight: 1000)
        #expect(ring.window.isVisible && !ring.window.canBecomeKey && ring.window.ignoresMouseEvents)
        #expect(!ring.window.isAccessibilityElement(), "decoration: VoiceOver skips it")
        #expect(ring.window.frame == CGRect(x: 96, y: 646, width: 408, height: 308))
        ring.show(around: CGRect(x: 200, y: 50, width: 400, height: 300), primaryHeight: 1000)
        #expect(ring.window.frame.minX == 196)
        ring.show(around: nil, primaryHeight: 1000)
        #expect(!ring.window.isVisible)
    }

    /// The ring belongs to the Desktop it is drawn on, so it slides away
    /// with that Desktop's windows; it is taken down when another Desktop
    /// lands, and drawn there around that Desktop's focused window.
    @Test func theRingStaysOnItsDesktopUntilAnotherLands() {
        let options = TileOptions(pids: [], state: Scratch.state())
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        let behaviour = controller.ring.window.collectionBehavior
        #expect(behaviour.contains(.moveToActiveSpace) && !behaviour.contains(.canJoinAllSpaces))
        controller.ring.show(around: CGRect(x: 100, y: 50, width: 400, height: 300), primaryHeight: 1000)
        controller.desktopChanged()
        #expect(!controller.ring.window.isVisible, "nothing tiled on this Desktop yet: no ring")
    }

    @Test func aSidewaysSwipeMovesTheFocusOneColumnPerStep() throws {
        var gesture = ScrollGesture()
        #expect(gesture.feed(Scroll(deltaX: -30, held: true)) == nil)
        #expect(gesture.feed(Scroll(deltaX: -30, held: true)) == .focusRight)
        #expect(gesture.feed(Scroll(deltaX: 70, held: true)) == .focusLeft && gesture.travel == 10)
        #expect(gesture.feed(Scroll(deltaX: 70, held: true, momentum: true)) == nil && gesture.travel == 0)
        #expect(gesture.feed(Scroll(deltaX: 90, held: false)) == nil)
        let scroll = Scroll(try swipe(-80, flags: [.maskAlternate, .maskCommand]))
        #expect(scroll.held && scroll.deltaX < 0 && !scroll.momentum)
        #expect(!Scroll(try swipe(-80, flags: .maskCommand)).held)
    }

    @Test func theKeyGuideListsEveryChordOnce() {
        #expect(Set(KeyGuide.order) == Set(StripAction.allCases) && KeyGuide.order.count == StripAction.allCases.count)
        let rows = KeyGuide.rows
        // The swipe adds a row; workspaces 1 to 9 show as one row each way.
        #expect(rows.count == StripAction.allCases.count + 1 - 16)
        #expect(rows.contains(KeyRow(keys: "⌥⌘1…9", summary: "Show workspace 1 to 9")))
        #expect(rows.contains(KeyRow(keys: "⌃⌥⌘1…9", summary: "Move the column to workspace 1 to 9")))
        #expect(rows.first == KeyRow(keys: "⌥⌘←", summary: "Focus the column on the left"))
        #expect(rows[2].keys == "⌃⌥⌘←" && rows[4].keys == "⌥⌘ + swipe")
        #expect(rows.last == KeyRow(keys: "⌥⌘Q", summary: "Stop tiling, every window back"))
        let grid = KeyGuide.grid()
        #expect(grid.numberOfRows == (rows.count + 1) / 2 && grid.numberOfColumns == 4)
    }

    @Test func theEverydayKeysAreFewAndPaired() {
        #expect(KeyGuide.essentials == [
            KeyRow(keys: "⌥⌘← →", summary: "Focus left or right"),
            KeyRow(keys: "⌃⌥⌘← →", summary: "Move the window left or right"),
            KeyRow(keys: "⌥⌘⇞ ⇟", summary: "Workspace above or below"),
            KeyRow(keys: "⌥⌘R", summary: "Change the width"),
            KeyRow(keys: "⌥⌘F", summary: "Full width, and back"),
            KeyRow(keys: "⌥⌘O", summary: "See every window"),
            KeyRow(keys: "⌥⌘Z", summary: "Undo"),
            KeyRow(keys: "⌥⌘Q", summary: "Stop tiling")
        ])
        #expect(KeyGuide.more == "Press ⌥⇧⌘/ again for every key")
        #expect(KeyGuide.short().numberOfRows == 8 && KeyGuide.short().numberOfColumns == 2)
    }

    @Test func theKeyOverlayShowsTogglesAndHidesItself() {
        let overlay = KeyOverlay()
        #expect(!overlay.isShown && overlay.panel.frame.width > 100)
        let short = overlay.panel.frame.height
        overlay.toggle()
        #expect(overlay.isShown && !overlay.panel.canBecomeKey && !overlay.expanded)
        overlay.toggle()
        #expect(overlay.isShown && overlay.expanded && overlay.panel.frame.height > short, "then every key")
        overlay.toggle()
        #expect(!overlay.isShown && !overlay.expanded && overlay.panel.frame.height == short, "then nothing")
        overlay.show(for: 0.05)
        #expect(overlay.isShown)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        #expect(!overlay.isShown)
    }

    /// The owner (2026-12-20): a click outside the guide hides it at
    /// once, and so does Escape; other keys leave it.
    @Test func aClickOrEscapeHidesTheKeyOverlay() throws {
        let overlay = KeyOverlay()
        let key = { (code: UInt16) in
            try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                          windowNumber: 0, context: nil, characters: "",
                                          charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
        }
        overlay.toggle()
        overlay.dismissal(try key(0)) // "a"
        #expect(overlay.isShown, "another key leaves it")
        overlay.dismissal(try key(53))
        #expect(!overlay.isShown, "Escape hides it")
        overlay.toggle()
        let click = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [],
                                                    timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0,
                                                    clickCount: 1, pressure: 1))
        overlay.dismissal(click)
        #expect(!overlay.isShown, "a click hides it")
    }

    @Test func easingStartsFastAndSettles() {
        #expect(Motion.eased(0) == 0 && Motion.eased(1) == 1)
        #expect(Motion.eased(0.5) > 0.5)
        #expect(Motion.eased(-1) == 0 && Motion.eased(2) == 1)
    }

    /// P1.2: what is drawn at each tick is on the curve at that tick's
    /// time, within 0.5 pt, at 60 and 120 Hz, with ticks up to a quarter
    /// frame late or early, and for a glide retargeted half way.
    @Test(arguments: [60.0, 120.0])
    func eachTickIsDrawnOnTheCurveAtItsTime(rate: Double) {
        let element = AXUIElementCreateApplication(getpid())
        var now: UInt64 = 1_000_000_000
        var drawn: [(time: UInt64, rect: CGRect)] = []
        var size: CGSize?
        let writer = Motion.Writer(place: { _, rect in
            drawn.append((now, rect))
            size = size ?? rect.size
        }, move: { _, point in drawn.append((now, CGRect(origin: point, size: size ?? .zero))) })
        let from = CGRect(x: 12, y: 12, width: 400, height: 700)
        let move = Motion.Move(element: element, from: from, target: CGRect(x: 1612, y: 40, width: 600, height: 700))
        let began = now
        let motion = Motion([move], budget: 1, length: Motion.duration, rate: nil, clock: { now }, writer: writer)
        let frame = 1e9 / rate
        var tick = 0.0
        var jitter = [0.25, -0.25, 0.1, 0.0, -0.2].makeIterator()
        while motion.progress < 1 {
            tick += 1
            let late = jitter.next() ?? 0.15
            now = began + UInt64((tick + late) * frame)
            motion.tick()
        }
        #expect(drawn.count >= Int(Motion.duration * rate) && drawn.count <= Int(Motion.duration * rate) + 2,
                "one write a refresh: \(drawn.count)")
        for (time, rect) in drawn {
            let curve = Motion.frame(of: move, at: Double(time - began) / 1e9 / Motion.duration)
            #expect(abs(rect.minX - curve.minX) <= 0.5 && abs(rect.minY - curve.minY) <= 0.5,
                    "\(rate) Hz at \(Double(time - began) / 1e6) ms: \(rect.origin) against \(curve.origin)")
            #expect(rect.size == move.target.size, "the new size from the first write")
        }
        #expect(drawn.last?.rect.origin == move.target.origin, "ends exactly on the target")

        // Retargeted half way: the new glide starts where the old one has it.
        now = began
        let first = Motion([move], budget: 1, rate: nil, clock: { now }, writer: writer)
        now = began + UInt64(Motion.duration / 2 * 1e9)
        first.tick()
        let half = first.shown(element) ?? .zero
        #expect(half.minX > from.minX && half.minX < move.target.minX, "half way: \(half)")
        let back = Motion.Move(element: element, from: half, target: from)
        drawn.removeAll()
        let second = Motion([back], budget: 1, rate: nil, clock: { now }, writer: writer)
        #expect(drawn.first?.rect.origin == half.origin, "no jump at the handover")
        now += UInt64(Motion.duration * 1e9)
        second.tick()
        #expect(drawn.last?.rect.origin == from.origin && second.progress == 1)
    }

    /// A resize can cost an app a whole relayout, so a glide sends one
    /// only when the size changes, once, at its first write; a scroll or
    /// a swap, and a glide cut short by a slow tick, only move.
    @Test func aGlideSendsASizeOnlyWhenTheSizeChanges() {
        let element = AXUIElementCreateApplication(getpid())
        var now: UInt64 = 1_000_000_000
        var placed = 0, moved = 0
        let writer = Motion.Writer(place: { _, _ in placed += 1 }, move: { _, _ in moved += 1 })
        let from = CGRect(x: 12, y: 12, width: 400, height: 700)
        let wider = CGRect(x: 612, y: 12, width: 500, height: 700)
        for (target, sizes) in [(from.offsetBy(dx: 600, dy: 0), 0), (wider, 1)] {
            placed = 0
            moved = 0
            let motion = Motion([.init(element: element, from: from, target: target)], budget: 1, rate: nil,
                                clock: { now }, writer: writer)
            while motion.progress < 1 {
                now += 8_000_000
                motion.tick()
            }
            #expect(placed == sizes && moved > 1, "\(target.size): \(placed) sizes, \(moved) moves")
        }
        placed = 0
        moved = 0
        let slow = Motion([.init(element: element, from: from, target: from.offsetBy(dx: 40, dy: 0))], budget: -1,
                          rate: nil, clock: { now }, writer: writer)
        #expect(slow.progress == 1 && placed == 0 && moved == 2, "cut short: \(placed) sizes, \(moved) moves")
    }

    @Test func aGlideWithNoLengthIsPlacedAtOnce() {
        let element = AXUIElementCreateApplication(getpid())
        var placed: [CGRect] = []
        let target = CGRect(x: 100, y: 0, width: 10, height: 10)
        let motion = Motion([.init(element: element, from: .zero, target: target)], budget: 1, length: 0, rate: nil,
                            writer: .init(place: { placed.append($1) }, move: { _, _ in }))
        #expect(motion.progress == 1 && placed == [target] && !motion.isRunning)
        #expect(Motion.refreshRate() >= 60)
    }
}

/// A horizontal scroll event, built and never posted.
func swipe(_ deltaX: Int32, flags: CGEventFlags) throws -> NSEvent {
    let event = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                     wheel1: 0, wheel2: deltaX, wheel3: 0))
    event.flags = flags
    return try #require(NSEvent(cgEvent: event))
}

extension WindowTests {
    @Test func windowsGlideIntoPlaceAndAGlideCanBeOvertaken() throws {
        let names = [FixtureName.a, .b, .c]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, animate: true, budget: 1) // the slow path has its own test
        tiler.reduceMotion = { false } // the host's own setting has its own test (CI runners turn it on)
        var layouts: [TileLayout] = []
        tiler.onLayout = { layouts.append($0) }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        #expect(tiler.motion == nil && layouts.last?.windows.count == 3 && layouts.last?.focus == 2)

        #expect(throws: Never.self) { try tiler.perform("cycle-width").get() }
        #expect(tiler.motion?.isRunning == true)
        #expect(throws: Never.self) { try tiler.refresh().get() } // mid-glide: no resize is read
        #expect(throws: Never.self) { try tiler.perform("focus-left").get() }
        #expect(throws: Never.self) { try tiler.perform("move-left").get() }
        let deadline = Date().addingTimeInterval(2)
        while tiler.motion?.isRunning == true, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        #expect(tiler.motion?.isRunning == false)
        let shown: [CGRect] = tiler.tiled.values.compactMap { AXWindows.frame(of: $0.element) }
        for column in tiler.layout.windows where column.intersects(area) {
            let match = shown.contains { (frame: CGRect) -> Bool in
                abs(frame.minX - column.minX) < 1 && abs(frame.width - column.width) < 1
            }
            #expect(match)
        }
        #expect(throws: Never.self) { try tiler.perform("focus-right").get() }
        #expect(tiler.restoreAll() == 3 && tiler.motion == nil)

        let element = try #require(tiler.tiled[0]?.element)
        let from = try #require(AXWindows.frame(of: element))
        let slow = Motion([.init(element: element, from: from, target: from.offsetBy(dx: 40, dy: 0))], budget: -1,
                          writer: .init(place: { _, _ in }, move: { _, _ in }))
        #expect(!slow.isRunning && slow.progress == 1)
        #expect(slow.shown(element)?.minX == from.minX + 40)
        _ = tiler.restoreAll()
    }

    @Test func theControllerRingsTheFocusAndScrollsOnASwipe() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip),
                                          options: TileOptions(pids: pids, state: Scratch.state())) { _ in }
        var layouts: [TileLayout] = []
        controller.onLayout = { layouts.append($0) }
        #expect(controller.start(trusted: true) == nil)
        try drain(controller.session?.tiler)
        #expect(controller.ring.window.isVisible && layouts.last?.focus == 1 && controller.keys.isShown)
        Hotkeys.handler?(.keys)
        #expect(controller.keys.isShown && controller.keys.expanded, "every key")
        Hotkeys.handler?(.keys)
        #expect(!controller.keys.isShown)
        // Switching apps refreshes at once, well inside the 0.5 s poll.
        NSRunningApplication(processIdentifier: pids[0])?.activate()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        #expect(layouts.last?.focus == 0)
        controller.scrolled(try swipe(-90, flags: [.maskAlternate, .maskCommand]))
        #expect(layouts.last?.focus == 1)
        controller.scrolled(try swipe(-90, flags: []))
        #expect(layouts.last?.focus == 1)
        controller.stop()
        #expect(!controller.ring.window.isVisible && layouts.last == TileLayout())
        #expect(controller.start(trusted: true) == nil)
        #expect(!controller.keys.isShown) // the guide shows itself once
        controller.stop()
    }
}

extension WindowTests {
    @Test func reduceMotionPlacesWindowsAtOnce() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        var reduce = true
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, animate: true, budget: 1)
        tiler.reduceMotion = { reduce }
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        #expect(throws: Never.self) { try tiler.perform("cycle-width").get() }
        try drain(tiler)
        #expect(tiler.motion?.isRunning != true, "Reduce Motion: no glide")
        let focused = try #require(tiler.layout.focusedFrame)
        let shown = tiler.tiled.values.compactMap { AXWindows.frame(of: $0.element) }
        #expect(shown.contains { abs($0.minX - focused.minX) < 1 && abs($0.width - focused.width) < 1 },
                "already in place")
        reduce = false // turned off while tiling: the glide is back
        #expect(throws: Never.self) { try tiler.perform("move-left").get() } // the two columns swap
        #expect(tiler.motion?.isRunning == true)
        reduce = true // turned on while that glide still runs
        #expect(throws: Never.self) { try tiler.perform("move-right").get() } // and swap back
        #expect(tiler.motion?.moves.isEmpty != false, "no window glides on")
        try pump("the old glide's steps end", seconds: 2) { tiler.motion?.isRunning != true }
        try drain(tiler)
        for (id, window) in tiler.tiled { // each where the last layout put it, not where the old glide went
            let shown = try #require(AXWindows.frame(of: window.element))
            let placed = try #require(tiler.placed[id])
            #expect(abs(shown.minX - placed.minX) < 1 && abs(shown.width - placed.width) < 1, "\(shown) \(placed)")
        }
    }
}

extension WindowTests {
    @Test func niriAnimationsSlowTheGlideOrTurnItOff() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, animate: true, budget: 1)
        tiler.reduceMotion = { false } // glide whatever the host's setting (CI runners turn it on)
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        let settled = { try pump("the glide ends", seconds: 2) { tiler.motion?.isRunning != true } }

        #expect(throws: Never.self) { try tiler.perform("move-left").get() }
        #expect(tiler.motion?.isRunning == true && tiler.motion?.length == Motion.duration, "niri's own")
        try settled()
        tiler.slowdown = 2 // `animations { slowdown 2; }`
        #expect(throws: Never.self) { try tiler.perform("move-right").get() }
        #expect(tiler.motion?.isRunning == true && tiler.motion?.length == Motion.duration * 2, "twice as long")
        try settled()
        tiler.slowdown = nil // `animations { off; }`
        #expect(throws: Never.self) { try tiler.perform("move-left").get() }
        #expect(tiler.motion?.isRunning != true, "off: placed at once")
    }
}
