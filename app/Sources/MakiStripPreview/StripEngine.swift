// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The Rust strip model (`maki-strip`) as a child process. The layout is
// decided there, never here (plan D2); this only sends commands and
// reads back frames.

import CoreGraphics
import Foundation

struct StripState {
    var frames: [(id: Int, rect: CGRect)] = []
    var focus: Int?
}

final class StripEngine {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var pending = ""

    init?(executable: URL) {
        process.executableURL = executable
        process.standardInput = input
        process.standardOutput = output
        guard (try? process.run()) != nil else { return nil }
    }

    deinit {
        process.terminate()
    }

    /// Send one command and read the state it produced.
    func send(_ command: String) -> Result<StripState, StripError> {
        input.fileHandleForWriting.write(Data((command + "\n").utf8))
        var state = StripState()
        while let line = readLine() {
            if line == "end" { return .success(state) }
            if line.hasPrefix("error ") { _ = readLine(); return .failure(.model(String(line.dropFirst(6)))) }
            Self.parse(line, into: &state)
        }
        return .failure(.exited)
    }

    static func parse(_ line: String, into state: inout StripState) {
        let words = line.split(separator: " ")
        if words.first == "frame", words.count == 6 {
            let num = words.dropFirst().compactMap { Double($0) }
            guard num.count == 5 else { return }
            state.frames.append((Int(num[0]), CGRect(x: num[1], y: num[2], width: num[3], height: num[4])))
        } else if words.first == "focus", words.count == 2 {
            state.focus = Int(words[1])
        }
    }

    private func readLine() -> String? {
        while !pending.contains("\n") {
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { return nil }
            pending += String(bytes: chunk, encoding: .utf8) ?? ""
        }
        let parts = pending.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        pending = parts.count > 1 ? String(parts[1]) : ""
        return String(parts[0])
    }
}

enum StripError: Error, CustomStringConvertible {
    case model(String)
    case exited

    var description: String {
        switch self {
        case .model(let message): "model refused: \(message)"
        case .exited: "maki-strip exited"
        }
    }
}
