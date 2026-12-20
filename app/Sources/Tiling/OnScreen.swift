// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// When a moved window is shown at its new frame (plan P0.2, P1.13): the
// time from the layout's decision to the window server drawing every
// window of an app where the layout put it. Closer to what a person sees
// than the app's own answer to the write; it says where the window is,
// not that its content has redrawn. Read with `--tile --latency` only.

import CoreGraphics
import Dispatch
import Foundation
import Synchronization

/// Watches the window server for the frames each app's windows were sent
/// to, and times how long they took to show there.
final class OnScreen: Sendable {
    /// A window's app and the frame it was sent to, in the same top-left
    /// coordinates the window server uses.
    struct Target: Equatable, Sendable {
        let pid: pid_t
        let rect: CGRect
    }

    /// Every on-screen window's owner and frame. The window server gives
    /// both without any grant; no title is read (rule 5).
    typealias Listing = @Sendable () -> [Target]

    private struct Pending {
        var rects: [CGRect]
        let since: UInt64
    }

    private struct State {
        var pending: [pid_t: Pending] = [:]
        var samples: [pid_t: [LatencySample]] = [:]
        /// Waits ended by a newer layout before they showed: counted, never
        /// timed, so a busy run cannot pass as a fast one.
        var superseded: [pid_t: Int] = [:]
        var polling = false
    }

    private let state = Mutex(State())
    private let listing: Listing
    /// How often to look: a little over one 60 Hz refresh, as nothing
    /// shows sooner. Looking every 2 ms held the window server itself up
    /// for half a second, now and then (13 of 122 waits on kitty, 0 of
    /// 142 at 20 ms, 2026-12-20), so a time is late by up to this much.
    private let every: DispatchTimeInterval
    /// How long a frame may take to show before it counts as a timeout.
    let within: UInt64
    private let queue = DispatchQueue(label: "makiniri.onscreen", qos: .userInitiated)

    init(listing: @escaping Listing = OnScreen.windowServer, every: DispatchTimeInterval = .milliseconds(20),
         within: TimeInterval = 1) {
        self.listing = listing
        self.every = every
        self.within = UInt64(within * 1e9)
    }

    /// The times taken, by app, as `Latency.report` reads them.
    var samples: [pid_t: [LatencySample]] { state.withLock { $0.samples } }
    var superseded: [pid_t: Int] { state.withLock { $0.superseded } }

    /// One line per app whose waits a newer layout cut short, by name.
    func supersededLines(name: (pid_t) -> String) -> [String] {
        superseded.map { "\(name($0.key)) shown superseded \($0.value)" }.sorted()
    }

    /// Wait for `targets` to show, timed from `since` (monotonic ns). An
    /// app still waiting on an earlier layout that moved a window again,
    /// a target's or one in `moving` (a frame past an edge, never waited
    /// for), has that wait superseded.
    func expect(_ targets: [Target], moving: Set<pid_t> = [], since: UInt64 = DispatchTime.now().uptimeNanoseconds) {
        let byApp = Dictionary(grouping: targets, by: \.pid)
        let start = state.withLock { state in
            for pid in moving.union(byApp.keys) where state.pending.removeValue(forKey: pid) != nil {
                state.superseded[pid, default: 0] += 1
            }
            guard !byApp.isEmpty else { return false }
            for (pid, list) in byApp {
                state.pending[pid] = Pending(rects: list.map(\.rect), since: since)
            }
            defer { state.polling = true }
            return !state.polling
        }
        if start { schedule() }
    }

    /// One look at the window server at `now`: an app all of whose frames
    /// show is timed, one waiting past `within` is a timeout. Whether any
    /// app is still waiting.
    @discardableResult
    func poll(now: UInt64 = DispatchTime.now().uptimeNanoseconds) -> Bool {
        let shown = listing()
        return state.withLock { state in
            for (pid, wait) in state.pending {
                let took = now &- wait.since
                let frames = shown.filter { $0.pid == pid }.map(\.rect)
                if Self.settled(wait.rects, among: frames) {
                    state.samples[pid, default: []].append(LatencySample(outcome: .success, returned: took,
                                                                         matched: took))
                } else if took > within {
                    state.samples[pid, default: []].append(LatencySample(outcome: .timeout, returned: took,
                                                                         matched: nil))
                } else {
                    continue
                }
                state.pending[pid] = nil
            }
            state.polling = !state.pending.isEmpty
            return state.polling
        }
    }

    /// A strict timer: the system may not put it off to save power, as
    /// it may an ordinary one in an app in the background, where a look
    /// coalesced by half a second was timed as the window's (P0.2).
    private func schedule() {
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.schedule(deadline: .now() + every, leeway: .nanoseconds(0))
        timer.setEventHandler { [self] in
            timer.cancel()
            if poll() { schedule() }
        }
        timer.resume()
    }

    /// Whether every rect is shown by some frame, to within a point (the
    /// window server rounds to whole points).
    static func settled(_ rects: [CGRect], among frames: [CGRect]) -> Bool {
        rects.allSatisfy { rect in
            frames.contains { frame in
                abs(frame.minX - rect.minX) <= 1 && abs(frame.minY - rect.minY) <= 1
                    && abs(frame.width - rect.width) <= 1 && abs(frame.height - rect.height) <= 1
            }
        }
    }

    /// The window server's ordinary (layer 0) windows on screen.
    static let windowServer: Listing = {
        targets(in: CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID))
    }

    /// The ordinary windows in a window-server list; none when the window
    /// server gave no list (no session to ask).
    static func targets(in list: CFArray?) -> [Target] {
        ((list as? [[String: Any]]) ?? []).compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = (info[kCGWindowBounds as String] as? NSDictionary)
                    .flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return nil }
            return Target(pid: pid, rect: bounds)
        }
    }
}

extension OnScreen {
    /// The windows a layout moved, each one whose frame differs from
    /// `before`: the apps they belong to, and the frames to wait for, in
    /// window id order. Only a frame wholly on a display is waited for:
    /// the window server keeps a window from going past an edge, so one
    /// beyond it would never show.
    static func moved(_ placed: [Int: CGRect], from before: [Int: CGRect], pids: [Int: pid_t],
                      within displays: [CGRect]) -> (targets: [Target], apps: Set<pid_t>) {
        let moved = placed.keys.sorted().compactMap { id -> Target? in
            guard let rect = placed[id], before[id] != rect, let pid = pids[id] else { return nil }
            return Target(pid: pid, rect: rect)
        }
        let shown = moved.filter { target in displays.contains { $0.contains(target.rect) } }
        return (shown, Set(moved.map(\.pid)))
    }
}
