// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// P1.9 within the line protocol: options, stable error codes, replies
// kept by id, the peer check, the stream limit and the stream's first
// line.

import Darwin
import FixtureKit
import Foundation
import Testing
@testable import Tiling

@MainActor @Suite struct ControlRequestTests {
    @Test func optionsComeBeforeTheRequest() throws {
        #expect(try ControlRequest.parse("id=a7 if-revision=88 action focus-left").get()
                == ControlRequest(id: "a7", ifRevision: 88, words: ["action", "focus-left"]))
        #expect(try ControlRequest.parse("windows").get() == ControlRequest(words: ["windows"]))
        for bad in ["id= windows", "if-revision=x windows", "colour=red windows",
                    "id=\(String(repeating: "9", count: 65)) windows"] {
            let fault = ControlFault(code: .badRequest, text: "malformed option \(bad.split(separator: " ")[0])")
            #expect(ControlRequest.parse(bad) == .failure(fault), "\(bad)")
        }
        #expect(ControlCode.superseded.line("at 9") == "error superseded at 9")
    }

    @Test func aRetriedIdIsAnsweredOnceAndAnOldOneForgotten() {
        var replies = Replies()
        var runs = 0
        let run = { () -> [String] in runs += 1; return ["ok \(runs)"] }
        #expect(replies.reply(id: "1", request: ["action", "move-left"], make: run) == ["ok 1"])
        #expect(replies.reply(id: "1", request: ["action", "move-left"], make: run) == ["ok 1"], "not run again")
        #expect(replies.reply(id: "1", request: ["action", "move-right"], make: run)
                == ["error bad-request id 1 was used for another request"])
        #expect(runs == 1)
        for id in 2...Replies.kept + 1 { _ = replies.reply(id: "\(id)", request: [], make: run) }
        #expect(replies.reply(id: "1", request: ["action", "move-left"], make: run) == ["ok \(Replies.kept + 2)"],
                "past the newest \(Replies.kept), run as new")
    }

    @Test func onlyThisUsersConnectionsAreAdmitted() {
        var pair: [Int32] = [-1, -1]
        #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
        defer { pair.forEach { close($0) } }
        #expect(Control.admitted(pair[0]) == pair[0])
        #expect(Control.admitted(-1) == nil, "no peer to ask")
    }

    @Test func aStreamStartsWithTheLayoutNowAndTheirNumberIsBounded() throws {
        let path = shortSocket()
        let control = try #require(Control(path: path) { line in line == "event-stream" ? ["layout now"] : [] })
        defer { control.stop() }
        let first = try #require(LineSocket.connect(to: path))
        defer { close(first) }
        LineSocket.write(first, "event-stream\n")
        try pump("the stream is open", seconds: 5) { control.streams.count == 1 }
        #expect(LineSocket.readLine(first) == "layout now", "the layout before any change")
        var more: [Int32] = []
        defer { more.forEach { close($0) } }
        for _ in 1..<Control.maxStreams {
            let client = try #require(LineSocket.connect(to: path))
            LineSocket.write(client, "event-stream\n")
            more.append(client)
        }
        try pump("all are open", seconds: 5) { control.streams.count == Control.maxStreams }
        #expect(try ask(["event-stream"], at: path) == (["error busy 16 event streams are open"], 1))
        #expect(control.streams.count == Control.maxStreams)
    }

    @Test func aStreamThatCannotTakeItsFirstLineIsClosed() throws {
        let path = shortSocket()
        let huge = String(repeating: "9", count: 1 << 20) // more than any socket buffer takes at once
        let control = try #require(Control(path: path) { _ in [huge] })
        defer { control.stop() }
        let client = try #require(LineSocket.connect(to: path))
        defer { close(client) }
        LineSocket.write(client, "event-stream\n")
        try pump("served", seconds: 5) { control.accepted.load(ordering: .relaxed) == 1 }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        #expect(control.streams.isEmpty)
    }
}
