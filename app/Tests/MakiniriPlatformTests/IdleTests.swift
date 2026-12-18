// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What Makiniri costs while it tiles and nothing happens (plan P1.13,
// scorecard Performance): the processor time and memory of `Makiniri
// --tile` over an idle stretch, read with `ps` from outside. The budget
// is generous on purpose: the gate runs instrumented debug builds, and
// the figure printed is the evidence the plan records. Fixture windows
// only.

import AppKit
import FixtureKit
import Testing

/// One `ps` reading of a process: processor seconds used so far, and
/// resident memory in kilobytes.
struct Usage: Equatable {
    let seconds: Double
    let kilobytes: Int

    /// `ps -o time=,rss=` output: `[[hh:]mm:]ss.cc  rss`.
    static func parse(_ line: String) -> Usage? {
        let fields = line.split(separator: " ", omittingEmptySubsequences: true)
        guard fields.count == 2, let kilobytes = Int(fields[1]) else { return nil }
        let parts = fields[0].split(separator: ":").map { Double($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        return Usage(seconds: parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }, kilobytes: kilobytes)
    }

    static func of(_ pid: pid_t) -> Usage? {
        parse(Child.run("/bin/ps", ["-o", "time=,rss=", "-p", String(pid)]).stdout
            .trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

@Suite struct UsageTests {
    @Test func psReadingsAreParsed() {
        #expect(Usage.parse("0:01.50  20480") == Usage(seconds: 1.5, kilobytes: 20480))
        #expect(Usage.parse("1:02:03.25 7") == Usage(seconds: 3723.25, kilobytes: 7))
        #expect(Usage.parse("0:01.50") == nil)
        #expect(Usage.parse("a:b 1") == nil)
        #expect(Usage.parse("0:01 x") == nil)
    }
}

extension WindowTests {
    /// Processor share while idle, as a fraction of one core.
    static let idleBudget = 0.02
    static let memoryBudget = 200 * 1024

    @Test func tilingIdleCostsAlmostNothing() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { name in
            try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
        }
        let running = Process()
        running.executableURL = URL(fileURLWithPath: Binaries.path("Makiniri"))
        running.arguments = ["--tile"] + pids.flatMap { ["--pid", String($0)] }
        running.environment = Scratch.environment.merging(["MAKINIRI_STRIP": Binaries.strip]) { $1 }
        let out = Pipe()
        running.standardOutput = out
        try running.run()
        defer {
            kill(running.processIdentifier, SIGINT)
            _ = running.end()
        }
        var log = ""
        try wait("the tiler is ready") {
            log += Child.text(out.fileHandleForReading.availableData)
            return log.contains("Makiniri: tiling 2 windows")
        }
        usleep(1_500_000) // the glide ends and the layout settles
        let start = try #require(Usage.of(running.processIdentifier))
        let began = Date()
        usleep(6_000_000)
        let end = try #require(Usage.of(running.processIdentifier))
        let share = (end.seconds - start.seconds) / Date().timeIntervalSince(began)
        let percent = String(format: "%.1f", share * 100)
        print("Makiniri idle while tiling 2 windows: \(percent)% of a core, \(end.kilobytes / 1024) MB resident")
        #expect(share < Self.idleBudget, "idle processor share \(share)")
        #expect(end.kilobytes < Self.memoryBudget, "resident \(end.kilobytes) KB")
    }
}
