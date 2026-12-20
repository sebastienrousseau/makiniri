// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Makiniri's IPC, as `niri msg` speaks to niri: a Unix socket, readable
// and writable by this user only (0600, in the private state folder or
// at MAKINIRI_SOCKET), taking one request line and replying with lines
// ending in `end`. `event-stream` keeps the connection and is sent a line
// at every layout change, for status bars. Connections are accepted and
// each request read off the main thread with a 5 s bound, so a client
// that never writes holds up nothing; the answer is made on the main
// actor, where the layout lives, handed over on the main run loop (as
// the AX executor hands over its results) so a modal loop still serves it.
// A connection from another user is closed unread (`getpeereid`); at
// most `maxStreams` streams are open, each starting with the layout now,
// so nothing between subscribing and the first change is missed.
//
// Data: the listening socket, its dispatch source, and the open streams.

import Darwin
import FixtureKit
import Foundation
import Synchronization

@MainActor
final class Control {
    /// Where the socket is: MAKINIRI_SOCKET, else `control.sock` in the
    /// state folder.
    nonisolated static func path(state: URL, environment: [String: String]) -> String {
        environment["MAKINIRI_SOCKET"] ?? state.appendingPathComponent("control.sock").path
    }

    let path: String
    private let listener: Int32
    private let source: DispatchSourceRead
    private let answer: (String) -> [String]
    private(set) var streams: [Int32] = []
    /// Connections accepted so far, read off the main thread.
    nonisolated let accepted = Atomic<Int>(0)
    /// Event streams open at once, at most.
    static let maxStreams = 16

    /// Listen at `path`; nil when the socket cannot be made there.
    init?(path: String, answer: @escaping (String) -> [String]) {
        guard let listener = LineSocket.listen(at: path) else { return nil }
        self.path = path
        self.listener = listener
        self.answer = answer
        source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: Self.queue)
        source.setEventHandler(handler: Self.acceptor(listener, control: self))
        source.resume()
    }

    /// Accept one connection and read its request, off the main thread,
    /// then hand both to `serve` on the main run loop.
    private nonisolated static func acceptor(_ listener: Int32, control: Control) -> @Sendable () -> Void {
        { [weak control] in
            // A failed accept (-1) reads nothing and is closed like a
            // client that never wrote.
            let client = Darwin.accept(listener, nil, nil)
            LineSocket.bound(client)
            control?.accepted.add(1, ordering: .relaxed)
            DispatchQueue.global().async {
                let line = admitted(client).flatMap(LineSocket.readLine)
                CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
                    MainActor.assumeIsolated { control?.serve(client, line) ?? refuse(client) }
                }
                CFRunLoopWakeUp(CFRunLoopGetMain())
            }
        }
    }

    private nonisolated static let queue = DispatchQueue(label: "makiniri.control")

    /// `client` when it is a connection from this user, else nil: the
    /// socket's 0600 mode is the first check, this the second.
    nonisolated static func admitted(_ client: Int32) -> Int32? {
        var uid = uid_t.max
        var gid = gid_t.max
        return getpeereid(client, &uid, &gid) == 0 && uid == getuid() ? client : nil
    }

    /// A request that arrived as tiling stopped: closed unanswered.
    private nonisolated static func refuse(_ client: Int32) {
        close(client)
    }

    /// Answer one request, or keep the connection for the event stream.
    func serve(_ client: Int32, _ line: String?) {
        guard let line else {
            close(client)
            return
        }
        if line == "event-stream", streams.count < Self.maxStreams {
            // Never wait on a subscriber: a write its queue (the socket's
            // buffer) cannot take whole fails at once, and it is dropped.
            _ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) | O_NONBLOCK)
            if answer(line).allSatisfy({ Self.send($0, to: client) }) {
                streams.append(client)
            } else {
                close(client)
            }
            return
        }
        let lines = line == "event-stream" ? [ControlCode.busy.line("\(Self.maxStreams) event streams are open")]
            : answer(line)
        // Sent off the main thread: a client that does not read its reply
        // waits out its own 5 s bound there, never holding up keys.
        let reply = (lines + ["end"]).joined(separator: "\n") + "\n"
        DispatchQueue.global().async {
            LineSocket.write(client, reply)
            close(client)
        }
    }

    /// Send `line` to every event stream; one that is gone, or too far
    /// behind to take the line whole, is dropped.
    func publish(_ line: String) {
        streams = streams.filter { client in
            if Self.send(line, to: client) { return true }
            close(client)
            return false
        }
    }

    /// Whether `line` went to `client` whole, at once.
    private static func send(_ line: String, to client: Int32) -> Bool {
        let bytes = Array((line + "\n").utf8)
        return bytes.withUnsafeBufferPointer { Darwin.write(client, $0.baseAddress, $0.count) } == bytes.count
    }

    /// Stop listening, end every stream, and take the socket away.
    func stop() {
        source.cancel()
        close(listener)
        streams.forEach { close($0) }
        streams.removeAll()
        unlink(path)
    }
}
