// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The bounded AX executor (plan P1.4, F30). Accessibility calls block
// until the app answers or the window's timeout passes, so they run here,
// off the main thread: at most `capacity` at once, one at a time per app
// (an app answers one request at a time anyway), apps taking turns, and
// `reserved` of the slots kept for focus and recovery so a stalled app's
// layout writes cannot hold them. A newer write to a window replaces one
// not yet started; each result comes back on the main thread with how
// long it waited in the queue and how long the app took.

import AppKit
import ApplicationServices
import Dispatch
import Synchronization

/// What to do to one window.
enum AXWork: Equatable {
    case place(CGRect)
    case move(CGPoint)
    /// Raise it and make it its app's main window (the app is brought
    /// forward on the main thread, where AppKit allows it).
    case raise

    /// Whether this write makes `older`, to the same window, pointless:
    /// a place covers a move or a place, a move only a move (a place's
    /// size is not a move's to drop), a raise a raise.
    func supersedes(_ older: AXWork) -> Bool {
        switch (self, older) {
        case (.place, .place), (.place, .move), (.move, .move), (.raise, .raise): true
        default: false
        }
    }
}

/// Layout writes take turns; urgent ones (focus and recovery) go first
/// and may also use the reserved slots.
enum AXLane: Equatable {
    case layout
    case urgent
}

/// One write. AXUIElement is a Core Foundation object that may be used
/// from any thread; the executor runs one call at a time per app.
struct AXJob: @unchecked Sendable {
    let pid: pid_t
    let element: AXUIElement
    let work: AXWork
    let lane: AXLane
    /// The tiler's id for the window, never reused in a session: a result
    /// reaches only the window it was written for (P1.4).
    var window = -1
    /// The plan revision the write carries out, for the read-backs that
    /// follow it (F18).
    var revision: UInt64 = 0
    /// When it was first queued, on the monotonic clock (ns).
    var queued: UInt64 = 0
}

/// A write's result, with its wait in the queue and the app's time (ns).
struct AXOutcome: @unchecked Sendable {
    let job: AXJob
    let result: WriteResult
    let waited: UInt64
    let took: UInt64
}

final class AXExecutor: Sendable {
    typealias Perform = @Sendable (AXJob) -> WriteResult
    typealias Deliver = @MainActor @Sendable (AXOutcome) -> Void

    private struct State {
        /// Each app's writes not started, oldest first.
        var pending: [pid_t: [AXJob]] = [:]
        /// When each app was last served, by a count of writes started:
        /// the app served longest ago goes next. Kept for every app seen,
        /// so one that asks again the moment it is served still waits its
        /// turn.
        var served: [pid_t: UInt64] = [:]
        var started: UInt64 = 0
        /// The apps with a write running.
        var busy: Set<pid_t> = []
        var running = 0
        var layout = 0
    }

    let capacity: Int
    let reserved: Int
    private let state = Mutex(State())
    private let perform: Perform
    private let deliver: Deliver
    private let queue = DispatchQueue(label: "makiniri.ax", qos: .userInitiated, attributes: .concurrent)

    /// `perform` makes one call (tests stand in for Accessibility);
    /// `deliver` gets each result on the main thread.
    init(capacity: Int = 4, reserved: Int = 1, perform: @escaping Perform = AXExecutor.run,
         deliver: @escaping Deliver) {
        self.capacity = capacity
        self.reserved = reserved
        self.perform = perform
        self.deliver = deliver
    }

    /// Whether nothing is queued or running.
    var isIdle: Bool {
        state.withLock { $0.running == 0 && $0.pending.isEmpty }
    }

    /// Queue a write and return at once.
    func submit(_ job: AXJob) {
        var job = job
        job.queued = DispatchTime.now().uptimeNanoseconds
        state.withLock { state in
            var list = state.pending[job.pid, default: []]
            let replaced = list.firstIndex { CFEqual($0.element, job.element) && job.work.supersedes($0.work) }
            if let index = replaced {
                job.queued = list[index].queued
                list[index] = job
            } else {
                list.append(job)
            }
            state.pending[job.pid] = list
        }
        pump()
    }

    /// Drop the frame writes to `element` not yet started: a write made
    /// another way (a glide, a recovery) comes after them and must not be
    /// undone. A raise is kept: nothing else raises the window.
    func cancel(_ element: AXUIElement) {
        drop { CFEqual($0.element, element) }
    }

    /// Drop every frame write not yet started.
    func cancelAll() {
        drop { _ in true }
    }

    /// Wait, up to `within` seconds, for the writes running to end, so
    /// one cannot land after a write made directly (Stop Tiling). Whether
    /// they did.
    func settle(within: TimeInterval) -> Bool {
        let deadline = Date(timeIntervalSinceNow: within)
        while state.withLock({ $0.running > 0 }) {
            guard Date() < deadline else { return false }
            usleep(1000)
        }
        return true
    }

    private func drop(_ matching: (AXJob) -> Bool) {
        state.withLock { state in
            for (pid, list) in state.pending {
                let kept = list.filter { $0.work == .raise || !matching($0) }
                state.pending[pid] = kept.isEmpty ? nil : kept
            }
        }
    }

    /// Start every write a free slot and a free app allow.
    private func pump() {
        let started = state.withLock { state in
            var started: [AXJob] = []
            while state.running < capacity, let job = Self.next(&state, layoutRoom: capacity - reserved) {
                state.running += 1
                state.layout += job.lane == .layout ? 1 : 0
                state.busy.insert(job.pid)
                started.append(job)
            }
            return started
        }
        for job in started {
            queue.async { self.finish(job) }
        }
    }

    /// The next write to start: an urgent one first, from any app not
    /// busy; else, while layout has room, any app's. Among those, the app
    /// served longest ago.
    private static func next(_ state: inout State, layoutRoom: Int) -> AXJob? {
        let free = state.pending.keys.filter { !state.busy.contains($0) }
            .map { (pid: $0, served: state.served[$0, default: 0]) }.sorted { $0.served < $1.served }.map(\.pid)
        let urgent = free.first { state.pending[$0]?.contains { $0.lane == .urgent } == true }
        guard let pid = urgent ?? (state.layout < layoutRoom ? free.first : nil),
              var list = state.pending[pid] else { return nil }
        let index = list.firstIndex { $0.lane == .urgent } ?? 0
        let job = list.remove(at: index)
        state.pending[pid] = list.isEmpty ? nil : list
        state.started += 1
        state.served[pid] = state.started
        return job
    }

    private func finish(_ job: AXJob) {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = perform(job)
        let outcome = AXOutcome(job: job, result: result, waited: start - job.queued,
                                took: DispatchTime.now().uptimeNanoseconds - start)
        // Through the main run loop, not the main queue: a run loop run
        // from inside a main-queue block (a modal loop, a test's pump)
        // still serves it. Handed over before the slot is freed, so an
        // idle executor has no result still to hand over.
        let deliver = deliver
        CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
            MainActor.assumeIsolated { deliver(outcome) }
        }
        CFRunLoopWakeUp(CFRunLoopGetMain())
        state.withLock { state in
            state.running -= 1
            state.layout -= job.lane == .layout ? 1 : 0
            state.busy.remove(job.pid)
        }
        pump()
    }

    /// One Accessibility call for `job`.
    static func run(_ job: AXJob) -> WriteResult {
        switch job.work {
        case .place(let rect):
            return AXWindows.place(job.element, at: rect)
        case .move(let point):
            return WriteResult(AXWindows.move(job.element, to: point))
        case .raise:
            AXUIElementSetAttributeValue(job.element, kAXMainAttribute as CFString, kCFBooleanTrue)
            return WriteResult(AXUIElementPerformAction(job.element, kAXRaiseAction as CFString))
        }
    }
}
