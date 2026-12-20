// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture control protocol (plan P0.7): one short text line in, one
// line out, over a Unix socket in the user's private temporary folder.

import Foundation

/// The fixtures that exist. The driver acts on nothing else (F51).
public enum FixtureName: String, CaseIterable, Sendable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"

    /// Where this fixture listens.
    public var socketPath: String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("makiniri-fixture-\(rawValue).sock").path
    }
}

public enum FixtureCommand: Equatable, Sendable {
    case ping, pid, generation, frame, quit
    /// Reply, then block the main thread this long, as a hung app does:
    /// AX calls to the fixture time out meanwhile (P0.7 delayed replies).
    case stall(milliseconds: Int)
    /// Open one more window, as Command-N does; replies with the count.
    case window
    /// Close the oldest extra window, which is not the focused one, so
    /// the app's focus does not change; replies with the count left.
    case close
    /// Put the window above other apps' windows without activating.
    case front
    /// Where a keystroke would go: `key X Y W H`, the key window's frame
    /// in AppKit's coordinates (as `frame`), while this app is active and
    /// has a key window; `inactive` otherwise.
    case key
    /// Limit what a window manager may do to the windows.
    case limit(FixtureLimit)
    /// Change what the window shows (P0.7).
    case show(FixtureShow)

    /// At most this many bytes are read per request.
    public static let maxLine = 128
    /// The longest stall a fixture accepts.
    public static let maxStall = 10_000

    /// The commands that take no argument.
    static let plain: [Substring: FixtureCommand] = [
        "ping": .ping, "pid": .pid, "generation": .generation, "redraw": .show(.redraw(after: 0)), "frame": .frame,
        "quit": .quit, "window": .window, "close": .close, "front": .front,
        "key": .key
    ]

    /// The commands that take a count, with the counts each accepts.
    static let counted: [Substring: (range: ClosedRange<Int>, make: @Sendable (Int) -> FixtureCommand)] = [
        "minwidth": (0...4000, { .limit(.minWidth(points: $0)) }),
        "maxwidth": (0...4000, { .limit(.maxWidth(points: $0)) }),
        "step": (0...400, { .limit(.step(points: $0)) }),
        "late": (0...maxStall, { .limit(.late(milliseconds: $0)) }),
        "stall": (0...maxStall, { .stall(milliseconds: $0) }),
        "redraw": (0...maxStall, { .show(.redraw(after: $0)) })
    ]

    /// The commands that take `on` or `off`.
    static let toggled: [Substring: @Sendable (Bool) -> FixtureCommand] = [
        "reject": { .limit(.reject($0)) },
        "nokey": { .limit(.noKey($0)) },
        "sheet": { .show(.sheet($0)) },
        "confidential": { .show(.confidential($0)) }
    ]

    /// The words a toggle takes.
    static let switches: [Substring: Bool] = ["on": true, "off": false]

    public static func parse(_ line: String) -> FixtureCommand? {
        let words = line.split(whereSeparator: \.isWhitespace)
        guard let first = words.first, words.count <= 2 else { return nil }
        guard words.count == 2 else { return plain[first] }
        if let rule = counted[first] {
            return Int(words[1]).flatMap { rule.range.contains($0) ? rule.make($0) : nil }
        }
        return toggled[first].flatMap { make in switches[words[1]].map(make) }
    }
}

/// The controls that limit what a window manager may do to a fixture's
/// windows (P0.7).
public enum FixtureLimit: Equatable, Sendable {
    /// Refuse to be narrower than this many points, as some apps do.
    case minWidth(points: Int)
    /// Refuse to be wider than this many points.
    case maxWidth(points: Int)
    /// Refuse every Accessibility move and resize while on, as a window
    /// that will not be managed does.
    case reject(Bool)
    /// Take each move and resize this many milliseconds after it is
    /// asked for, as an app that lays itself out first does; 0 at once.
    case late(milliseconds: Int)
    /// Take only widths and heights in whole steps of this many points,
    /// rounding down, as a terminal sized in character cells does; 0 for
    /// any size.
    case step(points: Int)
    /// Refuse to become the key window while on: the app activates, but
    /// keystrokes have no window to go to.
    case noKey(Bool)
}

/// What a fixture's window shows (P0.7).
public enum FixtureShow: Equatable, Sendable {
    /// Redraw, with a new generation, this many milliseconds from now.
    case redraw(after: Int)
    /// Show a sheet on the window, or end it: a sheet is part of its
    /// window, never a window of its own to tile.
    case sheet(Bool)
    /// Mark the window's content as not to be captured by other apps
    /// (`NSWindow.sharingType = .none`), as a password manager does.
    case confidential(Bool)
}

/// What a fixture shows and reports. Each redraw is stamped with a new
/// generation, so a test can tell fresh content from stale (P0.3).
public struct FixtureState: Sendable {
    public let name: FixtureName
    public private(set) var generation = 0

    public init(name: FixtureName) {
        self.name = name
    }

    public mutating func redraw() {
        generation += 1
    }

    public var label: String {
        "Makiniri fixture \(name.rawValue), generation \(generation)"
    }
}
