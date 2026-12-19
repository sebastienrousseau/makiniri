// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The tiler's writes through the AX executor (plan P1.4, F30): the
// layout's frames, the parking moves and the focus raise are queued, so
// the main thread never waits for an app; each answer comes back here.

import ApplicationServices

extension Tiler {
    /// Queue a write to a tiled window.
    func write(_ window: Tiled, _ work: AXWork, lane: AXLane = .layout, revision: UInt64 = 0) {
        executor.submit(AXJob(pid: window.pid, element: window.element, work: work, lane: lane, revision: revision))
    }

    /// Raise the window ahead of the layout's writes; its app is noted as
    /// in front at once, and brought forward when the raise is done.
    func raise(_ window: Tiled) {
        FrontApp.note(window.pid)
        raising = window.element
        write(window, .raise, lane: .urgent)
    }

    /// A write's result, on the main thread. A raise brings its app
    /// forward only if its window still has the focus: one answered late,
    /// after the focus moved on, would take it back from the person (D19).
    /// A frame write the app answered, taken or not, lets the window's
    /// read-back be judged; one it did not answer in time (its resize
    /// never sent) is owed, and the next poll writes it again.
    func delivered(_ outcome: AXOutcome) {
        let job = outcome.job
        guard job.work != .raise else {
            if raising.map({ CFEqual($0, job.element) }) == true { raising = nil }
            if focus.flatMap({ tiled[$0] }).map({ CFEqual($0.element, job.element) }) == true { activate(job.pid) }
            return
        }
        guard let id = id(of: job.element) else { return }
        if outcome.result == .busy {
            owed.insert(id)
        } else {
            landed[id] = max(landed[id] ?? 0, job.revision)
        }
    }

    /// Write again, once a poll, where each owed window is meant to be (a
    /// parked one's corner frame keeps its size); one let go or lifted
    /// out since is not. The executor runs one write at a time for its
    /// app, so an app that stays stuck holds back only its own windows.
    func rewriteOwed() {
        let due = owed.sorted().compactMap { id in tiled[id].flatMap { window in placed[id].map { (window, $0) } } }
        owed.removeAll()
        for (window, target) in due { write(window, .place(target), revision: written) }
    }

    /// Where a window of `size` hides on `display`: its bottom-right
    /// corner one point on screen, or bottom-left when that would show on
    /// another display.
    static func corner(for size: CGSize, on display: CGRect, among displays: [CGRect]) -> CGPoint {
        let right = CGPoint(x: display.maxX - 1, y: display.maxY - 1)
        let left = CGPoint(x: display.minX - size.width + 1, y: display.maxY - 1)
        let others = displays.filter { $0 != display }
        let clear = { (origin: CGPoint) in !others.contains { CGRect(origin: origin, size: size).intersects($0) } }
        return clear(right) || !clear(left) ? right : left
    }
}
