// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The Rust strip model (`makiniri-strip`) as a child process. The layout is
// decided there, never here (plan D2); this only sends commands and
// reads back frames.

import CoreGraphics
import Foundation

/// A tabbed column in a reply: the window showing, the tab count, and the
/// showing tab's place from 0.
struct Tabs {
    let id: Int
    let count: Int
    let index: Int
}

/// A window's place for the overview: display, workspace and column,
/// each from 0.
struct Place: Equatable {
    let display: Int
    let workspace: Int
    let column: Int
    let id: Int
}

struct StripState {
    var frames: [(id: Int, rect: CGRect)] = []
    /// Windows on workspaces not shown, each with its display's index.
    var hidden: [(id: Int, display: Int)] = []
    /// Each tabbed column shown.
    var tabs: [Tabs] = []
    /// Every window's place, after `overview` only.
    var places: [Place] = []
    /// Windows a frame read back found off their place, to put back once.
    var snaps: [Int] = []
    var focus: Int?
    /// The plan's revision: frames read back are stamped with the one
    /// last written, so the model never judges one against a newer plan
    /// (plan P1.4, F18).
    var revision: UInt64?
    /// The focused column's place from 0 and how many columns the
    /// focused display's strip has: far columns are parked and framed by
    /// no line (P0.6).
    var column: ColumnPlace?
    /// The focused display's shown workspace from 0, and how many it has.
    var workspace: ColumnPlace?
}

final class StripEngine {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var pending = Data()
    /// How long one command may take, the engine's start included on a
    /// slow, cold Mac; the model answers in microseconds.
    static let patience: UInt64 = 2_000_000_000
    private var hung = false

    /// `arguments` go to the model, such as `--record FILE` (P1.11).
    init?(executable: URL, arguments: [String] = []) {
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = input
        process.standardOutput = output
        // A write to an engine that has exited fails with EPIPE instead
        // of raising SIGPIPE, which would end the whole process.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        guard (try? process.run()) != nil else { return nil }
    }

    deinit {
        // A failed init leaves a process that never ran; terminating it
        // raises an Objective-C exception.
        if process.isRunning { process.terminate() }
    }

    /// Send one command and read the state it produced.
    func send(_ command: String) -> Result<StripState, StripError> {
        // A throwing write: an engine that has exited is an error here,
        // never a SIGPIPE that ends the preview.
        guard (try? input.fileHandleForWriting.write(contentsOf: Data((command + "\n").utf8))) != nil else {
            return .failure(.exited)
        }
        var state = StripState()
        hung = false
        let deadline = DispatchTime.now().uptimeNanoseconds + Self.patience
        while let line = readLine(by: deadline) {
            if line == "end" { return .success(state) }
            if line.hasPrefix("error ") {
                _ = readLine(by: deadline)
                return .failure(.model(String(line.dropFirst(6))))
            }
            Self.parse(line, into: &state)
        }
        return .failure(hung ? .hung : .exited)
    }

    static func parse(_ line: String, into state: inout StripState) {
        let words = line.split(separator: " ")
        guard let kind = words.first else { return }
        if kind == "frame", words.count == 6 {
            let num = words.dropFirst().compactMap { Double($0) }
            guard num.count == 5 else { return }
            state.frames.append((Int(num[0]), CGRect(x: num[1], y: num[2], width: num[3], height: num[4])))
        } else if kind == "focus", words.count == 2 {
            state.focus = Int(words[1])
        } else if kind == "workspace", words.count == 4, let index = Int(words[1]), let count = Int(words[2]) {
            state.workspace = ColumnPlace(index: index, count: count, name: String(words[3]))
        } else if kind == "revision", words.count == 2, let revision = UInt64(words[1]) {
            state.revision = revision
        } else {
            let num = words.dropFirst().compactMap { Int($0) }
            if num.count == words.count - 1 { counted(kind, num, into: &state) }
        }
    }

    /// The lines of whole numbers only, each by its kind and length.
    private static func counted(_ kind: Substring, _ num: [Int], into state: inout StripState) {
        switch (kind, num.count) {
        case ("hidden", 2): state.hidden.append((num[0], num[1]))
        case ("tabs", 3): state.tabs.append(Tabs(id: num[0], count: num[1], index: num[2]))
        case ("snap", 1): state.snaps.append(num[0])
        case ("column", 2): state.column = ColumnPlace(index: num[0], count: num[1])
        case ("workspace", 2): state.workspace = ColumnPlace(index: num[0], count: num[1])
        case ("place", 4): state.places.append(Place(display: num[0], workspace: num[1], column: num[2], id: num[3]))
        default: break
        }
    }

    /// The next line from the engine, or nil once it has exited, sent a
    /// line that is not UTF-8 (the model writes ASCII only), or let
    /// `deadline` pass, when it is stopped (`hung`). One call per chunk
    /// the pipe delivers, so the depth stays small.
    private func readLine(by deadline: UInt64) -> String? {
        if let end = pending.firstIndex(of: UInt8(ascii: "\n")) {
            defer { pending.removeSubrange(...end) }
            return String(bytes: pending[..<end], encoding: .utf8)
        }
        guard Self.wait(output.fileHandleForReading.fileDescriptor, until: deadline) else {
            hung = true
            process.terminate()
            return nil
        }
        let chunk = output.fileHandleForReading.availableData
        if chunk.isEmpty { return nil }
        pending += chunk
        return readLine(by: deadline)
    }

    /// Whether `fd` has something to read (or has closed) before
    /// `deadline`, a signal's interruption waited through.
    static func wait(_ fd: Int32, until deadline: UInt64) -> Bool {
        var ready = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        var got: Int32
        repeat {
            let left = deadline &- min(DispatchTime.now().uptimeNanoseconds, deadline)
            got = poll(&ready, 1, Int32(left / 1_000_000))
        } while got < 0 && errno == EINTR
        return got > 0
    }
}

enum StripError: Error, CustomStringConvertible {
    case model(String)
    case exited
    case hung
    /// The recovery journal could not be written, so nothing moved.
    case journal(String)

    var description: String {
        switch self {
        case .model(let message): "model refused: \(message)"
        case .exited: "makiniri-strip exited"
        case .hung: "makiniri-strip did not answer within 2 s"
        case .journal(let message): "cannot write the recovery journal: \(message)"
        }
    }
}
