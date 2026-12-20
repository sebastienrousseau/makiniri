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

    /// D19: a raise is answered off the main thread; if the focus moved
    /// on before it was, its app is not brought forward, so a busy app
    /// never takes the focus back from the person.
    @Test func aRaiseAnsweredAfterTheFocusMovedBringsNoAppForward() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil })
        defer { _ = tiler.restoreAll() }
        var activated: [pid_t] = []
        tiler.activate = { activated.append($0) }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let focus = try #require(tiler.focus.flatMap { tiler.tiled[$0] })
        let other = try #require(tiler.tiled.values.first { !CFEqual($0.element, focus.element) })
        #expect(activated == [focus.pid], "the focused window's raise, answered, brings its app forward")
        activated.removeAll()
        for window in [other, focus] {
            let raise = AXJob(pid: window.pid, element: window.element, work: .raise, lane: .urgent, window: window.id)
            tiler.delivered(AXOutcome(job: raise, result: .done, waited: 0, took: 0))
        }
        #expect(activated == [focus.pid], "the raise of a window no longer focused brings nothing forward")
    }

    /// The tiler's writes leave the main thread: an action while one app
    /// does not answer returns at once, and the stalled app's windows
    /// still go where the plan says once it answers again.
    @Test func anActionWhileAnAppStallsDoesNotWaitForIt() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil })
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        // Widening the first column moves A's window: A is the one stalled.
        #expect(Fixtures.request("stall 3000", .a) == "stalling 3000")
        usleep(100_000)
        let started = DispatchTime.now().uptimeNanoseconds
        #expect(throws: Never.self) { try tiler.perform("share 0.6 0").get() }
        let took = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9
        #expect(took < 0.2, "the keys wait for no app: \(took) s")
        try wait("A to answer again", seconds: 10) { Fixtures.request("ping", .a) != nil }
        // The write A did not answer in time is written again by the next
        // poll: the resize after a busy move was never sent.
        try drain(tiler)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        let windows = tiler.tiled.sorted { $0.key < $1.key }.map(\.value.element)
        try wait("both where the plan says", seconds: 5) {
            zip(windows, tiler.layout.windows).allSatisfy { element, planned in
                guard let shown = AXWindows.frame(of: element) else { return false }
                return abs(shown.minX - planned.minX) < 2 && abs(shown.width - planned.width) < 2
            }
        }
    }

    /// A window let go while it glides (closed, or its app stuck) is not
    /// written to again: the glide carries on to its end, but its writes
    /// for a window no longer tiled are dropped, never queued.
    @Test func aGlideNeverWritesToAWindowLetGo() throws {
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { [] }, focused: { nil })
        let writer = tiler.glideWriter()
        let element = AXUIElementCreateApplication(getpid())
        writer.place(element, CGRect(x: 0, y: 0, width: 10, height: 10))
        writer.move(element, CGPoint(x: 5, y: 5))
        #expect(tiler.executor.isIdle, "nothing queued for a window not tiled")
    }

    /// A glide's writes leave the main thread too: while one app does not
    /// answer, a swap and its glide never wait for it, and its window
    /// still ends where the plan says once it answers again.
    @Test func aGlideWhileAnAppStallsDoesNotWaitForIt() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, animate: true, budget: 1)
        tiler.reduceMotion = { false }
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        #expect(Fixtures.request("stall 3000", .a) == "stalling 3000")
        usleep(100_000)
        let started = DispatchTime.now().uptimeNanoseconds
        #expect(throws: Never.self) { try tiler.perform("move-left").get() } // the columns swap and glide
        RunLoop.main.run(until: Date().addingTimeInterval(Motion.duration * 2))
        let took = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9
        #expect(tiler.motion?.isRunning == false, "the glide ran its course")
        #expect(took < Motion.duration * 2 + 0.1, "the glide waits for no app: \(took) s")
        try wait("A to answer again", seconds: 10) { Fixtures.request("ping", .a) != nil }
        try drain(tiler)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        // Swapped, so each window is checked against its own frame.
        try wait("both where the plan says", seconds: 5) {
            tiler.tiled.allSatisfy { id, window in
                guard let shown = AXWindows.frame(of: window.element), let planned = tiler.placed[id] else {
                    return false
                }
                return abs(shown.minX - planned.minX) < 2 && abs(shown.width - planned.width) < 2
            }
        }
    }

    /// F18 with the executor: a window whose write waits in the queue
    /// (behind its app's other windows, each answered slowly) still reads
    /// back its old frame. However long it waits, beyond the second an
    /// app is given to take a size late, that frame answers a plan that
    /// is gone and is never taken for the person's resize.
    @Test func aFrameReadBeforeItsWriteLandsIsNotThePersons() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        var held: (element: AXUIElement, frame: CGRect)?
        let tiler = Tiler(engine: engine, discover: {
            RealWindows.candidates(pids: pids, within: .infinite).map { candidate in
                guard let held, CFEqual(held.element, candidate.element) else { return candidate }
                return Candidate(pid: candidate.pid, started: candidate.started, element: candidate.element,
                                 frame: held.frame)
            }
        }, focused: { nil })
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let first = try #require(tiler.tiled[0]?.element)
        let old = try #require(AXWindows.frame(of: first))
        #expect(throws: Never.self) { try tiler.perform("share 0.75 0").get() }
        let planned = tiler.layout.windows[0].width
        #expect(abs(planned - old.width) > 50)
        // The run loop has not run: no answer is back, so no write has
        // landed as far as the tiler knows, and the old frame is read.
        held = (first, old)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        usleep(1_100_000)
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(abs(tiler.layout.windows[0].width - planned) < 1, "the plan's width, not the old one")
        held = nil
        try drain(tiler)
    }

    /// A focus key raises its window off the main thread. Until that raise
    /// is answered macOS still names the window before it, and a poll in
    /// between must not take that as the person going back to it.
    @Test func macOSFocusIsNotHeardWhileARaiseIsOnItsWay() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        var said: AXUIElement?
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { said })
        defer { _ = tiler.restoreAll() }
        tiler.activate = { _ in }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let before = try #require(tiler.focus)
        said = tiler.tiled[before]?.element
        #expect(throws: Never.self) { try tiler.perform(before == 0 ? "focus-right" : "focus-left").get() }
        let chosen = try #require(tiler.focus)
        #expect(chosen != before)
        // No run loop yet: the raise is not answered, and macOS lags.
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.focus == chosen, "the key's choice holds")
        try drain(tiler)
        // Answered: macOS is heard again.
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.focus == before, "a click elsewhere still moves the focus")
    }

    /// A pid names a process only while it runs. A window listed for a
    /// later process given the same pid (its handle the same to macOS) is
    /// a new window, with a new id; the old one is let go, and a result
    /// still coming back for it never reaches the new one (P1.4).
    @Test func aWindowOfALaterProcessWithTheSamePidIsANewWindow() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        var later = false
        let tiler = Tiler(engine: engine, discover: {
            RealWindows.candidates(pids: pids, within: .infinite).map { found in
                guard later && found.pid == pids[0] else { return found }
                return Candidate(pid: found.pid, started: found.started + 1, element: found.element, frame: found.frame)
            }
        }, focused: { nil })
        defer { _ = tiler.restoreAll() }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        let old = try #require(tiler.tiled.values.first { $0.pid == pids[0] })
        #expect(old.started == RealWindows.started(pids[0]) && old.started > 0)
        later = true
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        let new = try #require(tiler.tiled.values.first { $0.pid == pids[0] })
        #expect(tiler.tiled[old.id] == nil && new.id != old.id && new.started == old.started + 1)
        #expect(tiler.tiled.count == 2 && tiler.layout.windows.count == 2)
        // A write for the old window, answered late, says nothing of the new.
        tiler.delivered(AXOutcome(job: AXJob(pid: old.pid, element: old.element, work: .place(.zero), lane: .layout,
                                             window: old.id), result: .busy, waited: 0, took: 0))
        #expect(tiler.owed.isEmpty)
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
