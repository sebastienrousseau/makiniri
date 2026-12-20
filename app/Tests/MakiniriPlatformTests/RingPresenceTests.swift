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

/// The ring's colour (2026-12-20): the accent colour of System Settings >
/// Appearance as it looks in Light or Dark, solid with Reduce
/// Transparency, wider with Increase Contrast, drawn again on a change.
@MainActor @Suite struct RingStyleTests {
    @Test func theRingWearsTheAccentForTheAppearance() throws {
        let dark = try #require(NSAppearance(named: .darkAqua))
        let light = try #require(NSAppearance(named: .aqua))
        let accent = { (appearance: NSAppearance) -> CGColor in
            var color = NSColor.clear.cgColor
            appearance.performAsCurrentDrawingAppearance { color = NSColor.controlAccentColor.cgColor }
            return color
        }
        let solid = RingView.style(dark, solid: true, contrast: false)
        #expect(solid.color == accent(dark) && solid.width == FocusRing.width)
        let soft = RingView.style(light, solid: false, contrast: true)
        #expect(soft.color.alpha < 1 && soft.color.copy(alpha: 1) == accent(light).copy(alpha: 1))
        #expect(soft.width == FocusRing.width + 2)
        let ring = FocusRing()
        #expect(ring.window.contentView === ring.view)
        let start = ring.view.redraws // joining its window may draw it once
        NotificationCenter.default.post(name: NSColor.systemColorsDidChangeNotification, object: nil)
        #expect(ring.view.redraws == start + 1, "a new accent draws it again")
        ring.view.viewDidChangeEffectiveAppearance()
        #expect(ring.view.redraws == start + 2, "Light to Dark draws it again")
        ring.view.updateLayer()
        #expect(ring.view.layer?.borderWidth ?? 0 >= FocusRing.width && ring.view.layer?.borderColor != nil)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                                   object: nil)
        #expect(ring.view.redraws >= start + 3, "a display option draws it again")
    }
}
