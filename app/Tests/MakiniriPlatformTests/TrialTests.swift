// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The first five minutes' trial (plan P1.10): only the chosen apps'
// windows move, every other window stays put, the trial becomes tiling
// without starting again, and Stop Tiling puts every window back.
// Fixture windows only.

import AppKit
import FixtureKit
@testable import MakiniriHost
import MakiniriPlatform
@testable import Tiling
import Testing

@MainActor @Suite struct TrialMenuTests {
    @Test func onlyTheChosenAppsProcessesAreTargets() {
        let apps = [RunningApp(pid: 1, bundleID: "com.example.a", regular: true),
                    RunningApp(pid: 2, bundleID: "com.example.b", regular: true),
                    RunningApp(pid: 3, bundleID: nil, regular: true)]
        #expect(RealWindows.keep([1, 2, 3], of: apps, only: []) == [1, 2, 3], "no trial: every app")
        #expect(RealWindows.keep([1, 2, 3], of: apps, only: ["com.example.b"]) == [2])
        #expect(RealWindows.keep([1, 3], of: apps, only: ["com.example.b"]).isEmpty, "a process not named")
    }

    @Test func theMenuOffersTheRunningAppsAndTriesTheTickedOnes() throws {
        let running = Running()
        var started: [[String]] = []
        var committed = 0
        let counts = ["com.example.mail": 2, "com.example.notes": 1, "com.example.other": 4]
        let trial = TrialMenu(apps: { running.offered }, windows: { counts },
                              start: { started.append($0) }, commit: { committed += 1 })
        trial.update(tiling: false, trial: false)
        let titles = { trial.item.submenu?.items.map(\.title) ?? [] }
        let entry = { (index: Int) in try #require(trial.item.submenu?.items[index]) }
        #expect(titles() == ["Mail", "Notes", "", "Try Layout: tick an app first"])
        #expect(trial.item.submenu?.items.last?.isEnabled == false && trial.everyApp.isHidden)
        trial.toggle(try entry(1))
        #expect(trial.chosen == ["com.example.notes"] && trial.item.submenu?.items[1].state == .on)
        #expect(titles().last == "Try Layout with 1 App" && trial.item.submenu?.items.last?.isEnabled == true)
        // Before and after, said before anything moves.
        #expect(titles().dropLast().last == "Tiles 1 window, leaves 6 windows where they are")
        trial.toggle(try entry(0))
        #expect(titles().last == "Try Layout with 2 Apps")
        #expect(titles().dropLast().last == "Tiles 3 windows, leaves 4 windows where they are")
        #expect(TrialMenu.preview(chosen: ["com.example.gone"], windows: ["com.example.a": 1])
            == "Tiles 0 windows, leaves 1 window where they are")
        trial.tryLayout()
        #expect(started == [["com.example.notes", "com.example.mail"]])
        // An app that quit is no longer chosen.
        running.offered.removeFirst()
        trial.update(tiling: false, trial: false)
        #expect(trial.chosen == ["com.example.notes"])
        trial.toggle(try entry(0))
        #expect(trial.chosen.isEmpty)
        // While tiling the list is hidden; in a trial, Tile Every App shows.
        trial.update(tiling: true, trial: true)
        #expect(trial.item.isHidden && !trial.everyApp.isHidden)
        trial.update(tiling: true, trial: false)
        #expect(trial.everyApp.isHidden)
        trial.tileEveryApp()
        #expect(committed == 1)
        trial.toggle(NSMenuItem())
        #expect(trial.chosen.isEmpty, "an item naming no app changes nothing")
        #expect(TrialMenu.offer(name: nil, bundleID: "com.example.x")?.name == "com.example.x")
        #expect(TrialMenu.offer(name: "X", bundleID: nil) == nil)
        #expect(!TrialMenu.running().contains { $0.bundleID == Bundle.main.bundleIdentifier && $0.name.isEmpty })
        #expect(TrialMenu.onScreen().values.allSatisfy { $0 > 0 })
        // Counted from a fixed list, whatever this machine has on screen:
        // ordinary windows only, and none for an app without a bundle ID.
        let list: [[CFString: Any]] = [[kCGWindowLayer: 0, kCGWindowOwnerPID: pid_t(1)],
                                       [kCGWindowLayer: 0, kCGWindowOwnerPID: pid_t(1)],
                                       [kCGWindowLayer: 25, kCGWindowOwnerPID: pid_t(1)],
                                       [kCGWindowLayer: 0, kCGWindowOwnerPID: pid_t(2)],
                                       [kCGWindowLayer: 0]]
        #expect(TrialMenu.count(list) { $0 == 1 ? "com.example.a" : nil } == ["com.example.a": 2])
        #expect(TrialMenu.count(nil) { _ in "com.example.a" }.isEmpty, "no window list, no windows")
    }
}

/// The apps a test offers, changed as it goes.
@MainActor private final class Running {
    var offered = [(name: "Mail", bundleID: "com.example.mail"), (name: "Notes", bundleID: "com.example.notes")]
}

extension WindowTests {
    @Test func aTrialMovesOnlyTheChosenAppsWindows() throws {
        let pids = try [FixtureName.a, .b].map { try Fixtures.launchBundled($0) }
        defer { [FixtureName.a, .b].forEach(Fixtures.stop) }
        let ids = try pids.map { try #require(NSRunningApplication(processIdentifier: $0)?.bundleIdentifier) }
        // The before-and-after count finds each fixture's window on screen.
        try pump("the fixtures' windows counted") { ids.allSatisfy { TrialMenu.onScreen()[$0, default: 0] >= 1 } }
        let defaults = try Self.welcomed()
        let host = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: Binaries.strip),
                                options: TileOptions(pids: pids, state: Scratch.state()), defaults: defaults,
                                config: Scratch.config())
        let menu = host.makeMenu()
        let before = [FixtureName.a, .b].map { Fixtures.request("frame", $0) }
        #expect(host.tiling.tryLayout(with: [], trusted: true) == "Choose an app to try the layout with")
        #expect(host.tiling.tryLayout(with: [ids[0]], trusted: false) != nil && !host.tiling.isTrial)
        host.tiling.tileEveryApp()
        #expect(!host.tiling.isTiling, "no trial, nothing to take in")
        let only = TileOptions(pids: pids, state: Scratch.state())
        let refused = HostDelegate(trust: { false }, strip: URL(fileURLWithPath: Binaries.strip), options: only,
                                   config: Scratch.config())
        refused.startTrial([ids[0]])
        #expect(refused.status.title == "Allow Makiniri in \(PrivacyPane.name()), then Try Layout again")
        let broken = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: "/nonexistent/strip"), options: only,
                                  config: Scratch.config())
        broken.startTrial([ids[0]])
        #expect(broken.status.title.hasPrefix("cannot start") && !broken.tiling.isTiling)

        // Through the menu: tick A, Try Layout.
        host.menuNeedsUpdate(menu)
        let entry = try #require(host.trial.item.submenu?.items.first { $0.representedObject as? String == ids[0] })
        host.trial.toggle(entry)
        host.trial.tryLayout()
        defer { host.tiling.stop() }
        #expect(host.tiling.isTrial && host.tiling.windowCount == 1)
        #expect(Fixtures.request("frame", .b) == before[1], "an app not chosen stays put")
        #expect(host.status.title == "Trying the layout: 1 windows; every other window stays put")
        #expect(!defaults.bool(forKey: HostDelegate.tilingKey), "a trial is not resumed at the next launch")
        host.startTrial([ids[1]])
        #expect(host.tiling.windowCount == 1, "one trial at a time")

        // The trial becomes tiling: B joins without stopping.
        host.menuNeedsUpdate(menu)
        #expect(!host.trial.everyApp.isHidden && host.trial.item.isHidden)
        host.trial.tileEveryApp()
        #expect(!host.tiling.isTrial && host.tiling.windowCount == 2)
        #expect(defaults.bool(forKey: HostDelegate.tilingKey))

        host.tiling.stop()
        #expect([FixtureName.a, .b].map { Fixtures.request("frame", $0) } == before, "every window back")
        #expect(host.tiling.tryLayout(with: [ids[1]], trusted: true) == nil, "a new trial after a stop")
        #expect(host.tiling.windowCount == 1)
    }
}
