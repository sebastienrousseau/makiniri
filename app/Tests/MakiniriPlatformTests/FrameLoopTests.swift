// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The release-stopping condition "uncontrolled frame loop" (plan section
// 10): a window that will not take the frame Makiniri gives it, because
// it refuses writes or holds a width limit, is written a few times and
// then left alone, never once per refresh. Fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Foundation
import Testing
@testable import Tiling

extension WindowTests {
    @Test func everyWriteIsCountedTakenOrRefused() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let pid = try #require(Fixtures.request("pid", .d).flatMap { pid_t($0) })
        let window = try #require(AXWindows.windows(of: pid).first)
        let before = AXWindows.writes[pid, default: 0]
        AXWindows.place(window, at: CGRect(x: 300, y: 200, width: 400, height: 300))
        #expect(AXWindows.writes[pid] == before + 2, "a move and a resize")
        #expect(Fixtures.request("reject on", .d) == "reject on")
        AXWindows.move(window, to: CGPoint(x: 340, y: 220))
        #expect(AXWindows.writes[pid] == before + 3, "a refused write counts too")
    }

    /// Swapping two columns moves both windows and resizes neither: each
    /// app is sent one move, not a move and a resize (a resize can cost
    /// an app a whole relayout; kitty took up to 58 ms, 2026-12-20).
    @Test func windowsKeepingTheirSizeAreSentOnlyAMove() throws {
        let names: [FixtureName] = [.a, .d]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          animate: false, budget: 1)
        defer { _ = tiler.restoreAll() }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(displays: [screen]).get() }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
        let before = pids.map { AXWindows.writes[$0, default: 0] }
        #expect(throws: Never.self) { try tiler.perform("move-left").get() }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
        #expect(pids.map { AXWindows.writes[$0, default: 0] } == before.map { $0 + 1 }, "one move each")
    }

    @Test func aWindowRefusingItsFrameIsNotWrittenOnEveryRefresh() throws {
        try loopCheck { tiler in
            #expect(Fixtures.request("reject on", .d) == "reject on")
            // D's column swaps places with A's: A moves, D refuses.
            #expect(throws: Never.self) { try tiler.perform("move-left").get() }
        }
    }

    @Test func aWindowHoldingAWidthLimitIsNotWrittenOnEveryRefresh() throws {
        let limit = { #expect(Fixtures.request("maxwidth 300", .d) == "maxwidth 300") }
        try loopCheck(before: limit) { tiler in
            #expect(throws: Never.self) { try tiler.perform("cycle-width").get() }
        }
    }

    /// Tile fixtures A and D, D last and so focused, run `act`, let the
    /// tiler settle for a few refreshes, then count D's writes over
    /// twenty more: a tiler that fights the window writes on each one.
    private func loopCheck(before: () -> Void = {}, _ act: (Tiler) throws -> Void) throws {
        let names: [FixtureName] = [.a, .d]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        before()
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          animate: false, budget: 1)
        defer { _ = tiler.restoreAll() }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(displays: [screen]).get() }
        try act(tiler)
        try refresh(tiler, times: 3)
        let settled = AXWindows.writes[pids[1], default: 0]
        try refresh(tiler, times: 20)
        #expect(AXWindows.writes[pids[1], default: 0] == settled, "D written again after the layout settled")
    }

    private func refresh(_ tiler: Tiler, times: Int) throws {
        for _ in 0..<times {
            #expect(throws: Never.self) { try tiler.refresh().get() }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
    }
}
