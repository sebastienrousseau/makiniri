// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The soak (scorecard Verification): hours of seeded random actions on
// fixture windows, each followed by the release-stopping checks of
// section 10, counted, with a 95% upper bound on the rate per action.
// It takes the keyboard from whatever is in front, so it runs only when
// asked for, through `make soak` (MAKINIRI_SOAK_SECONDS), on a Mac
// nobody is using; never in the gate (F43). Fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Foundation
import Testing
@testable import Tiling

/// What a soak counted.
struct SoakCounts {
    var actions = 0
    var wrongRecipient = 0
    var exposed = 0
    var unreachable = 0
    var frameLoops = 0

    var failures: Int { wrongRecipient + exposed + unreachable + frameLoops }

    /// The 95% upper bound on the failure rate per action: the rule of
    /// three when nothing failed, otherwise the observed rate (a failure
    /// stops the release whatever its rate).
    var bound: Double {
        guard actions > 0 else { return 1 }
        return failures == 0 ? 3 / Double(actions) : Double(failures) / Double(actions)
    }

    var line: String {
        "soak actions \(actions) wrong-recipient \(wrongRecipient) exposed \(exposed) "
            + "unreachable \(unreachable) frame-loops \(frameLoops) "
            + String(format: "bound %.2e per action", bound)
    }
}

@Suite struct SoakCountsTests {
    @Test func aCleanRunIsBoundedByTheRuleOfThree() {
        var counts = SoakCounts()
        #expect(counts.bound == 1)
        counts.actions = 3_000
        #expect(counts.bound == 0.001)
        counts.exposed = 3
        #expect(counts.failures == 3 && counts.bound == 0.001)
        #expect(counts.line == "soak actions 3000 wrong-recipient 0 exposed 3 unreachable 0 frame-loops 0 "
            + "bound 1.00e-03 per action")
    }
}

extension WindowTests {
    nonisolated static let soakSeconds = ProcessInfo.processInfo.environment["MAKINIRI_SOAK_SECONDS"]
        .flatMap(Double.init)
    static let soakActions = [
        "focus-left", "focus-right", "move-left", "move-right", "cycle-width", "toggle-full-width",
        "workspace-down", "workspace-up", "move-to-workspace-down", "move-to-workspace-up",
        "consume-or-expel-left", "consume-or-expel-right", "toggle-tabbed", "center-column",
        "focus-first", "focus-last", "cycle-height", "undo"
    ]

    @Test(.enabled(if: soakSeconds != nil, "a long run, only through make soak"))
    func soak() throws {
        let names = [FixtureName.a, .b, .c]
        let pids = try names.map { try Fixtures.launchBundled($0) }
        defer { names.forEach(Fixtures.stop) }
        let options = TileOptions(pids: pids, state: Scratch.state())
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        #expect(controller.start(trusted: true) == nil)
        let tiler = try #require(controller.session?.tiler)
        var generator = SeededGenerator(state: UInt64(Date().timeIntervalSince1970))
        var counts = SoakCounts()
        let deadline = Date().addingTimeInterval(Self.soakSeconds ?? 0)
        var reported = Date()
        while Date() < deadline {
            try Self.soakStep(names, tiler: tiler, generator: &generator, counts: &counts)
            if Date().timeIntervalSince(reported) > 60 {
                print(counts.line)
                reported = Date()
            }
        }
        controller.stop()
        // Every window is back where a person can reach it.
        for pid in pids {
            for window in AXWindows.windows(of: pid) where !Self.reachable(AXWindows.frame(of: window)) {
                counts.unreachable += 1
            }
        }
        print(counts.line)
        #expect(counts.failures == 0, "\(counts.line)")
    }

    /// One action, or one window opened or closed, then the checks.
    static func soakStep(_ names: [FixtureName], tiler: Tiler, generator: inout SeededGenerator,
                         counts: inout SoakCounts) throws {
        let roll = Int.random(in: 0..<20, using: &generator)
        if roll == 0, let name = names.randomElement(using: &generator) {
            _ = Fixtures.request(Bool.random(using: &generator) ? "window" : "close", name)
            RunLoop.main.run(until: Date().addingTimeInterval(1)) // notifications and refresh run
        } else {
            _ = tiler.perform(soakActions.randomElement(using: &generator) ?? "focus-left")
        }
        counts.actions += 1
        try? pump("the glide ends", seconds: 2) { tiler.motion?.isRunning != true }
        if let focus = tiler.focus.flatMap({ tiler.tiled[$0] }), !holdsKeyboard(names, focus) {
            counts.wrongRecipient += 1
        }
        for id in tiler.parked {
            let frame = tiler.tiled[id].flatMap { AXWindows.frame(of: $0.element) } ?? .null
            let shown = screens.map { frame.intersection($0) }.filter { !$0.isNull }
            if !shown.allSatisfy({ $0.width <= 1 && $0.height <= keptHeight }) { counts.exposed += 1 }
        }
        if counts.actions.isMultiple(of: 50) {
            // A layout settles in one burst; a loop keeps writing. After a
            // second to settle, writes in two of the next three seconds are
            // a loop.
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            let busy = (0..<3).filter { _ in
                let before = AXWindows.writes.values.reduce(0, +)
                RunLoop.main.run(until: Date().addingTimeInterval(1))
                return AXWindows.writes.values.reduce(0, +) > before
            }
            if busy.count >= 2 { counts.frameLoops += 1 }
        }
    }

    /// Whether the focused window holds the keyboard within two seconds.
    static func holdsKeyboard(_ names: [FixtureName], _ focus: Tiler.Tiled) -> Bool {
        (try? pump("keys go to the focused window", seconds: 2) {
            let holders = Self.holders(names)
            return holders.count == 1 && AXWindows.frame(of: focus.element).map(keyReply) == holders.first?.reply
        }) != nil
    }

    /// At least a 40-point square of the window is on some display.
    static func reachable(_ frame: CGRect?) -> Bool {
        guard let frame else { return true } // gone: nothing to reach
        return screens.contains { let shown = frame.intersection($0); return shown.width >= 40 && shown.height >= 40 }
    }
}
