// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture control protocol (plan P0.7): one short text line in, one
// line out, over a Unix socket in the user's private temporary folder.
// Later releases add delayed replies, size limits and rejected writes.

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

    /// At most this many bytes are read per request.
    public static let maxLine = 128

    public static func parse(_ line: String) -> FixtureCommand? {
        switch line.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "ping": .ping
        case "pid": .pid
        case "generation": .generation
        case "redraw": .redraw
        case "frame": .frame
        case "quit": .quit
        default: nil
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
