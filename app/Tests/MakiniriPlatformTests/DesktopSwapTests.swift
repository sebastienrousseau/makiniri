// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The owner's sequence (2026-12-20): two windows on Desktop 2, swapped
// with macOS's tiling keys and the right one focused; Desktop 3 holds
// one window filling the screen. Going to Desktop 3 and back must leave
// that window filling the screen and the two in their swapped order.
// Fixture windows only; a listing stands in for the Desktop shown.

import AppKit
import FixtureKit
import Testing
@testable import Tiling

extension WindowTests {
    /// `chromeFirst`: Desktop 3's window is tiled before Desktop 2's (the
    /// lower id), or after them, as the owner's Chrome was.
    @Test(arguments: [true, false])
    func aSwapAndAFullScreenWindowSurviveDesktopSwitches(chromeFirst: Bool) throws {
        let names: [FixtureName] = [.a, .b, .c]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let windows = try pids.map { try #require(AXWindows.windows(of: $0).first) }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        let listing = Listing()
        // C, on Desktop 3, fills the screen.
        _ = AXWindows.place(windows[2], at: screen)
        let desktop = { (three: Bool) in
            listing.shown = three ? [pids[2]] : [pids[0], pids[1]]
            listing.front = windows[three ? 2 : 0]
        }
        desktop(chromeFirst)
        let tiler = try Self.followingTiler(pids, listing, screen)
        defer { _ = tiler.restoreAll() }
        let step = { (what: String) throws in
            // The first listing of a Desktop already holds only its windows.
            _ = tiler.refresh()
            try drain(tiler)
            let shown = Set(tiler.tiled.filter { !tiler.away.contains($0.key) }.map(\.value.pid))
            #expect(shown == listing.shown, "\(what): the strip holds this Desktop's windows only")
            for _ in 0..<3 {
                _ = tiler.refresh()
                try drain(tiler)
            }
            let frames = windows.map { AXWindows.frame(of: $0).map { "\(Int($0.minX)),\(Int($0.width))" } ?? "-" }
            print("STEP \(what): away \(tiler.away.sorted()) placed \(tiler.placed.mapValues { Int($0.minX) }) "
                + "frames \(frames)")
        }
        try step("start")
        desktop(true)
        try step("desktop 3 first")
        let first = try #require(AXWindows.frame(of: windows[2]))
        #expect(abs(first.width - screen.width) < 2, "C fills: \(first)")
        desktop(false)
        try step("desktop 2")
        // Swap A and B as macOS's keys would, and focus A, now on the right.
        let order = tiler.placed.filter { !tiler.away.contains($0.key) }
            .sorted { $0.value.minX < $1.value.minX }.map(\.key)
        let right = try #require(tiler.placed[order[1]])
        _ = AXWindows.place(windows[0], at: right)
        try step("swapped")
        // macOS focuses A, now on the right, as a click or the tiling keys do.
        listing.front = windows[0]
        try step("A focused")
        let left = try windows.prefix(2).map { try #require(AXWindows.frame(of: $0)) }
        listing.shown = [pids[2]]
        listing.front = windows[2]
        try step("desktop 3")
        let full = try #require(AXWindows.frame(of: windows[2]))
        #expect(abs(full.width - screen.width) < 2 && abs(full.minX - screen.minX) < 2, "C still fills: \(full)")
        listing.shown = [pids[0], pids[1]]
        listing.front = windows[0]
        try step("desktop 2 again")
        let back = try windows.prefix(2).map { try #require(AXWindows.frame(of: $0)) }
        #expect(back == left, "as it was left: \(back) not \(left)")
        listing.shown = [pids[2]]
        listing.front = windows[2]
        try step("desktop 3 again")
        let again = try #require(AXWindows.frame(of: windows[2]))
        #expect(abs(again.width - screen.width) < 2, "C still fills: \(again)")
    }

    /// A tiler on `screen` listing what `listing` shows, macOS's focus
    /// being `listing.front`.
    private static func followingTiler(_ pids: [pid_t], _ listing: Listing, _ screen: CGRect) throws -> Tiler {
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: {
            RealWindows.candidates(pids: pids.filter(listing.shown.contains), within: .infinite)
        }, focused: { listing.front }, animate: false, budget: 1)
        #expect(throws: Never.self) { try tiler.start(displays: [screen]).get() }
        try drain(tiler)
        return tiler
    }
}
