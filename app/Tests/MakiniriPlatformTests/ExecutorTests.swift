// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The AX executor (plan P1.4, F29, F30): a write to an app that does not
// answer is bounded by the timeout set on the window itself, and says
// what happened in a type, not a bare error code.

import AppKit
import ApplicationServices
import FixtureKit
import Foundation
import Testing
@testable import Tiling

extension WindowTests {
    /// A window carries the timeout however it was found (listed, under
    /// the pointer, focused), so a busy app holds a write for a quarter of
    /// a second. Without it macOS's own applies: 1.5 s a write on this Mac
    /// (2026-12-19), on the main thread.
    @Test func aWriteToABusyAppIsBoundedAndSaysSo() throws {
        let fixture = try Fixtures.launch(.b)
        defer { Fixtures.finish(.b, fixture) }
        let pid = try #require(Fixtures.request("pid", .b).flatMap { pid_t($0) })
        let window = try #require(RealWindows.candidates(pids: [pid], within: .infinite).first)
        #expect(AXWindows.place(window.element, at: CGRect(x: 240, y: 160, width: 500, height: 400)) == .done)
        // The same window as a drag finds it, and as the focus finds it,
        // with the fixture in front; each checked to be the fixture's, so
        // no other app's window is ever written to.
        AXWindows.raise(window.element, pid: pid)
        try pump("B is the active app") { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid }
        FrontApp.note(pid)
        let focused = AXWindows.focusedWindow()
        let frame = try #require(AXWindows.frame(of: window.element))
        let centre = CGPoint(x: frame.midX, y: frame.midY)
        #expect(Fixtures.request("front", .b) == "front")
        try pump("B is the top window at its centre") { AXWindows.owner(at: centre) == pid }
        let found = [("under the pointer", AXWindows.window(at: centre)), ("focused", focused)]
        let owned = found.compactMap { how, element in element.map { (how, $0) } }.filter { Self.owner($0.1) == pid }
        #expect(owned.count == 2, "both found and the fixture's: \(owned.map(\.0))")
        #expect(Fixtures.request("stall 5000", .b) == "stalling 5000")
        usleep(100_000)
        for (how, element) in [("listed", window.element)] + owned {
            let started = DispatchTime.now().uptimeNanoseconds
            let sent = AXWindows.writes[pid, default: 0]
            let busy = AXWindows.place(element, at: CGRect(x: 260, y: 160, width: 500, height: 400))
            #expect(AXWindows.writes[pid, default: 0] == sent + 1, "\(how): the size is not asked of a busy app")
            let took = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9
            #expect(busy == .busy, "\(how)")
            #expect(took < 1.0, "\(how): the window's own timeout, not macOS's: \(took) s")
        }
        try wait("B to answer again", seconds: 10) { Fixtures.request("ping", .b) != nil }
    }

    static func owner(_ element: AXUIElement) -> pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }

    @Test func eachAnswerHasItsOwnResult() {
        #expect(WriteResult(.success) == .done)
        #expect(WriteResult(.cannotComplete) == .busy)
        #expect(WriteResult(.invalidUIElement) == .gone)
        #expect(WriteResult(.attributeUnsupported) == .refused(.attributeUnsupported))
        #expect(WriteResult.refused(.attributeUnsupported).description == "refused AXError -25205")
        #expect([WriteResult.done, .busy, .gone].map(\.description) == ["done", "busy", "gone"])
    }
}
