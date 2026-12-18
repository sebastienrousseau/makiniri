// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Getting back to work while tiling (plan P1.14): pause, undo, release
// all, and Find Window's reveal and bring, through the menu as a person
// uses it. Fixture windows only (AGENTS.md rule 1).

import AppKit
import FixtureKit
@testable import MakiniriHost
@testable import Tiling
import Testing

@Suite @MainActor struct FoundWindowTests {
    @Test func windowsAreNamedByAppAndNumberedOnlyWhenAnAppHasMore() throws {
        let found = FoundWindow.list([4: "Safari", 1: "Terminal", 2: "Safari", 3: "Notes"])
        #expect(found.map(\.label) == ["Notes", "Safari 1", "Safari 2", "Terminal"])
        #expect(found.map(\.id) == [3, 2, 4, 1])
        #expect(FoundWindow.list([:]).isEmpty)
        #expect(FoundWindow.name(of: -1, app: "com.example.gone") == "com.example.gone")
        // A registered app (the Dock runs in every session) answers by its
        // own name; the test process itself is not registered, so its name
        // can read back as nil.
        let running = NSWorkspace.shared.runningApplications
        let dock = try #require(running.first { $0.bundleIdentifier == "com.apple.dock" })
        #expect(FoundWindow.name(of: dock.processIdentifier, app: "-") == dock.localizedName)
    }

    @Test func releasingSaysTheWindowsStayed() {
        let released = Stopped(restored: 1, reason: nil, released: true)
        #expect(HostDelegate.describe(released) == "Released the windows where they are; 1 hidden ones shown")
        #expect(HostDelegate.describe(Stopped(restored: 2, reason: nil)) == "Put 2 windows back")
    }
}

extension WindowTests {
    private func frames(_ names: [FixtureName]) -> [String?] {
        names.map { Fixtures.request("frame", $0) }
    }

    private func pid(_ name: FixtureName) throws -> pid_t {
        try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
    }

    /// The windows once the glide, if any, has finished.
    private func settled(_ controller: TilingController) throws -> [String?] {
        try pump("the glide ends", seconds: 2) { controller.session?.tiler.motion?.isRunning != true }
        return frames([.a, .b])
    }

    private func controller(_ names: [FixtureName], state: URL = Scratch.state(),
                            stopped: @escaping (Stopped) -> Void = { _ in }) throws -> TilingController {
        let options = TileOptions(pids: try names.map(pid), state: state)
        return TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options, stopped: stopped)
    }

    @Test func undoTakesBackAMoveAndPausingLeavesEverythingAlone() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let controller = try controller([.a, .b])
        let menu = RecoveryMenu(tiling: controller) { _ in }
        menu.update()
        #expect(!menu.pause.isEnabled && !menu.undo.isEnabled && !menu.find.isEnabled)
        // A in front, so the focus is A's column, the first: which app
        // earlier tests left in front must not decide what a move does.
        let aPid = try pid(.a)
        try pump("A's window is listed", seconds: 5) { !AXWindows.windows(of: aPid).isEmpty }
        let first = try #require(AXWindows.windows(of: aPid).first)
        AXWindows.raise(first, pid: aPid)
        try pump("A in front", seconds: 3) { NSWorkspace.shared.frontmostApplication?.processIdentifier == aPid }
        #expect(controller.start(trusted: true) == nil)
        menu.update()
        #expect(menu.pause.isEnabled && menu.undo.isEnabled && menu.release.isEnabled)
        #expect(controller.session?.tiler.layout.focus == 0)
        let tiled = try settled(controller)
        Hotkeys.handler?(.moveRight)
        #expect(try settled(controller) != tiled)
        menu.undoLayout()
        #expect(try settled(controller) == tiled)
        // Paused: no shortcut, no undo, no reveal, and no poll moves a window.
        var said = ""
        let pausing = RecoveryMenu(tiling: controller) { said = $0 }
        pausing.togglePause()
        pausing.update()
        #expect(controller.isPaused && Hotkeys.handler == nil && said == "Paused: windows stay where they are")
        #expect(pausing.pause.title == "Resume Tiling" && !pausing.undo.isEnabled && pausing.find.submenu?.items == [])
        Hotkeys.handler?(.moveLeft)
        controller.undo()
        controller.reveal(0)
        controller.bring(0)
        controller.tick()
        #expect(try settled(controller) == tiled)
        #expect(!controller.ring.window.isVisible)
        controller.unring()
        #expect(!controller.ring.window.isVisible, "no ring while paused")
        pausing.togglePause()
        #expect(!controller.isPaused && Hotkeys.handler != nil && said == "Tiling 2 windows")
        controller.stop()
        controller.togglePause()
        #expect(!controller.isPaused, "nothing to pause once stopped")
    }

    @Test func findWindowRevealsOrBringsAWindowFromAnotherWorkspace() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let controller = try controller([.a, .b])
        #expect(controller.found.isEmpty)
        #expect(controller.start(trusted: true) == nil)
        defer { controller.stop() }
        let menu = RecoveryMenu(tiling: controller) { _ in }
        menu.update()
        let items = try #require(menu.find.submenu?.items)
        #expect(items.count == 4 && items.filter(\.isAlternate).count == 2)
        #expect(items[1].title == "Bring \(items[0].title) Here" && items[1].tag == items[0].tag)
        let session = try #require(controller.session)
        let focused = try #require(session.tiler.focus)
        // The focused window goes to workspace 2, out of sight.
        session.handle(.toWorkspaceDown)
        session.handle(.workspaceUp)
        #expect(session.tiler.layout.windows.count == 1)
        let away = try #require(items.first { $0.tag == focused && !$0.isAlternate })
        menu.reveal(away)
        #expect(session.tiler.layout.windows.count == 1 && session.tiler.focus == focused, "shown where it is")
        session.handle(.workspaceUp)
        let bring = try #require(items.first { $0.tag == focused && $0.isAlternate })
        menu.bring(bring)
        #expect(session.tiler.layout.windows.count == 2 && session.tiler.focus == focused, "brought here")
    }

    @Test func releasingLeavesWindowsWhereTheyAreAndShowsHiddenOnes() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let before = frames([.a, .b])
        var how: Stopped?
        let state = Scratch.state()
        let controller = try controller([.a, .b], state: state) { how = $0 }
        #expect(controller.start(trusted: true) == nil)
        let session = try #require(controller.session)
        let hidden = try #require(session.tiler.focus.flatMap { session.tiler.tiled[$0]?.pid })
        session.handle(.toWorkspaceDown)
        session.handle(.workspaceUp)
        let shown: FixtureName = hidden == (try pid(.a)) ? .b : .a
        let tiledFrame = Fixtures.request("frame", shown)
        let menu = RecoveryMenu(tiling: controller) { _ in }
        menu.releaseAll()
        #expect(how == Stopped(restored: 1, reason: nil, released: true) && !controller.isTiling)
        #expect(Fixtures.request("frame", shown) == tiledFrame, "a shown window stays where it is")
        let back = shown == .a ? before[1] : before[0]
        #expect(Fixtures.request("frame", shown == .a ? .b : .a) == back, "a hidden one comes back")
        #expect(JournalStore(directory: state).read() == .none, "the journal is cleared")
    }
}

/// Records several windows could be: the person picks, never a guess.
extension WindowTests {
    /// Two windows of D at one spot, and a journal saying one of them was
    /// at `original` before tiling.
    private func twins(original: CGRect, in directory: URL = Scratch.state()) throws
        -> (store: JournalStore, windows: [AXUIElement]) {
        let pid = try #require(Fixtures.request("pid", .d).flatMap { pid_t($0) })
        if AXWindows.windows(of: pid).count == 1 { #expect(Fixtures.request("window", .d) == "2") }
        try wait("D's second window", seconds: 5) { AXWindows.windows(of: pid).count == 2 }
        let spot = CGRect(x: 100, y: 100, width: 400, height: 292)
        let windows = AXWindows.windows(of: pid)
        windows.forEach { AXWindows.place($0, at: spot) }
        let store = JournalStore(directory: directory)
        let entry = Journal.Entry(pid: pid, app: RealWindows.app(of: pid), original: original, places: [spot])
        try store.write(Journal(windows: [entry]))
        return (store, windows)
    }

    @Test func aRecordTwoWindowsCouldBeIsLeftForThePersonToChoose() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let original = CGRect(x: 300, y: 150, width: 400, height: 292)
        let (store, windows) = try twins(original: original)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let pid = try #require(Fixtures.request("pid", .d).flatMap { pid_t($0) })
        let options = TileOptions(pids: [pid], state: store.directory)
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        let menu = RecoveryMenu(tiling: controller) { _ in }
        menu.update()
        #expect(menu.which.isHidden)
        #expect(controller.rescue() >= 0)
        try #require(controller.choices.count == 1)
        #expect(controller.choices.first?.count == 2 && controller.choices.first?.app == RealWindows.app(of: pid))
        menu.update()
        let items = try #require(menu.which.submenu?.items)
        #expect(!menu.which.isHidden && items.count == 5 && !items[0].isEnabled)
        #expect(items[1].title.hasPrefix("Window 1, now at ") && items[3].title == "Leave Them Where They Are")
        // Pointing at a window rings it; pointing elsewhere puts the ring away.
        menu.menu(try #require(menu.which.submenu), willHighlight: items[2])
        #expect(controller.ring.window.isVisible)
        menu.menu(try #require(menu.which.submenu), willHighlight: items[0])
        #expect(!controller.ring.window.isVisible)
        menu.chose(items[0])
        #expect(controller.choices.count == 1, "the header picks nothing")
        menu.leave(items[3])
        #expect(controller.choices.isEmpty)
        // Asked again, the second window is picked: it goes back now.
        _ = try twins(original: original, in: store.directory)
        _ = controller.rescue()
        menu.update()
        try #require(menu.which.submenu?.items.count == 5)
        menu.chose(try #require(menu.which.submenu?.items[2]))
        #expect(controller.choices.isEmpty)
        #expect(AXWindows.frame(of: windows[1]).map { Recovery.near($0, original) } == true)
        #expect(Fixtures.request("close", .d) == "1")
        try wait("the window closes", seconds: 5) { AXWindows.windows(of: pid).count == 1 }
        let gone = RecoveryChoice(app: "-", original: .zero, windows: windows)
        #expect(gone.place(of: 0) == "Window 1, now gone")
    }

    @Test func aWindowPickedWhileTilingGoesBackWhenTilingStops() throws {
        let fixtures = try [FixtureName.a, .d].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let original = CGRect(x: 300, y: 150, width: 400, height: 292)
        let (store, windows) = try twins(original: original)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let pid = try #require(Fixtures.request("pid", .d).flatMap { pid_t($0) })
        let options = TileOptions(pids: [pid], state: store.directory)
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        #expect(controller.start(trusted: true) == nil)
        try #require(controller.choices.count == 1)
        controller.highlight(0, window: 0)
        // A journal that cannot be written is said; the pick still holds.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: store.directory.path)
        controller.choose(0, window: 0)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: store.directory.path)
        #expect(controller.warning.hasPrefix("cannot write the recovery journal"))
        #expect(controller.choices.isEmpty && controller.ring.window.isVisible)
        // A window Makiniri does not tile goes where it is told at once.
        let pidA = try #require(Fixtures.request("pid", .a).flatMap { pid_t($0) })
        let other = try #require(AXWindows.windows(of: pidA).first)
        #expect(throws: Never.self) { try controller.session?.tiler.adopt(other, original: original).get() }
        #expect(AXWindows.frame(of: other).map { Recovery.near($0, original) } == true)
        controller.stop()
        #expect(AXWindows.frame(of: windows[0]).map { Recovery.near($0, original) } == true)
    }
}
