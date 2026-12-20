// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's layout behaviour options: Settings keeps them, and the
// model places the view by them, at start and at once on a change.

import AppKit
import FixtureKit
import Foundation
import Testing
@testable import MakiniriHost
@testable import Tiling

@MainActor @Suite struct LayoutOptionsTests {
    @Test func settingsKeepNirisBehaviourOptions() throws {
        let suite = "makiniri-behaviour-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(Behaviour.read(defaults) == Behaviour(), "niri's defaults where nothing is kept")
        defaults.set("on-overflow", forKey: Behaviour.centringKey)
        let tiling = TilingController(strip: URL(fileURLWithPath: Binaries.strip)) { _ in }
        let menu = LayoutOptions(tiling: tiling, defaults: defaults)
        #expect(tiling.behaviour == Behaviour(centring: .onOverflow), "read at launch")
        let entries = menu.centring
        let shown = { [menu.scrolling.titleOfSelectedItem ?? ""]
            + [menu.single, menu.follows, menu.warps].filter { $0.state == .on }.map(\.title) }
        #expect(shown() == ["Centre when it will not fit beside"])

        menu.centre(entries[1])
        menu.toggleSingle()
        #expect(tiling.behaviour == Behaviour(centring: .always, centreSingle: true))
        #expect(Behaviour.read(defaults) == tiling.behaviour, "kept for the next launch")
        #expect(shown() == ["Always centre the focused column", "Centre a column that is on its own"])
        menu.centre(NSMenuItem()) // tag 0: only as far as needed
        let stray = NSMenuItem()
        stray.tag = 9
        menu.centre(stray)
        #expect(tiling.behaviour.centring == .never, "an item with no mode changes nothing")
        #expect(tiling.behaviour.commands == ["center-focused-column never", "always-center-single-column on",
                                              "preset-widths", "preset-heights",
                                              "default-column-display normal",
                                              "workspace-auto-back-and-forth off", "workspace-names"])
        menu.toggleFollows()
        menu.toggleWarps()
        #expect(Behaviour.read(defaults) == Behaviour(centreSingle: true, focusFollowsMouse: true, warpPointer: true))
        #expect(shown() == ["Only as far as needed", "Centre a column that is on its own",
                            "Focus follows the pointer", "Move the pointer to the focused window"])
        // Gaps, a new window's width, the glide and the overview's corner.
        menu.gaps.doubleValue = 23.6
        menu.setGaps()
        menu.width.selectItem(at: 2)
        menu.setWidth()
        menu.toggleAnimate()
        menu.corner.selectItem(at: 0)
        menu.setCorner()
        let kept = Behaviour.read(defaults)
        #expect(kept.gaps == 24 && kept.defaultWidth == 2.0 / 3 && kept.slowdown == nil && kept.hotCorners.isEmpty)
        #expect(menu.gapsValue.stringValue == "24 pt" && menu.width.indexOfSelectedItem == 2)
        #expect(menu.animate.state == .off && menu.corner.indexOfSelectedItem == 0)
        menu.toggleAnimate()
        menu.corner.selectItem(at: 2)
        menu.setCorner()
        #expect(Behaviour.read(defaults).slowdown == 1 && Behaviour.read(defaults).hotCorners == [.topRight])
        #expect(menu.corner.indexOfSelectedItem == 2 && menu.gapsRow().subviews.count == 2)
        defaults.set(-5.0, forKey: Behaviour.gapsKey)
        defaults.set(3.0, forKey: Behaviour.widthKey)
        #expect(Behaviour.read(defaults).gaps == 0 && Behaviour.read(defaults).defaultWidth == nil, "out of range")
        // The pointer moving with nothing tiled changes nothing.
        tiling.pointed(try #require(NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [],
                                                        timestamp: 0, windowNumber: 0, context: nil,
                                                        eventNumber: 0, clickCount: 0, pressure: 0)))
    }
}

extension WindowTests {
    @Test func aLoneWindowIsCentredAtOnceAndAtStartWhenAsked() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let pid = try #require(Fixtures.request("pid", .d).flatMap { pid_t($0) })
        let only = TileOptions(pids: [pid], state: Scratch.state())
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: only) { _ in }
        defer { controller.stop() }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        let window = try #require(AXWindows.windows(of: pid).first)
        let centred = { AXWindows.frame(of: window).map { abs($0.midX - screen.midX) <= 2 } == true }
        #expect(controller.start(trusted: true) == nil && controller.windowCount == 1)
        try pump("niri's default: the lone window at the left edge", seconds: 3) {
            AXWindows.frame(of: window).map { abs($0.minX - screen.minX - 12) <= 2 } == true
        }
        controller.behaviour = Behaviour(centreSingle: true) // while tiling: at once
        try pump("the lone window is centred", seconds: 3, centred)
        controller.stop()
        try pump("put back", seconds: 3) { !centred() }
        #expect(controller.start(trusted: true) == nil) // the option kept: applied at start
        try pump("centred again at start", seconds: 3, centred)
    }
}
