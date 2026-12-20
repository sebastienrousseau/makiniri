// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The owner (2026-12-20): the ring must come back once another Desktop
// has landed, as the sign that Makiniri is tiling there too, and must
// never be drawn over Makiniri's own windows, such as Settings. Fixture
// windows only.

import AppKit
import FixtureKit
import Testing
@testable import Tiling

extension WindowTests {
    @Test func theRingComesBackOnceADesktopLandsAndYieldsToMakinirisWindows() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip),
                                          options: TileOptions(pids: pids, state: Scratch.state())) { _ in }
        #expect(controller.start(trusted: true) == nil)
        defer { controller.stop() }
        try drain(controller.session?.tiler)
        #expect(controller.ring.window.isVisible)
        controller.desktopChanged()
        try drain(controller.session?.tiler)
        #expect(!controller.ring.window.isVisible, "not while the Desktop slides in")
        RunLoop.main.run(until: Date().addingTimeInterval(TilingController.landingTime + 0.2))
        #expect(controller.ring.window.isVisible, "back once it has landed")
        controller.ownWindowInFront = { true }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        #expect(!controller.ring.window.isVisible, "Settings in front: no ring over it")
        controller.ownWindowInFront = { false }
        controller.showRing()
        #expect(controller.ring.window.isVisible, "back when another app is in front")
    }
}
