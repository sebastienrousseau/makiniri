// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The bounded AX executor (plan P1.4, F30): writes run off the main
// thread, one at a time per app, apps taking turns, with room kept for
// focus and recovery. The writes here are stand-ins held by gates, so
// the order is the executor's, not the scheduler's; no window moves.

import ApplicationServices
import Dispatch
import Foundation
import Synchronization
import Testing
@testable import Tiling

/// Stand-in writes: each app's write waits at its gate if it has one,
/// and every start and end is logged.
final class StandIn: Sendable {
    let log = Mutex<[String]>([])
    let gates = Mutex<[pid_t: DispatchSemaphore]>([:])
    let running = Mutex<[pid_t: Int]>([:])
    let most = Mutex(0)

    func hold(_ pid: pid_t) -> DispatchSemaphore {
        let gate = DispatchSemaphore(value: 0)
        gates.withLock { $0[pid] = gate }
        return gate
    }

    func perform(_ job: AXJob) -> WriteResult {
        let now = running.withLock { $0[job.pid, default: 0] += 1; return $0[job.pid, default: 0] }
        most.withLock { $0 = max($0, now) }
        log.withLock { $0.append("start \(job.pid) \(job.work)") }
        gates.withLock { $0[job.pid] }?.wait()
        running.withLock { $0[job.pid, default: 0] -= 1 }
        return .done
    }

    var entries: [String] { log.withLock { $0 } }
}

@MainActor struct AXExecutorTests {
    static func job(_ pid: pid_t, _ work: AXWork, _ lane: AXLane = .layout, element: AXUIElement? = nil) -> AXJob {
        AXJob(pid: pid, element: element ?? AXUIElementCreateApplication(pid), work: work, lane: lane)
    }

    static let here = AXWork.move(CGPoint(x: 1, y: 2))

    @Test func aStalledAppHoldsOnlyItsOwnWritesAndNeverTheCaller() throws {
        let stand = StandIn()
        var done: [pid_t] = []
        let executor = AXExecutor(capacity: 4, reserved: 1, perform: stand.perform) { done.append($0.job.pid) }
        let gate = stand.hold(1)
        let started = DispatchTime.now().uptimeNanoseconds
        executor.submit(Self.job(1, Self.here, element: Self.windows[0]))
        executor.submit(Self.job(1, Self.here, element: Self.windows[1]))
        executor.submit(Self.job(2, Self.here))
        #expect(DispatchTime.now().uptimeNanoseconds - started < 50_000_000, "submitting never waits for a write")
        try pump("app 2's write", seconds: 5) { done == [2] }
        #expect(!executor.isIdle)
        #expect(stand.entries.filter { $0.hasPrefix("start 1") }.count == 1, "a free slot, but app 1 is busy")
        stand.gates.withLock { $0[1] = nil }
        gate.signal()
        try pump("app 1's writes", seconds: 5) { done == [2, 1, 1] && executor.isIdle }
        #expect(stand.most.withLock { $0 } == 1)
    }

    /// A glide or a recovery that writes a window itself drops its queued
    /// frame writes, and teardown drops them all; a raise queued for the
    /// window is kept, as nothing else would raise it.
    @Test func cancellingDropsFrameWritesNotStartedAndKeepsTheRaise() throws {
        let stand = StandIn()
        var done: [String] = []
        let executor = AXExecutor(capacity: 4, reserved: 1, perform: stand.perform) {
            done.append("\($0.job.work)")
        }
        let zero = AXWork.place(.zero)
        for (teardown, raise) in [(false, true), (true, true), (true, false)] {
            done.removeAll()
            let started = stand.entries.count
            let gate = stand.hold(1)
            executor.submit(Self.job(1, Self.here, element: Self.windows[0])) // started, held
            try pump("the first write starts", seconds: 5) { stand.entries.count == started + 1 }
            executor.submit(Self.job(1, zero, element: Self.windows[1]))
            if raise { executor.submit(Self.job(1, .raise, .urgent, element: Self.windows[1])) }
            executor.submit(Self.job(1, zero, element: Self.windows[2]))
            if teardown { executor.cancelAll() } else { executor.cancel(Self.windows[1]) }
            stand.gates.withLock { $0[1] = nil }
            gate.signal()
            let kept = ["\(Self.here)"] + (raise ? ["raise"] : []) + (teardown ? [] : ["\(zero)"])
            try pump("the writes kept", seconds: 5) { executor.isIdle && done.count == kept.count }
            #expect(done == kept, "\(done)")
        }
    }

    /// Stop Tiling puts each window back itself, so a write already
    /// running must end first, or it lands after and the window stays
    /// tiled; a stalled app holds the stop no longer than the bound.
    @Test func settlingWaitsForTheWriteRunningAndNoLonger() throws {
        let stand = StandIn()
        let executor = AXExecutor(capacity: 4, reserved: 1, perform: stand.perform) { _ in }
        let gate = stand.hold(1)
        executor.submit(Self.job(1, Self.here))
        try pump("the write starts", seconds: 5) { stand.entries.count == 1 }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { gate.signal() }
        #expect(executor.settle(within: 5), "ended once the write did")
        #expect(executor.isIdle)

        let stalled = stand.hold(2)
        defer { stalled.signal() }
        executor.submit(Self.job(2, Self.here))
        try pump("the stalled write starts", seconds: 5) { stand.entries.count == 2 }
        let started = DispatchTime.now().uptimeNanoseconds
        #expect(!executor.settle(within: 0.1), "a stalled app: the bound, then on")
        #expect(DispatchTime.now().uptimeNanoseconds - started < 2_000_000_000)
    }

    @Test func oneWriteAtATimePerAppAndAppsTakeTurns() throws {
        let stand = StandIn()
        var done: [String] = []
        let executor = AXExecutor(capacity: 1, reserved: 0, perform: stand.perform) {
            done.append("\($0.job.pid) \($0.job.work)")
        }
        let gate = stand.hold(1)
        for x in 1...3 { executor.submit(Self.job(1, .move(CGPoint(x: x, y: 0)), element: Self.windows[x])) }
        executor.submit(Self.job(2, Self.here))
        stand.gates.withLock { $0[1] = nil }
        gate.signal()
        try pump("every write", seconds: 5) { executor.isIdle && done.count == 4 }
        #expect(done.map { $0.prefix(1) } == ["1", "2", "1", "1"], "app 2 waits one turn, not three: \(done)")
        #expect(stand.most.withLock { $0 } == 1)
    }

    /// Separate elements, so no write supersedes another; stand-ins only,
    /// never written to.
    static let windows = (0...3).map { AXUIElementCreateApplication(pid_t(90_000 + $0)) }

    @Test func aNewerWriteToAWindowReplacesOneNotStartedAndKeepsItsWait() throws {
        let stand = StandIn()
        var outcomes: [AXOutcome] = []
        let executor = AXExecutor(capacity: 1, reserved: 0, perform: stand.perform) { outcomes.append($0) }
        let gate = stand.hold(1)
        let window = Self.windows[0]
        executor.submit(Self.job(1, .raise, element: window)) // started, held
        executor.submit(Self.job(1, .move(CGPoint(x: 10, y: 0)), element: window))
        usleep(30_000)
        executor.submit(Self.job(1, .place(CGRect(x: 20, y: 0, width: 5, height: 5)), element: window))
        executor.submit(Self.job(1, .move(CGPoint(x: 30, y: 0)), element: window))
        stand.gates.withLock { $0[1] = nil }
        gate.signal()
        try pump("the writes", seconds: 5) { executor.isIdle && outcomes.count == 3 }
        // The place replaced the first move; the last move is a move, so it
        // follows the place instead of losing its size.
        #expect(outcomes.map(\.job.work) == [.raise, .place(CGRect(x: 20, y: 0, width: 5, height: 5)),
                                             .move(CGPoint(x: 30, y: 0))])
        #expect(outcomes[1].waited >= 30_000_000, "counted from the first write it replaced")
        #expect(outcomes.allSatisfy { $0.result == .done })
    }

    @Test func focusAndRecoveryKeepTheirRoomWhileLayoutWritesStall() throws {
        let stand = StandIn()
        var done: [pid_t] = []
        let executor = AXExecutor(capacity: 2, reserved: 1, perform: stand.perform) { done.append($0.job.pid) }
        let gates = [stand.hold(1), stand.hold(2)]
        executor.submit(Self.job(1, Self.here))
        executor.submit(Self.job(2, Self.here))
        executor.submit(Self.job(3, .raise, .urgent))
        try pump("the urgent write", seconds: 5) { done == [3] }
        #expect(stand.entries.filter { $0.hasPrefix("start 2") }.isEmpty, "one slot for layout, one kept")
        gates.forEach { $0.signal() }
        try pump("the layout writes", seconds: 5) { executor.isIdle && Set(done) == [1, 2, 3] }
    }

    @Test func anUrgentWriteGoesBeforeItsAppsLayoutWrites() throws {
        let stand = StandIn()
        var done: [AXWork] = []
        let executor = AXExecutor(capacity: 1, reserved: 0, perform: stand.perform) { done.append($0.job.work) }
        let gate = stand.hold(1)
        executor.submit(Self.job(1, Self.here, element: Self.windows[0]))
        executor.submit(Self.job(1, .move(CGPoint(x: 5, y: 5)), element: Self.windows[1]))
        executor.submit(Self.job(1, .raise, .urgent, element: Self.windows[2]))
        stand.gates.withLock { $0[1] = nil }
        gate.signal()
        try pump("the writes", seconds: 5) { executor.isIdle && done.count == 3 }
        #expect(done == [Self.here, .raise, .move(CGPoint(x: 5, y: 5))])
    }

    @Test func aRealWriteSaysWhatCameOfIt() throws {
        // No such process: Accessibility answers that the element is gone
        // or refuses it, and the executor passes that on.
        let element = AXUIElementCreateApplication(-7)
        for work in [AXWork.place(CGRect(x: 0, y: 0, width: 9, height: 9)), .move(.zero), .raise] {
            #expect(AXExecutor.run(AXJob(pid: -7, element: element, work: work, lane: .layout)) != .done)
        }
        #expect("\(AXWork.raise)" == "raise")
    }
}
