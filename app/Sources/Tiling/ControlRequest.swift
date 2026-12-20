// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// One `Makiniri msg` request line: `[id=N] [if-revision=R] REQUEST...`.
// An id makes a request safe to send again: the reply to an id already
// answered is given again, and the request is not run twice (a toggle or
// a relative move, retried after a lost reply, happens once). An
// if-revision refuses a request made against a layout that has changed
// since. Errors carry a stable code before their text (P1.9).
//
// Data: the parsed request; the last `Replies.kept` replies by id, for
// the life of the tiling session.

import Foundation

/// The stable codes an `error` reply starts with.
enum ControlCode: String {
    case unknownRequest = "unknown-request"
    case badRequest = "bad-request"
    case denied
    case failed
    case superseded
    case busy

    /// `error CODE TEXT`.
    func line(_ text: String) -> String {
        "error \(rawValue) \(text)"
    }
}

struct ControlRequest: Equatable {
    var id: String?
    var ifRevision: UInt64?
    /// The request itself, options taken off.
    var words: [String]

    /// The request in `line`, or the error line saying what is wrong.
    static func parse(_ line: String) -> Result<ControlRequest, ControlFault> {
        var request = ControlRequest(words: line.split(separator: " ").map(String.init))
        while let word = request.words.first, let equals = word.firstIndex(of: "=") {
            let value = String(word[word.index(after: equals)...])
            switch word[..<equals] {
            case "id" where !value.isEmpty && value.count <= 64: request.id = value
            case "if-revision" where UInt64(value) != nil: request.ifRevision = UInt64(value)
            default: return .failure(ControlFault(code: .badRequest, text: "malformed option \(word)"))
            }
            request.words.removeFirst()
        }
        return .success(request)
    }
}

/// An error reply, as a value.
struct ControlFault: Error, Equatable {
    let code: ControlCode
    let text: String

    var line: String { code.line(text) }
}

/// The replies already given, by request id: a retry gets the same reply
/// and the request is not run again. Only the newest `kept` are held.
struct Replies {
    static let kept = 64
    private var stored: [String: (request: [String], lines: [String])] = [:]
    private var order: [String] = []

    /// The reply to request `id`: the one given before, or `make`'s,
    /// kept. The same id for another request is refused.
    mutating func reply(id: String, request: [String], make: () -> [String]) -> [String] {
        if let given = stored[id] {
            return given.request == request ? given.lines
                : [ControlCode.badRequest.line("id \(id) was used for another request")]
        }
        let lines = make()
        stored[id] = (request, lines)
        order.append(id)
        if order.count > Self.kept { stored[order.removeFirst()] = nil }
        return lines
    }
}
