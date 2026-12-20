// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// `Makiniri msg`, as `niri msg`: the socket, the client, and the answers
// on fixture windows. The server answers on the main actor, so each
// client here runs on another thread while the main run loop turns.

import AppKit
import Darwin
import FixtureKit
import Foundation
import Testing
@testable import Tiling

/// A socket path short enough for a Unix socket (104 bytes).
func shortSocket() -> String {
    FileManager.default.temporaryDirectory.appendingPathComponent("mk-\(UUID().uuidString.prefix(8)).sock").path
}

/// Send `words` from another thread; the reply lines and the status.
@MainActor
func ask(_ words: [String], at path: String, until: Double = 10) throws -> (lines: [String], status: Int32) {
    final class Box: @unchecked Sendable { var lines: [String] = []; var status: Int32?; let lock = NSLock() }
    let box = Box()
    DispatchQueue.global().async {
        var lines: [String] = []
        let status = ControlClient.send(words, to: path) { lines.append($0) }
        box.lock.withLock { (box.lines, box.status) = (lines, status) }
    }
    try pump("\(words.joined(separator: " ")) answered", seconds: until) { box.lock.withLock { box.status != nil } }
    return box.lock.withLock { (box.lines, box.status ?? -1) }
}

@MainActor @Suite struct ControlSocketTests {
    @Test func aRequestIsAnsweredAndAnErrorSaysSo() throws {
        let path = shortSocket()
        let control = try #require(Control(path: path) { line in
            line == "bad" ? ["error no"] : ["one \(line)", "two"]
        })
        defer { control.stop() }
        #expect(try ask(["windows"], at: path) == (["one windows", "two"], 0))
        #expect(try ask(["bad"], at: path) == (["error no"], 1))
        // A client that connects and sends nothing is let go.
        let silent = try #require(LineSocket.connect(to: path))
        Darwin.shutdown(silent, SHUT_WR)
        #expect(try ask(["windows"], at: path).status == 0, "and the next is answered")
        close(silent)
        control.stop()
        #expect(!FileManager.default.fileExists(atPath: path), "the socket goes with tiling")
        let gone = try ask(["windows"], at: path)
        #expect(gone.lines.first?.hasPrefix("error Makiniri is not tiling") == true && gone.status == 3)
        var usage: [String] = []
        #expect(ControlClient.send([], to: path) { usage.append($0) } == 2)
        #expect(usage.first?.contains("event-stream") == true)
        #expect(Control(path: "/no/such/folder/x.sock") { _ in [] } == nil)
        #expect(Control.path(state: URL(fileURLWithPath: "/s"), environment: [:]) == "/s/control.sock")
        #expect(Control.path(state: URL(fileURLWithPath: "/s"), environment: ["MAKINIRI_SOCKET": "/t"]) == "/t")
        // `Makiniri msg` with no request: the requests, and status 2.
        #expect(TileApp.run(arguments: ["Makiniri", "msg"], environment: ["MAKINIRI_SOCKET": path],
                            executable: "Makiniri").status == 2)
    }

    @Test func theEventStreamGetsEveryLayoutUntilTilingStops() throws {
        let path = shortSocket()
        let control = try #require(Control(path: path) { _ in [] })
        final class Box: @unchecked Sendable { var lines: [String] = []; var done = false; let lock = NSLock() }
        let box = Box()
        DispatchQueue.global().async {
            _ = ControlClient.send(["event-stream"], to: path) { line in box.lock.withLock { box.lines.append(line) } }
            box.lock.withLock { box.done = true }
        }
        try pump("the stream is open", seconds: 5) { control.streams.count == 1 }
        control.publish("layout 1 1 1 1 1")
        control.publish("layout 2 1 1 2 2")
        try pump("both lines arrive", seconds: 5) { box.lock.withLock { box.lines.count == 2 } }
        control.stop()
        try pump("the stream ends with tiling", seconds: 5) { box.lock.withLock { box.done } }
        #expect(box.lock.withLock { box.lines } == ["layout 1 1 1 1 1", "layout 2 1 1 2 2"])
    }

    @Test func aStreamThatHasGoneIsDropped() throws {
        let path = shortSocket()
        let control = try #require(Control(path: path) { _ in [] })
        defer { control.stop() }
        let client = try #require(LineSocket.connect(to: path))
        LineSocket.write(client, "event-stream\n")
        try pump("the stream is open", seconds: 5) { control.streams.count == 1 }
        close(client)
        control.publish("layout - 1 1 - -")
        #expect(control.streams.isEmpty)
    }

    /// A subscriber that stops reading is let go, and never holds up
    /// the main thread (where keys are handled) while it is.
    @Test func aSubscriberThatStopsReadingIsDroppedWithoutDelay() throws {
        let path = shortSocket()
        let control = try #require(Control(path: path) { _ in [] })
        defer { control.stop() }
        let slow = try #require(LineSocket.connect(to: path))
        defer { close(slow) }
        LineSocket.write(slow, "event-stream\n")
        try pump("the stream is open", seconds: 5) { control.streams.count == 1 }
        let line = "layout " + String(repeating: "9 ", count: 2000)
        let started = Date()
        for _ in 0..<2000 where !control.streams.isEmpty {
            control.publish(line)
        }
        #expect(control.streams.isEmpty, "dropped once its queue is full")
        #expect(Date().timeIntervalSince(started) < 0.5, "and quickly: \(Date().timeIntervalSince(started)) s")
    }

    /// A client that asks and never reads its (long) reply holds up no
    /// one: the next request is answered at once.
    @Test func aClientThatNeverReadsItsReplyHoldsUpNoOne() throws {
        let path = shortSocket()
        let long = (0..<4000).map { "window \($0) com.example.some-long-bundle-identifier 1 1 \($0) 0" }
        let control = try #require(Control(path: path) { line in line == "windows" ? long : ["ok"] })
        defer { control.stop() }
        let stuck = try #require(LineSocket.connect(to: path))
        defer { close(stuck) }
        let started = Date()
        LineSocket.write(stuck, "windows\n")
        try pump("its request is read", seconds: 5) { control.accepted.load(ordering: .relaxed) == 1 }
        #expect(try ask(["action", "focus-left"], at: path, until: 10) == (["ok"], 0))
        #expect(Date().timeIntervalSince(started) < 1, "answered in \(Date().timeIntervalSince(started)) s")
    }

    @Test func aRequestArrivingAsTilingStopsIsClosedUnanswered() throws {
        let path = shortSocket()
        var control = Control(path: path) { _ in ["never"] }
        let client = try #require(LineSocket.connect(to: path))
        defer { close(client) }
        try pump("accepted, its request not yet read", seconds: 5) {
            control?.accepted.load(ordering: .relaxed) == 1
        }
        control?.stop()
        control = nil
        LineSocket.write(client, "windows\n")
        // The main run loop turns until the request is handed over and
        // the connection closed.
        try pump("the request is closed", seconds: 5) {
            var ready = pollfd(fd: client, events: Int16(POLLIN), revents: 0)
            return poll(&ready, 1, 0) == 1
        }
        #expect(LineSocket.readLine(client) == nil, "closed, with no answer")
    }
}

extension WindowTests {
    @Test func makiniriMsgRunsActionsAndListsTheWindows() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        try wait("both windows listed") { pids.allSatisfy { !AXWindows.windows(of: $0).isEmpty } }
        var options = TileOptions(pids: pids, state: Scratch.state())
        options.control = shortSocket()
        let path = try #require(options.control)
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        #expect(controller.start(trusted: true) == nil && controller.windowCount == 2)
        defer { controller.stop() }

        let windows = try ask(["windows"], at: path)
        #expect(windows.status == 0 && windows.lines.count == 2, "\(windows)")
        #expect(windows.lines.allSatisfy { $0.hasPrefix("window ") && $0.split(separator: " ").count == 7 })
        let focused = try ask(["focused-window"], at: path).lines
        #expect(focused.count == 1 && focused[0].hasSuffix(" 1 1 2 1"), "the right column, focused: \(focused)")
        #expect(try ask(["workspaces"], at: path).lines == ["workspace 1 1"])

        #expect(try ask(["action", "focus-left"], at: path) == (["ok"], 0))
        #expect(try ask(["focused-window"], at: path).lines.first?.hasSuffix(" 1 1 1 1") == true)
        #expect(try ask(["action", "show-hotkey-overlay"], at: path) == (["ok"], 0))
        #expect(try ask(["action", "fly"], at: path).lines.first?.hasPrefix("error failed ") == true)
        #expect(try ask(["action", "open", "99"], at: path) == (["error denied open is the platform's own command"], 1))
        #expect(try ask(["action"], at: path) == (["error bad-request action needs a name"], 1))
        #expect(try ask(["bogus"], at: path).lines.first?.hasPrefix("error unknown-request") == true)
        #expect(try ask(["id=", "windows"], at: path) == (["error bad-request malformed option id="], 1))
        #expect(TileSession.event(TileLayout(), focused: nil, revision: 4) == "layout - 1 1 - - 4")
        #expect(TileSession.event(TileLayout(), focused: nil, revision: nil) == "layout - 1 1 - - -")

        // A request sent again under its id is not run again.
        #expect(try ask(["id=7", "action", "focus-right"], at: path) == (["id 7", "ok"], 0))
        #expect(try ask(["action", "focus-left"], at: path) == (["ok"], 0))
        #expect(try ask(["id=7", "action", "focus-right"], at: path) == (["id 7", "ok"], 0), "the first reply")
        #expect(try ask(["focused-window"], at: path).lines.first?.hasSuffix(" 1 1 1 1") == true, "still left")
        // A request made against a layout that has changed is refused.
        let now = try #require(try ask(["revision"], at: path).lines.first?.split(separator: " ").last)
        #expect(try ask(["if-revision=\(now)", "action", "move-right"], at: path) == (["ok"], 0))
        #expect(try ask(["if-revision=\(now)", "action", "move-left"], at: path).lines.first?
            .hasPrefix("error superseded the layout is at revision") == true)
        // A stream starts with the layout as it is.
        let stream = try #require(LineSocket.connect(to: path))
        defer { close(stream) }
        LineSocket.write(stream, "event-stream\n")
        try pump("the stream is open", seconds: 5) { controller.control?.streams.count == 1 }
        #expect(LineSocket.readLine(stream)?.hasPrefix("layout 0 1 1 2 2 ") == true)
        controller.stop()
        #expect(try ask(["windows"], at: path).status == 3, "no socket once tiling stops")
    }
}
