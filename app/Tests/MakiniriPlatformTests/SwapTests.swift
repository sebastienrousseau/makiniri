// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A tiled window put on another column's place, as macOS's own tiling
// (Control-Globe-Shift-arrow, "Arrange Left and Right") does: the
// columns trade places and stay so, instead of being put back.

import AppKit
import FixtureKit
import Testing
@testable import Tiling

extension WindowTests {
    @Test func aWindowPutOnAnotherColumnsPlaceSwapsTheColumns() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, animate: false, budget: 1)
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let order: [Int] = Self.order(of: tiler)
        try #require(order.count == 2)
        let target: CGRect = try #require(tiler.placed[order[1]])
        let moved: AXUIElement = try #require(tiler.tiled[order[0]]?.element)

        // Put the left window where the right one is, as macOS would.
        _ = AXWindows.place(moved, at: target)
        let swapped: [Int] = [order[1], order[0]]
        try pump("the columns trade places", seconds: 5) {
            _ = tiler.refresh()
            try? drain(tiler)
            return Self.order(of: tiler) == swapped
        }
        // And stay so: read back where they are now, nothing is put back.
        for _ in 0..<4 {
            _ = tiler.refresh()
            try drain(tiler)
        }
        #expect(Self.order(of: tiler) == swapped)
        let shown: CGRect = try #require(AXWindows.frame(of: moved))
        #expect(abs(shown.minX - target.minX) < 2, "on the right, where it was put: \(shown)")
    }

    /// The tiled windows' ids, left to right.
    private static func order(of tiler: Tiler) -> [Int] {
        tiler.placed.sorted { $0.value.minX < $1.value.minX }.map(\.key)
    }
}
