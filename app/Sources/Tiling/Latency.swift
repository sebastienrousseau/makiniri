// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The statistics of the interaction latency study (plan P0.2).

import Foundation

enum LatencyOutcome: Equatable {
    /// The app reported the frame asked for.
    case success
    /// Accessibility refused the write.
    case refused
    /// Taken, but the app never reported the frame in time.
    case timeout
}

/// One attempt, timed in nanoseconds from the intent on one monotonic
/// clock: when the Accessibility call returned, and when the app first
/// reported the frame asked for (successes only).
struct LatencySample: Equatable {
    let outcome: LatencyOutcome
    let returned: UInt64
    let matched: UInt64?
}

enum Latency {
    /// The nearest rank (from 1) of `percentile` among `count` values, in
    /// integers: ceil(0.99 * 200) in floating point is 199, not 198 (F28).
    static func rank(_ percentile: Int, of count: Int) -> Int {
        max(1, (percentile * count + 99) / 100)
    }

    static func percentile(_ percentile: Int, of sorted: [UInt64]) -> UInt64? {
        sorted.isEmpty ? nil : sorted[rank(percentile, of: sorted.count) - 1]
    }

    /// One line for a mode: the outcomes counted, then the successes'
    /// latency to the app's report, in microseconds; latency is never
    /// mixed with the success rate.
    static func summary(_ mode: String, _ samples: [LatencySample]) -> String {
        let count = { (outcome: LatencyOutcome) in samples.filter { $0.outcome == outcome }.count }
        let times = samples.compactMap(\.matched).sorted()
        let shown = { (value: UInt64?) in value.map { "\($0 / 1_000)us" } ?? "-" }
        let spread = [50, 95, 99].map { "p\($0) \(shown(percentile($0, of: times)))" }.joined(separator: " ")
        return "\(mode) attempts \(samples.count) success \(count(.success)) refused \(count(.refused)) "
            + "timeout \(count(.timeout)) \(spread) worst \(shown(times.last))"
    }

    /// One summary per app for the writes timed while tiling, by app name
    /// (a bundle ID, never a window title), in name order; `kind` says
    /// which writes ("writes" for whole frames, "moves" for moves alone).
    static func report(_ timings: [pid_t: [LatencySample]], kind: String = "writes",
                       name: (pid_t) -> String) -> [String] {
        let byApp = timings.reduce(into: [String: [LatencySample]]()) { $0[name($1.key), default: []] += $1.value }
        return byApp.keys.sorted().compactMap { app in byApp[app].map { summary("\(app) \(kind)", $0) } }
    }
}
