// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The recovery journal (plan P1.14): written before anything moves, read
// by the next Makiniri when the last one ended without putting windows
// back, matched without guessing. The window tests crash a session for
// real (SIGKILL) and in process, on fixture windows only.

import AppKit
import FixtureKit
@testable import MakiniriHost
@testable import Tiling
import Testing

@MainActor struct JournalTests {
    let original = CGRect(x: 10, y: 20, width: 300, height: 200)
    let left = CGRect(x: 500, y: 40, width: 600, height: 700)
    var entry: Journal.Entry { Journal.Entry(pid: 7, app: "com.example.a", original: original, places: [left]) }

    @Test func theStateDirectoryIsTheEnvironmentsOrApplicationSupport() {
        #expect(JournalStore.directory(["MAKINIRI_STATE": "/tmp/state"]).path == "/tmp/state")
        #expect(JournalStore.directory([:]).path.hasSuffix("/Library/Application Support/Makiniri"))
        #expect(TileOptions.defaultState == JournalStore.directory(ProcessInfo.processInfo.environment))
    }

    @Test func aJournalKeepsItsPreviousGenerationAndRefusesWhatItCannotRead() throws {
        let store = JournalStore(directory: Scratch.state())
        defer { try? FileManager.default.removeItem(at: store.directory) }
        #expect(store.read() == .none)
        let first = Journal(windows: [entry])
        try store.write(first)
        let mode = try FileManager.default.attributesOfItem(atPath: store.directory.path)[.posixPermissions]
        #expect(mode as? Int == 0o700, "a private directory")
        #expect(store.read() == .journal(first))
        try store.write(Journal())
        #expect(store.read() == .journal(Journal()))
        try Data("{\"schema".utf8).write(to: store.current)
        #expect(store.read() == .journal(first), "a damaged generation falls back to the one before")
        try Data("x".utf8).write(to: store.previous)
        #expect(store.read() == .unreadable("the recovery journal is damaged"))
        store.putAside()
        #expect(store.read() == .none && FileManager.default.fileExists(atPath: store.setAside.path))
        var newer = first
        newer.schema = Journal.schema + 1
        try store.write(newer)
        #expect(store.read() == .unreadable("the recovery journal is from another version of Makiniri"))
        store.clear()
        #expect(store.read() == .none)
        let nowhere = JournalStore(directory: URL(fileURLWithPath: "/dev/null/x"))
        #expect(throws: (any Error).self) { try nowhere.write(first) }
    }

    @Test func oneSessionHoldsTheClaimAndNothingIsRecordedWithoutIt() throws {
        let store = JournalStore(directory: Scratch.state())
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let claim = try #require(JournalClaim.take(store))
        #expect(JournalClaim.take(store) == nil, "a second Makiniri is refused")
        #expect(TileApp.claim(store.directory).map { _ in "" } == .failure(
            Refusal(description: "Another Makiniri is tiling; stop it first")))
        try claim.record(Journal(windows: [entry]))
        try FileManager.default.removeItem(at: store.current)
        try claim.record(Journal(windows: [entry]))
        #expect(!FileManager.default.fileExists(atPath: store.current.path), "an unchanged journal is not rewritten")
        claim.release()
        claim.release()
        claim.finish()
        #expect(throws: CocoaError.self) { try claim.record(Journal()) }
        let next = try #require(JournalClaim.take(store))
        try next.record(Journal(windows: [entry]))
        next.finish()
        #expect(store.read() == .none && !next.isHeld)
        #expect(JournalClaim.take(JournalStore(directory: URL(fileURLWithPath: "/dev/null/x"))) == nil)
    }

    @Test func recoveryPutsBackOnlyWhatIsCertain() {
        typealias Lost = Recovery.Lost
        let there = Recovery.Seen(pid: 7, app: "com.example.a", frame: left.offsetBy(dx: 1, dy: -1))
        let back = Recovery.Plan(moves: [Recovery.Move(window: 0, target: original)])
        #expect(Recovery.plan([entry], among: [there]) == back, "a point off is still there")
        let narrow = Recovery.Seen(pid: 7, app: "com.example.a", frame: CGRect(x: 500, y: 40, width: 400, height: 700))
        #expect(Recovery.plan([entry], among: [narrow]) == back, "an app may refuse a width, not a position")
        #expect(Recovery.plan([entry], among: [narrow, there]).moves == [Recovery.Move(window: 1, target: original)])
        #expect(Recovery.plan([entry], among: [there, there]).lost
                    == [Lost(app: "com.example.a", reason: "2 windows are where it was left; not guessing")])
        #expect(Recovery.plan([entry, entry], among: [there]).lost
                    == Array(repeating: Lost(app: "com.example.a", reason: "two records name one window; not guessing"),
                             count: 2))
        let moved = Recovery.Seen(pid: 7, app: "com.example.a", frame: original)
        #expect(Recovery.plan([entry], among: [moved]).lost
                    == [Lost(app: "com.example.a", reason: "no window is where it was left")])
        let reused = Recovery.Seen(pid: 7, app: "com.example.b", frame: left)
        #expect(Recovery.plan([entry], among: [reused]).lost
                    == [Lost(app: "com.example.a", reason: "its app has quit")], "a reused pid is another app")
        #expect(Recovery.Outcome(lost: [Lost(app: "com.example.a", reason: "its app has quit")]).lines
                    == ["Makiniri: left a window of com.example.a where it is: its app has quit"])
    }

    /// A pid names a process only while it runs: a later process given the
    /// same pid, even of the same app, is not the one the journal names.
    /// A journal from the withdrawn 0.0.1 pre-release has no start time and is matched by pid
    /// and app, as it was written to be.
    @Test func recoveryKnowsTheProcessNotJustItsPid() throws {
        var then = entry
        then.started = 1_000
        let same = Recovery.Seen(pid: 7, started: 1_000, app: "com.example.a", frame: left)
        let again = Recovery.Seen(pid: 7, started: 2_000, app: "com.example.a", frame: left)
        #expect(Recovery.plan([then], among: [same]).moves == [Recovery.Move(window: 0, target: original)])
        #expect(Recovery.plan([then], among: [again])
                    == Recovery.Plan(lost: [Recovery.Lost(app: "com.example.a",
                                                          reason: "its app has quit and opened again")]))
        #expect(Recovery.plan([then], among: [again, same]).moves == [Recovery.Move(window: 1, target: original)])
        #expect(Recovery.plan([entry], among: [again]).moves == [Recovery.Move(window: 0, target: original)])
        // A journal from the withdrawn 0.0.1 pre-release is one written with no start time.
        let old = try JSONEncoder().encode(Journal(windows: [entry]))
        #expect(String(bytes: old, encoding: .utf8)?.contains("started") == false)
        #expect(try JSONDecoder().decode(Journal.self, from: old).windows == [entry])
        let written = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(Journal(windows: [then])))
        #expect(written.windows == [then])
    }

    @Test func theWordsAroundRecoveryNameAppsNotWindows() throws {
        #expect(StripError.journal("disk full").description == "cannot write the recovery journal: disk full")
        #expect(RealWindows.app(of: -1) == "-")
        let named = try #require(NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier != nil })
        #expect(RealWindows.app(of: named.processIdentifier) == named.bundleIdentifier)
        #expect(HostDelegate.tilingTitle(count: 2, recovered: 0) == "Tiling 2 windows")
        #expect(HostDelegate.tilingTitle(count: 2, recovered: 1) == "Tiling 2 windows; put back 1 left from before")
    }
}

extension WindowTests {
    private func frames(_ names: [FixtureName]) -> [String?] {
        names.map { Fixtures.request("frame", $0) }
    }

    private func pid(_ name: FixtureName) throws -> pid_t {
        try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
    }

    /// A session that dies without restoring: its journal stays, its lock
    /// goes. The next rescue puts every window back, then finds nothing.
    @Test func aCrashedSessionsWindowsComeBackFromItsJournal() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let before = frames([.a, .b])
        let pids = try [pid(.a), pid(.b)]
        let options = TileOptions(pids: pids, state: Scratch.state())
        defer { try? FileManager.default.removeItem(at: options.state) }
        let claim = try #require(JournalClaim.take(JournalStore(directory: options.state)))
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, journal: claim)
        #expect(throws: Never.self) { try tiler.start(viewport: Screens.area).get() }
        try drain(tiler)
        #expect(frames([.a, .b]) != before)
        guard case .journal(let journal) = claim.store.read() else {
            Issue.record("no journal written")
            return
        }
        #expect(journal.windows.map(\.pid).sorted() == pids.sorted())
        #expect(try !String(contentsOf: claim.store.current, encoding: .utf8).contains("Fixture"), "no titles")
        claim.release() // the process died here

        let held = try #require(JournalClaim.take(claim.store))
        #expect(TileApp.rescue(options) == Recovery.Outcome(), "a journal another Makiniri holds is left to it")
        held.release()
        #expect(TileApp.rescue(options) == Recovery.Outcome(restored: 2))
        #expect(frames([.a, .b]) == before)
        #expect(TileApp.rescue(options) == Recovery.Outcome(), "a second rescue moves nothing")

        try Data("{".utf8).write(to: claim.store.current)
        #expect(TileApp.rescue(options).lost == [Recovery.Lost(app: "-", reason: "the recovery journal is damaged")])
        #expect(FileManager.default.fileExists(atPath: claim.store.setAside.path))
    }

    /// Starting puts back first what a crash left, and lists what it
    /// cannot place; the session's lock refuses a second tiler, and a
    /// start that fails lets the lock go.
    @Test func startingPutsBackWhatACrashLeftAndHoldsTheLock() throws {
        let fixture = try Fixtures.launch(.c)
        defer { Fixtures.finish(.c, fixture) }
        let before = frames([.c])
        let pid = try pid(.c)
        let window = try #require(RealWindows.candidates(pids: [pid], within: .infinite).first)
        let options = TileOptions(pids: [pid], state: Scratch.state())
        defer { try? FileManager.default.removeItem(at: options.state) }
        let store = JournalStore(directory: options.state)
        let left = CGRect(x: Screens.area.minX + 40, y: Screens.area.minY + 40, width: 420, height: 300)
        AXWindows.place(window.element, at: left)
        try store.write(Journal(windows: [
            Journal.Entry(pid: pid, app: RealWindows.app(of: pid), original: window.frame, places: [left]),
            Journal.Entry(pid: 99_999_999, app: "com.example.gone", original: .zero, places: [.zero]),
        ]))
        let strip = URL(fileURLWithPath: Binaries.strip)
        let controller = TilingController(strip: strip, options: options) { _ in }
        #expect(controller.start(trusted: true) == nil)
        #expect(controller.recoveredCount == 1)
        let second = TilingController(strip: strip, options: options) { _ in }
        #expect(second.start(trusted: true) == "Another Makiniri is tiling; stop it first")
        controller.stop()
        #expect(frames([.c]) == before)
        #expect(store.read() == .none)

        let broken = TilingController(strip: URL(fileURLWithPath: "/nonexistent/strip"), options: options) { _ in }
        #expect(broken.start(trusted: true)?.hasPrefix("cannot start") == true)
        let free = try #require(JournalClaim.take(store), "a failed start lets the lock go")
        free.release()
    }

    /// A window the journal cannot place is listed with the reason, and
    /// still brought on screen.
    @Test func aWindowTheJournalCannotPlaceIsStillBroughtOnScreen() throws {
        let fixture = try Fixtures.launch(.b)
        defer { Fixtures.finish(.b, fixture) }
        let pid = try pid(.b)
        let window = try #require(RealWindows.candidates(pids: [pid], within: .infinite).first)
        AXWindows.place(window.element, at: CGRect(x: -3000, y: 200, width: 400, height: 292))
        let store = JournalStore(directory: Scratch.state())
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let elsewhere = CGRect(x: 100, y: 100, width: 400, height: 292)
        try store.write(Journal(windows: [
            Journal.Entry(pid: pid, app: RealWindows.app(of: pid), original: .zero, places: [elsewhere]),
        ]))
        let lost = Recovery.Lost(app: RealWindows.app(of: pid), reason: "no window is where it was left")
        #expect(TileApp.recover(from: store) == Recovery.Outcome(restored: 1, lost: [lost]))
        let back = try #require(AXWindows.frame(of: window.element))
        #expect(Rescue.visibleFraction(of: back, on: Screens.all) == 1)
    }

    /// No record, no move: a journal that cannot be written stops tiling
    /// before any window moves.
    @Test func aJournalThatCannotBeWrittenMovesNothing() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.finish(.a, fixture) }
        let before = frames([.a])
        let pids = [try pid(.a)]
        let store = JournalStore(directory: Scratch.state())
        let claim = try #require(JournalClaim.take(store))
        chmod(store.directory.path, 0o500)
        defer {
            chmod(store.directory.path, 0o700)
            try? FileManager.default.removeItem(at: store.directory)
        }
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { nil }, journal: claim)
        #expect(throws: StripError.self) { try tiler.start(viewport: Screens.area).get() }
        #expect(frames([.a]) == before)
        claim.release()
    }

    /// The real thing: the tiling binary killed with SIGKILL, then
    /// `--rescue` from a new process.
    @Test func aKilledTilerIsUndoneByTheNextRescue() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let before = frames([.a, .b])
        let only = try ["--pid", String(pid(.a)), "--pid", String(pid(.b))]
        let state = Scratch.state()
        defer { try? FileManager.default.removeItem(at: state) }
        let env = ["MAKINIRI_STRIP": Binaries.strip, "MAKINIRI_STATE": state.path]
        let running = Process()
        running.executableURL = URL(fileURLWithPath: Binaries.path("Makiniri"))
        running.arguments = ["--tile"] + only
        running.environment = ProcessInfo.processInfo.environment.merging(env) { $1 }
        let out = Pipe()
        running.standardOutput = out
        try running.run()
        var log = ""
        try wait("the tiler is ready") {
            log += Child.text(out.fileHandleForReading.availableData)
            return log.contains("Makiniri: tiling 2 windows")
        }
        usleep(700_000) // the glide ends, and a poll runs
        kill(running.processIdentifier, SIGKILL)
        #expect(running.end(), "the tiler is gone")
        #expect(frames([.a, .b]) != before, "a killed tiler restores nothing itself")
        let rescue = Child.run(Binaries.path("Makiniri"), ["--rescue"] + only, env: env)
        #expect(rescue.stdout == "Makiniri: brought back 2 window(s)\n")
        #expect(frames([.a, .b]) == before)
    }
}
