// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's overview: every workspace's columns as app names and icons,
// never window titles (rule 5), a click focusing that window.

import AppKit
import Carbon.HIToolbox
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

    /// niri's overview keys: the selection starts on the focused window,
    /// the arrows or H, J, K, L move it (across columns, down a column,
    /// on to the next workspace, still at an edge), Return picks it.
    @Test func theKeysMoveTheSelectionAndPickIt() throws {
        let overview = OverviewPanel()
        var picked: [Int] = []
        overview.onPick = { picked.append($0) }
        let item = { (workspace: Int, column: Int, id: Int) in
            OverviewItem(place: Place(display: 0, workspace: workspace, column: column, id: id),
                         app: "\(id)", icon: nil)
        }
        overview.show([item(0, 0, 1), item(0, 0, 2), item(0, 1, 5), item(1, 0, 3)], focused: 2)
        let tag = { overview.selected.map { overview.buttons[$0].tag } }
        #expect(tag() == 2 && overview.buttons[1].bezelColor == .controlAccentColor)
        let moves: [(Int, Int)] = [(kVK_RightArrow, 5), (kVK_ANSI_L, 5), (kVK_LeftArrow, 1), (kVK_ANSI_H, 1),
                                   (kVK_DownArrow, 2), (kVK_ANSI_J, 3), (kVK_DownArrow, 3), (kVK_UpArrow, 2),
                                   (kVK_ANSI_K, 1), (kVK_UpArrow, 1)]
        for (key, expected) in moves {
            #expect(overview.press(key))
            #expect(tag() == expected, "key \(key)")
        }
        #expect(overview.buttons.filter { $0.bezelColor != nil }.count == 1)
        #expect(!overview.press(kVK_ANSI_A), "other keys are not the overview's")
        let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                     windowNumber: overview.panel.windowNumber, context: nil, characters: "\r",
                                     charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: UInt16(kVK_Return))
        let other = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                     windowNumber: overview.panel.windowNumber, context: nil, characters: "a",
                                     charactersIgnoringModifiers: "a", isARepeat: false, keyCode: UInt16(kVK_ANSI_A))
        overview.panel.keyDown(with: try #require(other)) // passed on, and changes nothing
        #expect(tag() == 1 && overview.isShown)
        overview.panel.keyDown(with: try #require(enter))
        #expect(picked == [1] && !overview.isShown, "Return picks and closes")

        overview.show([item(0, 0, 1)]) // nothing focused: the first
        #expect(tag() == 1 && overview.press(kVK_Space) && picked == [1, 1])
        overview.show([])
        #expect(overview.selected == nil && overview.press(kVK_Return) && overview.press(kVK_LeftArrow))
        overview.hide()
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
