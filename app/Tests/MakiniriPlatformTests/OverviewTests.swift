// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's overview: every workspace's columns as app names and icons,
// never window titles (rule 5), a click focusing that window.

import AppKit
import FixtureKit
import Foundation
import Testing
@testable import Tiling

@MainActor struct OverviewTests {
    @Test func theReplyPlacesWindowsByDisplayWorkspaceAndColumn() {
        var state = StripState()
        for line in ["place 0 1 2 7", "place 0 1 2", "place 0 x 2 7"] {
            StripEngine.parse(line, into: &state)
        }
        #expect(state.places == [Place(display: 0, workspace: 1, column: 2, id: 7)])
    }

    @Test func thePanelGroupsWorkspacesAndPicksAWindow() throws {
        let overview = OverviewPanel()
        var picked: [Int] = []
        overview.onPick = { picked.append($0) }
        let items = [
            OverviewItem(place: Place(display: 0, workspace: 0, column: 0, id: 1), app: "Mail", icon: nil),
            OverviewItem(place: Place(display: 0, workspace: 0, column: 0, id: 2), app: "Notes", icon: nil),
            OverviewItem(place: Place(display: 0, workspace: 1, column: 0, id: 3), app: "Terminal", icon: nil),
        ]
        overview.show(items)
        #expect(overview.isShown && overview.panel.canBecomeKey)
        #expect(overview.buttons.map(\.title) == ["Mail", "Notes", "Terminal"])
        #expect(overview.headings == ["Workspace 1", "Workspace 2"])
        overview.buttons[2].performClick(nil)
        #expect(picked == [3] && !overview.isShown, "a pick closes it")
        overview.show(items)
        overview.panel.cancelOperation(nil)
        #expect(!overview.isShown, "Escape closes it")
        // Two displays: each heading names its display.
        let two = items + [OverviewItem(place: Place(display: 1, workspace: 0, column: 0, id: 4), app: nil,
                                        icon: NSImage(size: NSSize(width: 8, height: 8)))]
        overview.show(two)
        #expect(overview.buttons.last?.title == "App", "an app that has gone")
        #expect(overview.headings == ["Display 1, workspace 1", "Display 1, workspace 2", "Display 2, workspace 1"])
        overview.hide()
    }

    /// P1.17: while presenting, the overview shows icons only, so no app
    /// name is on screen; VoiceOver still names every button.
    @Test func presentationModeShowsIconsOnlyAndVoiceOverStillNamesThem() {
        let overview = OverviewPanel()
        let items = [
            OverviewItem(place: Place(display: 0, workspace: 0, column: 0, id: 1), app: "Mail",
                         icon: NSImage(size: NSSize(width: 8, height: 8))),
            OverviewItem(place: Place(display: 0, workspace: 0, column: 1, id: 2), app: nil, icon: nil),
        ]
        overview.show(items)
        #expect(overview.buttons.map { $0.accessibilityLabel() } == ["Mail", "App"])
        overview.iconsOnly = true
        overview.show(items)
        #expect(overview.buttons.allSatisfy { $0.title.isEmpty && $0.toolTip == nil })
        #expect(overview.buttons.first?.imagePosition == .imageOnly)
        #expect(overview.buttons.map { $0.accessibilityLabel() } == ["Mail", "App"])
        overview.hide()
    }
}

extension WindowTests {
    @Test func theOverviewListsTiledWindowsAndFocusesThePick() throws {
        let names = [FixtureName.a, .b]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip),
                                          options: TileOptions(pids: pids, state: Scratch.state())) { _ in }
        #expect(controller.start(trusted: true) == nil)
        Hotkeys.handler?(.overview)
        #expect(controller.overview.isShown && controller.overview.buttons.count == 2)
        #expect(controller.overview.buttons.allSatisfy { $0.title.hasPrefix("MakiniriFixture") })
        // B is focused after tiling; picking A focuses A.
        let first = try #require(controller.overview.buttons.first)
        #expect(controller.session?.tiler.focus != first.tag)
        first.performClick(nil)
        #expect(!controller.overview.isShown && controller.session?.tiler.focus == first.tag)
        Hotkeys.handler?(.overview)
        Hotkeys.handler?(.overview)
        #expect(!controller.overview.isShown, "the chord again closes it")
        controller.stop()
    }
}
