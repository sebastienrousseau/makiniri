// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Recovery (plan P1.14): match the journal a Makiniri left behind to the
// windows there are now, without guessing. A window is put back only when
// it is the one window of its app, in its process, where Makiniri left
// it. Anything less is listed with the reason, and Rescue brings it on
// screen instead.

import CoreGraphics

enum Recovery {
    /// A window as recovery sees it: never its title.
    struct Seen: Equatable {
        let pid: pid_t
        let app: String
        let frame: CGRect
    }

    /// A record that matched no window, and why.
    struct Lost: Equatable {
        let app: String
        let reason: String
    }

    /// Which window goes where, by index into the windows seen.
    struct Move: Equatable {
        let window: Int
        let target: CGRect
    }

    struct Plan: Equatable {
        var moves: [Move] = []
        var lost: [Lost] = []
    }

    /// What a recovery or rescue did: how many windows came back, and
    /// which records it could not act on.
    struct Outcome: Equatable {
        var restored = 0
        var lost: [Lost] = []

        /// One line each, for the log: apps and counts, never titles.
        var lines: [String] {
            lost.map { "Makiniri: left a window of \($0.app) where it is: \($0.reason)" }
        }
    }

    /// Frames read back through AX can be off by a point.
    static let slack: CGFloat = 2

    static func near(_ one: CGPoint, _ other: CGPoint) -> Bool {
        abs(one.x - other.x) <= slack && abs(one.y - other.y) <= slack
    }

    static func near(_ one: CGRect, _ other: CGRect) -> Bool {
        near(one.origin, other.origin)
            && near(CGPoint(x: one.width, y: one.height), CGPoint(x: other.width, y: other.height))
    }

    /// The windows `entry` could name: its app's, at a position Makiniri
    /// left one at; narrowed to the one of the same size when there is
    /// exactly one (an app may refuse a size, never a position).
    static func hits(_ entry: Journal.Entry, among windows: [Seen]) -> [Int] {
        let placed = windows.indices.filter { index in
            windows[index].pid == entry.pid && windows[index].app == entry.app
                && entry.places.contains { near($0.origin, windows[index].frame.origin) }
        }
        let sized = placed.filter { index in entry.places.contains { near($0, windows[index].frame) } }
        return sized.count == 1 ? sized : placed
    }

    /// Each entry's window, when it is certain; the rest with a reason.
    static func plan(_ entries: [Journal.Entry], among windows: [Seen]) -> Plan {
        let found = entries.map { hits($0, among: windows) }
        let named = found.flatMap { $0 }
        var plan = Plan()
        for (entry, hits) in zip(entries, found) {
            if hits.count == 1, named.filter({ $0 == hits[0] }).count == 1 {
                plan.moves.append(Move(window: hits[0], target: entry.original))
            } else {
                plan.lost.append(Lost(app: entry.app, reason: reason(entry, hits: hits.count, among: windows)))
            }
        }
        return plan
    }

    static func reason(_ entry: Journal.Entry, hits: Int, among windows: [Seen]) -> String {
        if hits > 1 { return "\(hits) windows are where it was left; not guessing" }
        if hits == 1 { return "two records name one window; not guessing" }
        let running = windows.contains { $0.pid == entry.pid && $0.app == entry.app }
        return running ? "no window is where it was left" : "its app has quit"
    }
}
