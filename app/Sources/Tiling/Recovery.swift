// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Recovery (plan P1.14): match the journal a Makiniri left behind to the
// windows there are now, without guessing. A window is put back only when
// it is the one window of its app, in its process, where Makiniri left
// it (a later process given the same pid is not its process). Anything
// less is listed with the reason, and Rescue brings it on screen
// instead. When several windows of the app are where it was left, the
// person is asked which one it was (`Pending`), never guessed.

import AppKit

/// A record several windows could be, left to the person: the windows
/// themselves, and where the one they pick goes back to.
public struct RecoveryChoice: Equatable {
    /// The app's bundle ID.
    public let app: String
    let original: CGRect
    let windows: [AXUIElement]

    /// How many windows it could be.
    public var count: Int { windows.count }

    /// Where a window is now, to tell it from the others: never its
    /// title (F33).
    public func place(of window: Int) -> String {
        AXWindows.frame(of: windows[window]).map { "Window \(window + 1), now at \(Int($0.minX)), \(Int($0.minY))" }
            ?? "Window \(window + 1), now gone"
    }
}

enum Recovery {
    /// A window as recovery sees it: never its title.
    struct Seen: Equatable {
        let pid: pid_t
        var started: UInt64 = 0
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

    /// A record several windows could be: which ones, by index into the
    /// windows seen, and where it goes back to.
    struct Choice: Equatable {
        let app: String
        let original: CGRect
        let windows: [Int]
    }

    struct Plan: Equatable {
        var moves: [Move] = []
        var lost: [Lost] = []
        var choices: [Choice] = []
    }

    /// What a recovery or rescue did: how many windows came back, and
    /// which records it could not act on.
    struct Outcome: Equatable {
        var restored = 0
        var lost: [Lost] = []
        var choices: [RecoveryChoice] = []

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
            same(entry, windows[index]) && entry.places.contains { near($0.origin, windows[index].frame.origin) }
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
                if hits.count > 1 {
                    plan.choices.append(Choice(app: entry.app, original: entry.original, windows: hits))
                }
            }
        }
        return plan
    }

    /// Whether `window` is of the process `entry` was: its pid, app and,
    /// when the journal knows it, the time the process started.
    static func same(_ entry: Journal.Entry, _ window: Seen) -> Bool {
        window.pid == entry.pid && window.app == entry.app && (entry.started ?? window.started) == window.started
    }

    static func reason(_ entry: Journal.Entry, hits: Int, among windows: [Seen]) -> String {
        if hits > 1 { return "\(hits) windows are where it was left; not guessing" }
        if hits == 1 { return "two records name one window; not guessing" }
        if windows.contains(where: { same(entry, $0) }) { return "no window is where it was left" }
        let again = windows.contains { $0.pid == entry.pid && $0.app == entry.app }
        return again ? "its app has quit and opened again" : "its app has quit"
    }
}
