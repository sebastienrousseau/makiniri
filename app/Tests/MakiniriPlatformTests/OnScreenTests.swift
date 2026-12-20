// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// When a moved window shows at its frame (plan P0.2): timed per app from
// the layout's decision to the window server drawing it there, with
// timeouts and superseded waits kept apart from the times.

import AppKit
import FixtureKit
import Synchronization
import Testing
@testable import Tiling

@Suite struct OnScreenTests {
    private let left = CGRect(x: 0, y: 0, width: 400, height: 300)
    private let right = CGRect(x: 400, y: 0, width: 400, height: 300)

    @Test func aFrameShowsWithinAPoint() {
        #expect(OnScreen.settled([left], among: [left.offsetBy(dx: 1, dy: -1)]))
        #expect(!OnScreen.settled([left], among: [left.offsetBy(dx: 2, dy: 0)]))
        #expect(!OnScreen.settled([left], among: [CGRect(x: 0, y: 0, width: 398, height: 300)]))
        #expect(!OnScreen.settled([left, right], among: [left]), "every frame of the app, not one")
        #expect(OnScreen.settled([], among: []))
    }

    /// Timed from the decision once every frame of the app shows; a wait
    /// past the bound is a timeout with no time; a newer layout ends the
    /// older wait uncounted, and says so.
    @Test func eachAppIsTimedUntilAllItsFramesShow() {
        let shown = Mutex<[OnScreen.Target]>([])
        let probe = OnScreen(listing: { shown.withLock { $0 } }, within: 0.5)
        probe.expect([.init(pid: 1, rect: left), .init(pid: 1, rect: right), .init(pid: 2, rect: left)], since: 0)
        shown.withLock { $0 = [.init(pid: 1, rect: left), .init(pid: 2, rect: right)] }
        #expect(probe.poll(now: 1_000_000), "both apps still wait: 1 shows one frame of two, 2 the wrong one")
        shown.withLock { $0.append(.init(pid: 1, rect: right)) }
        #expect(probe.poll(now: 3_000_000))
        #expect(probe.samples[1] == [LatencySample(outcome: .success, returned: 3_000_000, matched: 3_000_000)])
        #expect(!probe.poll(now: 600_000_000), "2 gave up on")
        #expect(probe.samples[2] == [LatencySample(outcome: .timeout, returned: 600_000_000, matched: nil)])

        probe.expect([.init(pid: 3, rect: left)], since: 0)
        probe.expect([.init(pid: 3, rect: right)], since: 10)
        #expect(probe.superseded == [3: 1] && probe.samples[3] == nil)
        probe.expect([])
        #expect(probe.superseded == [3: 1], "no targets, nothing to wait for")
        probe.expect([], moving: [3])
        #expect(probe.superseded == [3: 2], "a window moved past an edge still ends its app's wait")
        #expect(!probe.poll(now: 2_000_000_000) && probe.samples[3] == nil, "so it never times out")
        #expect(probe.supersededLines(name: { "app\($0)" }) == ["app3 shown superseded 2"])
    }

    /// Only ordinary windows with an owner and bounds; no list, no windows.
    @Test func theWindowServerListIsReadForOrdinaryWindowsOnly() {
        let bounds = CGRect(x: 10, y: 20, width: 300, height: 200).dictionaryRepresentation
        let list: [[String: Any]] = [
            [kCGWindowLayer as String: 0, kCGWindowOwnerPID as String: pid_t(7), kCGWindowBounds as String: bounds],
            [kCGWindowLayer as String: 25, kCGWindowOwnerPID as String: pid_t(8), kCGWindowBounds as String: bounds],
            [kCGWindowLayer as String: 0, kCGWindowOwnerPID as String: pid_t(9)],
        ]
        #expect(OnScreen.targets(in: list as CFArray)
                == [.init(pid: 7, rect: CGRect(x: 10, y: 20, width: 300, height: 200))])
        #expect(OnScreen.targets(in: nil).isEmpty)
    }

    /// The probe looks on its own queue until nothing is left to wait for.
    @Test func itLooksOffTheMainThreadUntilShown() throws {
        let calls = Mutex(0)
        let probe = OnScreen(listing: {
            calls.withLock { $0 += 1 }
            return [.init(pid: 9, rect: CGRect(x: 0, y: 0, width: 10, height: 10))]
        }, every: .milliseconds(1))
        probe.expect([.init(pid: 9, rect: CGRect(x: 0, y: 0, width: 10, height: 10))])
        try wait("shown", seconds: 5) { probe.samples[9]?.count == 1 }
        #expect(probe.samples[9]?.first?.outcome == .success)
        let looked = calls.withLock { $0 }
        usleep(20_000)
        #expect(calls.withLock { $0 } == looked, "stops looking once shown")
    }

    @Test func onlyMovedFramesWhollyOnADisplayAreWaitedFor() {
        let display = CGRect(x: 0, y: 0, width: 800, height: 600)
        let placed = [1: left, 2: right, 3: CGRect(x: 700, y: 0, width: 400, height: 300), 4: left]
        let moved = OnScreen.moved(placed, from: [2: right], pids: [1: 11, 2: 12, 3: 13], within: [display])
        #expect(moved.targets == [.init(pid: 11, rect: left)],
                "2 did not move, 3 runs past the edge, 4 has no app")
        #expect(moved.apps == [11, 13], "3 is not waited for, but its app moved")
    }
}

extension WindowTests {
    /// With `--latency` the controller times each fixture app's windows
    /// until the window server shows them where the layout put them.
    @Test func theControllerTimesWindowsUntilTheyShow() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        var options = TileOptions(pids: pids, state: Scratch.state())
        options.latency = true
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        let probe = OnScreen()
        controller.onScreen = probe
        #expect(controller.start(trusted: true) == nil)
        defer { controller.stop() }
        try drain(controller.session?.tiler)
        // Tiling's own first layouts may cut each other's waits short:
        // what counts is that the swap below is timed for both apps.
        let shown = { (pid: pid_t) in (probe.samples[pid] ?? []).filter { $0.outcome == .success }.count }
        let before = pids.map(shown)
        #expect(throws: Never.self) { try controller.session?.tiler.perform("move-left").get() }
        try drain(controller.session?.tiler)
        try pump("both apps shown after the swap", seconds: 5) {
            zip(pids, before).allSatisfy { shown($0) > $1 }
        }
    }
}
