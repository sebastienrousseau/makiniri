// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The tiler's writes through the AX executor (plan P1.4, F30): the
// layout's frames, the parking moves and the focus raise are queued, so
// the main thread never waits for an app; each answer comes back here.

import ApplicationServices

extension Tiler {
    /// Queue a write to a tiled window.
    func write(_ window: Tiled, _ work: AXWork, lane: AXLane = .layout, revision: UInt64 = 0) {
        executor.submit(AXJob(pid: window.pid, element: window.element, work: work, lane: lane,
                              window: window.id, revision: revision))
    }

    /// How a glide writes: through the executor, off the main thread, as
    /// the window's own writes. An app slower than a refresh to answer a
    /// move (on 27.3, System Settings took 34 ms at p95 moved every
    /// refresh, 4 ms when not) holds up neither the glide nor other apps'
    /// windows: it gets the newest point once free, the points it missed
    /// dropped, and a write it did not answer in time is owed, so the
    /// next poll puts the window where the plan says.
    func glideWriter() -> Motion.Writer {
        let submit = { [weak self] (element: AXUIElement, work: AXWork) in
            guard let self, let window = tiled.values.first(where: { CFEqual($0.element, element) }) else { return }
            write(window, work)
        }
        return Motion.Writer(place: { submit($0, .place($1)) }, move: { submit($0, .move($1)) })
    }

    /// The write that takes a window from `from` (where it was last put,
    /// or is on its glide; nil when parked or unknown) to `rect`: a move
    /// alone when the size stays, as on every scroll of the strip, since
    /// a resize, even to the same size, can cost an app a whole relayout.
    nonisolated static func work(to rect: CGRect, from: CGRect?) -> AXWork {
        from?.size == rect.size ? .move(rect.origin) : .place(rect)
    }

    /// Raise the window ahead of the layout's writes; its app is noted as
    /// in front at once, and brought forward when the raise is done.
    func raise(_ window: Tiled) {
        FrontApp.note(window.pid)
        raising = window.element
        write(window, .raise, lane: .urgent)
    }

    /// niri's switch-focus-between-floating-and-tiling: from a floating
    /// window to the strip's focused window, or from anywhere else to the
    /// window floated last.
    func switchFloatingFocus() {
        let element = focused()
        if let element, floating.contains(where: { CFEqual($0, element) }) {
            if let window = focus.flatMap({ tiled[$0] }) { raise(window) }
        } else if let last = floating.last {
            var pid: pid_t = 0
            _ = AXUIElementGetPid(last, &pid) // an element always knows its app
            FrontApp.note(pid)
            raising = last
            executor.submit(AXJob(pid: pid, element: last, work: .raise, lane: .urgent))
        }
    }

    /// A write's result, on the main thread. A raise brings its app
    /// forward only if its window still has the focus: one answered late,
    /// after the focus moved on, would take it back from the person (D19);
    /// a floating window's (no tiled window) only while no raise followed.
    /// A frame write the app answered, taken or not, lets the window's
    /// read-back be judged; one it did not answer in time (its resize
    /// never sent) is owed, and the next poll writes it again.
    func delivered(_ outcome: AXOutcome) {
        let job = outcome.job
        guard job.work != .raise else {
            let latest = raising.map { CFEqual($0, job.element) } == true
            if latest { raising = nil }
            if focus == job.window || (job.window < 0 && latest) { activate(job.pid) }
            return
        }
        guard let id = tiled[job.window].map(\.id) else { return }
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
