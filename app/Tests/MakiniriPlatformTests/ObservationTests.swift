// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Observation (plan P1.11): a listing that misses a window is a hint, not
// evidence. A window is let go only when it is seen gone (its element is
// dead, or it can be read and is no longer tileable), or after it has
// been missing from several listings in a row. Fixture windows only.

import AppKit
import FixtureKit
@testable import Tiling
import Testing

extension WindowTests {
    private func pid(_ name: FixtureName) throws -> pid_t {
        try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
    }

    @Test func oneMissedListingDoesNotDropAWindow() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [pid(.a), pid(.b)]
        var hide: pid_t?
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: {
            RealWindows.candidates(pids: pids, within: .infinite).filter { $0.pid != hide }
        }, focused: { nil })
        defer { _ = tiler.restoreAll() }
        #expect(throws: Never.self) { try tiler.start(viewport: CGRect(x: 0, y: 30, width: 1200, height: 800)).get() }
        let before = tiler.tiled
        let originals = before.mapValues(\.original)
        // A Space change or a slow app: B is missing from one listing.
        hide = pids[1]
        #expect(throws: Never.self) { try tiler.refresh().get() }
        hide = nil
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.keys.sorted() == before.keys.sorted(), "same windows, same ids")
        #expect(tiler.tiled.mapValues(\.original) == originals, "where each goes back is kept")
        // Missing from listing after listing while its app still has it,
        // as on another Desktop: set aside, still held, never let go.
        hide = pids[1]
        for _ in 0..<Tiler.patience {
            #expect(throws: Never.self) { try tiler.refresh().get() }
        }
        #expect(tiler.tiled.count == 2 && tiler.away.count == 1)
    }

    @Test func aWindowSeenGoneIsLetGoAtOnce() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let pid = try pid(.d)
        #expect(Fixtures.request("window", .d) == "2")
        try wait("D's second window", seconds: 5) { AXWindows.windows(of: pid).count == 2 }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: [pid], within: .infinite) },
                          focused: { nil })
        defer { _ = tiler.restoreAll() }
        #expect(throws: Never.self) { try tiler.start(viewport: CGRect(x: 0, y: 30, width: 1200, height: 800)).get() }
        #expect(tiler.tiled.count == 2)
        #expect(tiler.tiled.values.allSatisfy { !Tiler.gone($0.element, pid: $0.pid) })
        // An app too busy to answer says nothing either way: not gone.
        #expect(Fixtures.request("stall 1500", .d) == "stalling 1500")
        #expect(tiler.tiled.values.allSatisfy { !Tiler.gone($0.element, pid: $0.pid) })
        let window = try #require(tiler.tiled.values.first)
        // Its traits read while it stalls are no evidence, though they
        // say "not tileable": the stall can start after the role is read.
        let unanswered = RealWindows.traits(of: window.element)
        #expect(!unanswered.answered && !unanswered.tileable)
        try wait("D answers again", seconds: 5) { Fixtures.request("ping", .d) != nil }
        #expect(Fixtures.request("close", .d) == "1")
        try wait("the window closes", seconds: 5) { AXWindows.windows(of: pid).count == 1 }
        let left = AXWindows.windows(of: pid)
        let closed = try #require(tiler.tiled.values.first { window in !left.contains { CFEqual($0, window.element) } })
        #expect(Tiler.gone(closed.element, pid: pid))
        #expect(Tiler.gone(closed.element, pid: -1), "an app that has quit")
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.count == 1, "a closed window goes with one listing")
    }
}
