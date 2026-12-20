// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A display going and coming back (plan P1.16, F19), on two halves of
// the main screen standing in for two displays: the layout is kept, a
// display gone lends its workspace to the other until it returns, and a
// glide in flight never carries a window to a place from before the
// change. Fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Foundation
import Testing
@testable import Tiling

extension WindowTests {
    @Test func aDisplayGoneLendsItsWindowsAndTheyGoHomeWhenItReturns() throws {
        let names: [FixtureName] = [.a, .b, .c]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        let half = (screen.width / 2).rounded(.down)
        let left = DisplayArea(key: 7, area: CGRect(x: screen.minX, y: screen.minY, width: half, height: screen.height))
        let right = DisplayArea(key: 9, area: CGRect(x: screen.minX + half, y: screen.minY,
                                                     width: screen.width - half, height: screen.height))
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          animate: true, budget: 1)
        tiler.reduceMotion = { false }
        defer { _ = tiler.restoreAll() }
        #expect(throws: Never.self) { try tiler.start(keyed: [left, right]).get() }
        try drain(tiler)
        let elements = try pids.map { try #require(AXWindows.windows(of: $0).first) }
        let ids = try elements.map { try #require(tiler.id(of: $0)) }
        func frame(_ index: Int) -> CGRect { AXWindows.frame(of: elements[index]) ?? .zero }
        func centre(_ index: Int) -> CGPoint { CGPoint(x: frame(index).midX, y: frame(index).midY) }
        // A and B on the left display, C on the right.
        for (index, side) in [(0, "left"), (1, "left"), (2, "right")] {
            #expect(throws: Never.self) { try tiler.perform("focus \(ids[index])", "move-to-display-\(side)").get() }
            try drain(tiler)
        }
        #expect(throws: Never.self) { try tiler.perform("focus \(ids[0])").get() }
        try drain(tiler)
        settle(Motion.duration * 3)
        #expect(left.area.contains(centre(0)) && left.area.contains(centre(1)) && right.area.contains(centre(2)))

        // A glides to a new width; before it lands, the right display goes
        // and the left one loses 100 points of height, so the glide's
        // target is no longer A's place.
        #expect(throws: Never.self) { try tiler.perform("width \(ids[0]) \(half / 3)").get() }
        try drain(tiler)
        let shorter = DisplayArea(key: 7, area: CGRect(x: left.area.minX, y: left.area.minY,
                                                       width: left.area.width, height: left.area.height - 100))
        #expect(throws: Never.self) { try tiler.rearrange([shorter]).get() }
        try drain(tiler)
        #expect(tiler.motion == nil, "the glide dropped with the arrangement it was for")
        let placedNow = [frame(0), frame(1)]
        #expect(tiler.parked[ids[2]] == 0, "C lent to the left display, out of sight")
        #expect(!shorter.area.contains(centre(2)), "C out of sight")
        #expect(placedNow.allSatisfy { $0.maxY <= shorter.area.maxY }, "A and B fit the shorter display at once")
        settle(Motion.duration * 3)
        #expect([frame(0), frame(1)] == placedNow, "nothing from before the change lands later")

        // The left display grows back: C, still lent, hides in its new
        // corner (as far down as macOS lets a window go).
        let hidden = frame(2)
        #expect(throws: Never.self) { try tiler.rearrange([left]).get() }
        try drain(tiler)
        #expect(frame(2).minY > hidden.minY && frame(2).minX == left.area.maxX - 1, "parked again where the display is")

        // The right display returns: C goes home, A and B stay.
        #expect(throws: Never.self) { try tiler.rearrange([left, right]).get() }
        try drain(tiler)
        #expect(right.area.contains(centre(2)) && tiler.parked.isEmpty)
        #expect(left.area.contains(centre(0)) && left.area.contains(centre(1)))
        #expect(tiler.tiled.count == 3, "every window still held")
    }
}
