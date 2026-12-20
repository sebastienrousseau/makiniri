// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// macOS Desktops (Spaces): macOS lists only the windows of the Desktop
// shown, so a window on another one drops out of the listing while it
// still exists. It must be set aside, not let go: never moved while
// away, back in its place when its Desktop shows again, and put back
// where it was when tiling stops. Fixture windows left out of the
// listing stand in for windows on another Desktop. Fixture windows only.

import AppKit
import ApplicationServices
import FixtureKit
import Foundation
import Testing
@testable import Tiling

/// The fixtures a listing shows, changed by a test to switch "Desktops".
@MainActor final class Listing {
    var shown: Set<pid_t> = []
    /// The window macOS says is in use, if a test plays it.
    var front: AXUIElement?
}

extension WindowTests {
    @Test func windowsOnAnotherDesktopAreSetAsideAndComeBackInPlace() throws {
        let names: [FixtureName] = [.a, .b, .c]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let originals = try pids.map { try #require(AXWindows.windows(of: $0).first.flatMap(AXWindows.frame)) }
        let listing = Listing()
        listing.shown = Set(pids)
        let tiler = try desktopTiler(pids, listing)
        let tiled = try pids.map { try #require(AXWindows.windows(of: $0).first.flatMap(AXWindows.frame)) }

        // Desktop 2 shows only C: A and B are set aside at once, not moved.
        listing.shown = [pids[2]]
        tiler.desktopChanged = true
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.away.count == 2 && tiler.tiled.count == 3, "set aside, still held")
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.away.count == 2, "still away on the next refresh")
        for index in 0..<2 {
            #expect(AXWindows.windows(of: pids[index]).first.flatMap(AXWindows.frame) == tiled[index], "not moved")
        }

        // Back on Desktop 1: A and B come back, in their order.
        listing.shown = Set(pids)
        tiler.desktopChanged = true
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.away.isEmpty)
        let back = try pids.map { try #require(AXWindows.windows(of: $0).first.flatMap(AXWindows.frame)) }
        #expect(back[0].minX < back[1].minX && back[1].minX < back[2].minX, "the strip's order kept")

        // Away again, then Stop Tiling: every window is put back where it was.
        listing.shown = [pids[2]]
        tiler.desktopChanged = true
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.restoreAll() == 3)
        for (pid, original) in zip(pids, originals) {
            #expect(AXWindows.windows(of: pid).first.flatMap(AXWindows.frame) == original, "reachable again")
        }
    }

    /// macOS may list the new Desktop's windows before it says the
    /// Desktop changed (the app switch that comes with it refreshes
    /// first). One listing that both loses tiled windows still there and
    /// brings new ones is a Desktop switch: the lost ones are set aside
    /// in that refresh, so the strip never holds both Desktops' windows.
    @Test func aListingThatSwapsEveryWindowIsADesktopSwitch() throws {
        let names: [FixtureName] = [.a, .b, .c]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let listing = Listing()
        listing.shown = [pids[0], pids[1]] // Desktop 1: A and B; C is on Desktop 2
        let tiler = try desktopTiler(pids, listing)
        defer { _ = tiler.restoreAll() }
        #expect(tiler.tiled.count == 2 && tiler.layout.windows.count == 2)

        listing.shown = [pids[2]] // Desktop 2 listed, no word of the change yet
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.away.count == 2, "A and B set aside at once")
        #expect(tiler.layout.windows.count == 1, "C alone in the strip, never three columns")
    }

    @Test func aWindowMissingFromListingsIsSetAsideNotLetGo() throws {
        let names: [FixtureName] = [.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let listing = Listing()
        listing.shown = Set(pids)
        let tiler = try desktopTiler(pids, listing)
        defer { _ = tiler.restoreAll() }
        listing.shown = [pids[1]]
        for _ in 0..<Tiler.patience - 1 { #expect(throws: Never.self) { try tiler.refresh().get() } }
        #expect(tiler.away.isEmpty, "not before the patience runs out")
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.away.count == 1 && tiler.tiled.count == 2)
        Fixtures.stop(.a)
        // A window closed while away is let go, once macOS sees A quit.
        try pump("A let go") {
            _ = tiler.refresh()
            return tiler.away.isEmpty && tiler.tiled.count == 1
        }
    }

    @Test func aDesktopSwitchRefreshesAtOnce() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.finish(.a, fixture) }
        let pid = try #require(Fixtures.request("pid", .a).flatMap { pid_t($0) })
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip),
                                          options: TileOptions(pids: [pid], state: Scratch.state())) { _ in }
        #expect(controller.start(trusted: true) == nil)
        defer { controller.stop() }
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        #expect(controller.session?.tiler.desktopChanged == false, "set, then used by the refresh it started")
    }

    private func desktopTiler(_ pids: [pid_t], _ listing: Listing) throws -> Tiler {
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: {
            RealWindows.candidates(pids: pids.filter(listing.shown.contains), within: .infinite)
        }, animate: false, budget: 1)
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(displays: [screen]).get() }
        return tiler
    }
}
