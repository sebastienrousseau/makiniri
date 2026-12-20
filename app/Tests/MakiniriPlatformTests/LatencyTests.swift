// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Interaction latency (plan P0.2, scorecard Performance): from asking
// for a move or resize to the app itself reporting the new frame, on
// one monotonic clock, with refusals and timeouts kept apart from the
// successes' latency. Fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

@Suite struct LatencyStatisticsTests {
    @Test func percentilesAreNearestRank() {
        #expect(Latency.rank(99, of: 200) == 198, "F28: p99 of 200 is sample 198")
        #expect(Latency.rank(50, of: 200) == 100 && Latency.rank(95, of: 200) == 190)
        #expect(Latency.rank(99, of: 1) == 1 && Latency.rank(50, of: 3) == 2)
        let sorted: [UInt64] = Array(1...200)
        #expect(Latency.percentile(99, of: sorted) == 198)
        #expect(Latency.percentile(50, of: []) == nil)
    }

    @Test func aSummaryCountsOutcomesAndTimesOnlySuccesses() {
        let samples = (1...100).map { LatencySample(outcome: .success, returned: 1_000, matched: UInt64($0) * 1_000) }
            + [LatencySample(outcome: .refused, returned: 500, matched: nil),
               LatencySample(outcome: .timeout, returned: 700, matched: nil)]
        #expect(Latency.summary("move", samples)
            == "move attempts 102 success 100 refused 1 timeout 1 p50 50us p95 95us p99 99us worst 100us")
        #expect(Latency.summary("none", [])
            == "none attempts 0 success 0 refused 0 timeout 0 p50 - p95 - p99 - worst -")
    }
}

/// splitmix64: a fixed, reproducible order of modes.
extension LatencyStatisticsTests {
    /// The real-app report: an app's processes count together, by name,
    /// in name order (`--tile --latency`).
    @Test func theWriteReportIsOneLinePerApp() {
        let taken = LatencySample(outcome: .success, returned: 2_000_000, matched: 2_000_000)
        let refused = LatencySample(outcome: .refused, returned: 300_000, matched: nil)
        let names: [pid_t: String] = [1: "com.example.b", 2: "com.example.a", 3: "com.example.b"]
        let lines = Latency.report([1: [taken], 2: [refused], 3: [taken, taken]]) { names[$0] ?? "-" }
        #expect(lines == [
            "com.example.a writes attempts 1 success 0 refused 1 timeout 0 p50 - p95 - p99 - worst -",
            "com.example.b writes attempts 3 success 3 refused 0 timeout 0 "
                + "p50 2000us p95 2000us p99 2000us worst 2000us"
        ])
        #expect(Latency.report([:]) { _ in "-" }.isEmpty)
        #expect(Latency.report([2: [taken]], kind: "moves") { names[$0] ?? "-" } == [
            "com.example.a moves attempts 1 success 1 refused 0 timeout 0 "
                + "p50 2000us p95 2000us p99 2000us worst 2000us"
        ])
    }

    @Test func timedWritesAreKeptUpToTheCap() {
        let sample = LatencySample(outcome: .success, returned: 1, matched: 1)
        let pid: pid_t = -7 // no process: only this test notes for it
        for _ in 0...AXWindows.maxTimings { AXWindows.note(sample, pid) }
        #expect(AXWindows.timings[pid]?.count == AXWindows.maxTimings)
        AXWindows.note(sample, pid, moved: true)
        #expect(AXWindows.moveTimings[pid]?.count == 1, "moves are kept apart")
        #expect(AXWindows.timings[pid]?.count == AXWindows.maxTimings)
    }

    /// A window whose size stays is only moved: never sent a resize.
    @Test func aWindowKeepingItsSizeIsOnlyMoved() {
        let last = CGRect(x: 0, y: 40, width: 600, height: 800)
        let scrolled = CGRect(x: -300, y: 40, width: 600, height: 800)
        let wider = CGRect(x: -300, y: 40, width: 900, height: 800)
        #expect(Tiler.work(to: scrolled, from: last) == .move(scrolled.origin))
        #expect(Tiler.work(to: wider, from: last) == .place(wider), "a new size is a whole frame")
        #expect(Tiler.work(to: scrolled, from: nil) == .place(scrolled), "parked or unknown: a whole frame")
    }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// One fixture window, timed from intent to the app's own report.
@MainActor struct LatencyProbe {
    let name: FixtureName
    let window: AXUIElement
    /// The longest wait for the app's report before a timeout.
    static let patience: UInt64 = 1_000_000_000

    static var now: UInt64 { DispatchTime.now().uptimeNanoseconds }

    /// The fixture's `frame` reply for `rect` (Accessibility coordinates).
    static func reply(_ rect: CGRect) -> String {
        let top = NSScreen.screens.first?.frame.height ?? 0
        return "\(Int(rect.minX)) \(Int(top - rect.maxY)) \(Int(rect.width)) \(Int(rect.height))"
    }

    /// Run `writes`, then read the app until it reports `target`.
    func time(to target: CGRect, _ writes: () -> [AXError]) -> LatencySample {
        let start = Self.now
        let errors = writes()
        let returned = Self.now - start
        guard errors.allSatisfy({ $0 == .success }) else {
            return LatencySample(outcome: .refused, returned: returned, matched: nil)
        }
        let expected = Self.reply(target)
        while Self.now - start < Self.patience {
            if Fixtures.request("frame", name) == expected {
                return LatencySample(outcome: .success, returned: returned, matched: Self.now - start)
            }
        }
        return LatencySample(outcome: .timeout, returned: returned, matched: nil)
    }

    /// The next target for `mode` from `current`, between two places and
    /// two sizes, so every window returns to where it started.
    static func target(_ mode: String, from current: CGRect) -> CGRect {
        let origins = [CGPoint(x: 100, y: 120), CGPoint(x: 160, y: 170)]
        let sizes = [CGSize(width: 500, height: 400), CGSize(width: 560, height: 440)]
        let origin = mode == "resize" ? current.origin : origins.first { $0 != current.origin } ?? origins[0]
        let size = mode == "move" ? current.size : sizes.first { $0 != current.size } ?? sizes[0]
        return CGRect(origin: origin, size: size)
    }

    func writes(_ mode: String, _ target: CGRect) -> [AXError] {
        switch mode {
        case "move": [AXWindows.move(window, to: target.origin)]
        case "resize": [AXWindows.resize(window, to: target.size)]
        case "move-resize": [AXWindows.move(window, to: target.origin), AXWindows.resize(window, to: target.size)]
        default: [AXWindows.resize(window, to: target.size), AXWindows.move(window, to: target.origin)]
        }
    }
}

extension WindowTests {
    /// p95 from intent to the app's report, per mode, for a responsive
    /// app in the instrumented debug build the gate runs: about eighteen
    /// times this Mac's worst p95 (0.55 ms, 2026-12-18), as CI's runners
    /// have measured up to 3.6 times slower.
    static let latencyBudget: UInt64 = 10_000_000

    /// The machines the budget is a claim about (D24): this Mac, a
    /// MacBook Neo (2026-12-18). Elsewhere, a shared CI runner above all
    /// (a virtual machine with no real display, which measured a whole
    /// action at 14.0 ms p95), the tests still run every attempt, count
    /// every outcome and print the figures, but the budget is not held.
    static let qualifiedHardware: Set<String> = ["Mac17,5"]

    /// Whether this machine is one the budget is held on.
    static var budgetHolds: Bool {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &model, &size, nil, 0)
        let name = String(bytes: model.prefix { $0 != 0 }.map(UInt8.init), encoding: .utf8) ?? ""
        return qualifiedHardware.contains(name)
    }

    /// Whether `times` meet the budget, where it is held.
    static func withinBudget(_ times: [UInt64]) -> Bool {
        !budgetHolds || (Latency.percentile(95, of: times) ?? .max) <= latencyBudget
    }

    @Test func movesAndResizesReachTheAppWithinBudget() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let pid = try #require(Fixtures.request("pid", .d).flatMap { pid_t($0) })
        let probe = LatencyProbe(name: .d, window: try #require(AXWindows.windows(of: pid).first))
        var current = CGRect(x: 100, y: 120, width: 500, height: 400)
        #expect(probe.time(to: current) { probe.writes("move-resize", current) }.outcome == .success)
        let modes = ["move", "resize", "move-resize", "resize-move"]
        var samples: [String: [LatencySample]] = [:]
        var generator = SeededGenerator(state: 0x6D61_6B69_6E69_7269)
        for _ in 0..<5 {
            for mode in modes.shuffled(using: &generator) {
                for _ in 0..<80 {
                    let target = LatencyProbe.target(mode, from: current)
                    samples[mode, default: []].append(probe.time(to: target) { probe.writes(mode, target) })
                    current = target
                }
            }
        }
        // A refusing app: every attempt is a refusal, none a latency.
        #expect(Fixtures.request("reject on", .d) == "reject on")
        samples["refusing"] = (0..<20).map { _ in
            probe.time(to: LatencyProbe.target("move", from: current)) {
                probe.writes("move", LatencyProbe.target("move", from: current))
            }
        }
        #expect(Fixtures.request("reject off", .d) == "reject off")
        for mode in modes + ["refusing"] {
            let all = samples[mode] ?? []
            print("latency \(Latency.summary(mode, all))")
            let times = all.compactMap(\.matched).sorted()
            if mode == "refusing" {
                #expect(all.allSatisfy { $0.outcome == .refused }, "a refusal is never timed")
            } else {
                #expect(times.count == all.count && all.count == 400, "\(mode): every attempt reached the app")
                #expect(Self.withinBudget(times), "\(mode) p95")
            }
        }
    }
}

extension WindowTests {
    /// A whole Makiniri action, a key's command through the engine to the
    /// focused app reporting its new frame (no glide: immediate placement
    /// is the baseline motion is measured against).
    @Test func aTilingActionReachesTheAppWithinBudget() throws {
        let names = [FixtureName.a, .d]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil })
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        let focused = try #require(tiler.focus.flatMap { tiler.tiled[$0]?.pid })
        let name = try #require(zip(names, pids).first { $0.1 == focused }?.0)
        let samples = (0..<200).map { _ in
            let start = LatencyProbe.now
            let done = tiler.perform("toggle-full-width")
            let returned = LatencyProbe.now - start
            guard case .success = done, let target = tiler.layout.focusedFrame else {
                return LatencySample(outcome: .refused, returned: returned, matched: nil)
            }
            let expected = LatencyProbe.reply(target)
            while LatencyProbe.now - start < LatencyProbe.patience {
                if Fixtures.request("frame", name) == expected {
                    return LatencySample(outcome: .success, returned: returned, matched: LatencyProbe.now - start)
                }
            }
            return LatencySample(outcome: .timeout, returned: returned, matched: nil)
        }
        print("latency \(Latency.summary("tile", samples))")
        let times = samples.compactMap(\.matched).sorted()
        #expect(times.count == samples.count, "every action reached the app")
        #expect(Self.withinBudget(times), "tile p95")
    }
}
