// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture control protocol (plan P0.7): one short text line in, one
// line out, over a Unix socket in the user's private temporary folder.
// Later releases add size limits and rejected writes.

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
    case ping, pid, generation, redraw, frame, quit
    /// Reply, then block the main thread this long, as a hung app does:
    /// AX calls to the fixture time out meanwhile (P0.7 delayed replies).
    case stall(milliseconds: Int)
    /// Open one more window, as Command-N does; replies with the count.
    case window
    /// Put the window above other apps' windows without activating.
    case front
    /// Refuse to be narrower than this many points, as some apps do.
    case minWidth(points: Int)

    /// At most this many bytes are read per request.
    public static let maxLine = 128
    /// The longest stall a fixture accepts.
    public static let maxStall = 10_000

    /// The commands that take no argument.
    static let plain: [Substring: FixtureCommand] = [
        "ping": .ping, "pid": .pid, "generation": .generation, "redraw": .redraw, "frame": .frame,
        "quit": .quit, "window": .window, "front": .front
    ]

    public static func parse(_ line: String) -> FixtureCommand? {
        let words = line.split(whereSeparator: \.isWhitespace)
        let number = words.count == 2 ? Int(words[1]) : nil
        switch (words.first, words.count) {
        case (let word?, 1): return plain[word]
        case ("minwidth", 2): return number.flatMap { (0...4000).contains($0) ? .minWidth(points: $0) : nil }
        case ("stall", 2): return number.flatMap { (0...maxStall).contains($0) ? .stall(milliseconds: $0) : nil }
        default: return nil
        }
    }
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
