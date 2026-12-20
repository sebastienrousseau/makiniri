// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Every wait in the window tests ends: a child that never exits and a
// socket that never answers each fail in seconds, naming themselves,
// so a stuck test fails CI instead of holding it to its 30-minute limit.

import Darwin
import FixtureKit
import Foundation
import Testing

@Suite struct BoundedWaitTests {
    @Test func aChildThatNeverExitsIsKilledAndNamed() {
        let started = Date()
        let child = Child.run("/bin/sleep", ["30"], seconds: 1)
        #expect(child.status == -2)
        #expect(child.stderr == "timed out after 1 s: sleep 30")
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test func aSocketThatNeverAnswersGivesNoReply() throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("makiniri-silent-\(getpid()).sock").path
        let listener = try #require(LineSocket.listen(at: path)) // accepts, never answers
        defer { close(listener); unlink(path) }
        let started = Date()
        #expect(LineSocket.request("ping", to: path) == nil)
        #expect(Date().timeIntervalSince(started) < 10)
    }

    /// A peer that hangs up before the line is written is a failed write,
    /// never a SIGPIPE: one ended the whole test run on CI.
    @Test func writingToAPeerThatHungUpIsAnErrorNotASignal() {
        var ends: [Int32] = [0, 0]
        #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &ends) == 0)
        defer { close(ends[0]) }
        LineSocket.bound(ends[0])
        close(ends[1])
        LineSocket.write(ends[0], "ping\n")
        #expect(errno == EPIPE)
    }
}
