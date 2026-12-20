// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The keys (2026-12-20): niri's defaults with Option-Command for its Mod
// key, and the person's own, changed in Settings as in macOS's Keyboard
// settings. Each test restores niri's keys, which are process-wide.

import AppKit
import Carbon.HIToolbox
import Testing
@testable import MakiniriHost
@testable import Tiling

@MainActor @Suite(.serialized) struct ShortcutsTests {
    let defaults = UserDefaults(suiteName: "makiniri.shortcuts.\(UUID().uuidString)") ?? .standard
    let mod = optionKey | cmdKey

    /// niri's default-config.kdl, Mod read as Option-Command.
    @Test func theDefaultsAreNirisWithOptionCommandForMod() {
        Shortcuts.restore(defaults)
        let expected: [(action: StripAction, chord: [Int])] = [
            (.focusLeft, [kVK_LeftArrow, mod]), (.moveLeft, [kVK_LeftArrow, mod | controlKey]),
            (.focusUp, [kVK_UpArrow, mod]), (.moveUp, [kVK_UpArrow, mod | controlKey]),
            (.displayLeft, [kVK_LeftArrow, mod | shiftKey]),
            (.toDisplayLeft, [kVK_LeftArrow, mod | controlKey | shiftKey]),
            (.focusFirst, [kVK_Home, mod]), (.moveFirst, [kVK_Home, mod | controlKey]),
            (.workspaceDown, [kVK_PageDown, mod]), (.toWorkspaceDown, [kVK_PageDown, mod | controlKey]),
            (.moveWorkspaceDown, [kVK_PageDown, mod | shiftKey]),
            (.workspace1, [kVK_ANSI_1, mod]), (.toWorkspace1, [kVK_ANSI_1, mod | controlKey]),
            (.cycleWidth, [kVK_ANSI_R, mod]), (.widthBack, [kVK_ANSI_R, mod | shiftKey]),
            (.resetHeights, [kVK_ANSI_R, mod | controlKey]), (.cycleHeight, [kVK_ANSI_R, mod | controlKey | shiftKey]),
            (.fullWidth, [kVK_ANSI_F, mod]), (.expandWidth, [kVK_ANSI_F, mod | controlKey]),
            (.centerColumn, [kVK_ANSI_C, mod]), (.centerVisible, [kVK_ANSI_C, mod | controlKey]),
            (.narrower, [kVK_ANSI_Minus, mod]), (.wider, [kVK_ANSI_Equal, mod]),
            (.stackLeft, [kVK_ANSI_LeftBracket, mod]), (.overview, [kVK_ANSI_O, mod]),
            (.keys, [kVK_ANSI_Slash, mod | shiftKey])
        ]
        for (action, chord) in expected {
            #expect(action.chord.map { [$0.key, $0.modifiers] } == chord, "\(action)")
        }
        #expect(StripAction.focusLeft.keys == "⌥⌘←" && StripAction.moveLeft.keys == "⌃⌥⌘←")
        #expect(StripAction.keys.keys == "⌥⇧⌘/")
        // None of macOS's own chords is a default.
        for action in StripAction.allCases {
            #expect(Shortcuts.check(action.defaultChord, for: action) == .fine, "\(action) \(action.keys)")
        }
    }

    @Test func aChosenChordIsKeptCheckedAndRestored() throws {
        defer { Shortcuts.restore(defaults) }
        let left = Chord(key: kVK_LeftArrow, modifiers: cmdKey, glyph: "←")
        if case .warn = Shortcuts.set(left, for: .focusLeft, in: defaults) {} else {
            Issue.record("Command alone is allowed, with a warning")
        }
        #expect(StripAction.focusLeft.keys == "⌘←")
        Shortcuts.load(defaults)
        #expect(StripAction.focusLeft.chord == left, "kept across launches")
        // Another action's chord, macOS's own, or no modifier: refused.
        #expect(Shortcuts.set(left, for: .focusRight, in: defaults) != .fine)
        let dock = Chord(key: kVK_ANSI_D, modifiers: mod, glyph: "D")
        if case .refused = Shortcuts.set(dock, for: .focusRight, in: defaults) {} else { Issue.record("⌥⌘D") }
        let bare = Chord(key: kVK_ANSI_A, modifiers: 0, glyph: "A")
        if case .refused = Shortcuts.set(bare, for: .focusRight, in: defaults) {} else { Issue.record("bare A") }
        #expect(StripAction.focusRight.keys == "⌥⌘→", "nothing changed")
        // Off, then niri's again.
        _ = Shortcuts.set(nil, for: .overview, in: defaults)
        Shortcuts.load(defaults)
        #expect(StripAction.overview.chord == nil && StripAction.overview.keys == "Off")
        Shortcuts.reset(.overview, in: defaults)
        #expect(StripAction.overview.keys == "⌥⌘O")
        defaults.set(["999": "1 2 X", "1": "junk"], forKey: Shortcuts.key)
        Shortcuts.load(defaults)
        #expect(StripAction.focusLeft.keys == "⌥⌘←", "a damaged entry keeps niri's key")
        Shortcuts.restore(defaults)
        #expect(StripAction.focusLeft.keys == "⌥⌘←")
    }

    /// Changing a shortcut while tiling takes the chords again at once;
    /// an action turned off takes none, and its pair in the guide drops it.
    @Test func aChangeWhileTilingTakesTheChordsAgain() {
        defer { Shortcuts.restore(defaults); Hotkeys.unregister() }
        #expect(Hotkeys.reload() == [], "not tiling: nothing to take")
        #expect(Hotkeys.register { _ in } == [])
        _ = Shortcuts.set(nil, for: .focusRight, in: defaults)
        #expect(Hotkeys.reload() == [], "the others taken again, the one off skipped")
        #expect(KeyGuide.essentials.first?.keys == "⌥⌘←")
        Hotkeys.pause()
        #expect(Hotkeys.register { _ in } == [], "paused: every chord is free again")
    }

    private func key(_ code: Int, _ flags: NSEvent.ModifierFlags, _ text: String) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                      windowNumber: 0, context: nil, characters: text,
                                      charactersIgnoringModifiers: text, isARepeat: false, keyCode: UInt16(code)))
    }

    /// The Shortcuts page: click the keys, type, and the action has them.
    @Test func thePageRecordsClearsAndRestores() throws {
        defer { Shortcuts.restore(defaults) }
        let tiling = TilingController(strip: URL(fileURLWithPath: Binaries.strip),
                                      options: TileOptions(pids: [], state: Scratch.state())) { _ in }
        let page = ShortcutsPage(defaults: defaults, tiling: tiling)
        _ = page.page()
        // Every action is in exactly one group, and the groups show them all.
        let shown = ShortcutGroup.allCases.flatMap(\.actions)
        #expect(shown.count == StripAction.allCases.count && Set(shown) == Set(StripAction.allCases))
        #expect(page.list.arrangedSubviews.count == ShortcutGroup.move.actions.count)
        page.groups.selectedSegment = 2
        page.showGroup()
        #expect(page.group == .size && page.keys[.cycleWidth]?.title == "⌥ ⌘ R" && page.keys[.focusLeft] == nil)
        page.groups.selectedSegment = 3
        page.showGroup()
        let texts = page.list.arrangedSubviews.compactMap { ($0 as? NSStackView)?.arrangedSubviews[1] as? NSStackView }
        #expect(texts.contains { $0.arrangedSubviews.count == 2 }, "a row with a line of explanation")
        page.groups.selectedSegment = 2
        page.showGroup()
        let other = try key(kVK_ANSI_A, [], "a")
        #expect(page.record(other) === other, "not waiting: the key goes on")
        page.change(try #require(page.keys[.cycleWidth]))
        #expect(page.recording == .cycleWidth && page.keys[.cycleWidth]?.title == "Type the keys…")
        #expect(page.note.stringValue.contains("Type the new keys"))
        #expect(page.record(try key(kVK_ANSI_W, [.control, .option, .command], "w")) == nil)
        #expect(page.recording == nil && StripAction.cycleWidth.keys == "⌃⌥⌘W")
        #expect(page.keys[.cycleWidth]?.title == "⌃ ⌥ ⌘ W")
        page.start(.cycleWidth)
        _ = page.record(try key(kVK_ANSI_D, [.option, .command], "d"))
        #expect(page.note.stringValue.contains("macOS's own") && StripAction.cycleWidth.keys == "⌃⌥⌘W")
        page.start(.cycleWidth)
        _ = page.record(try key(kVK_ANSI_E, [.command], "e"))
        #expect(page.note.stringValue.contains("apps no longer get it"))
        page.start(.cycleWidth)
        #expect(page.recorder(try key(kVK_Escape, [], "\u{1b}")) == nil)
        #expect(page.recording == nil && StripAction.cycleWidth.keys == "⌘E", "Escape changes nothing")
        // The bin: no shortcut, then niri's back with Restore Defaults.
        let bin = NSButton()
        bin.tag = Int(StripAction.cycleWidth.rawValue)
        page.clear(bin)
        #expect(StripAction.cycleWidth.chord == nil && page.keys[.cycleWidth]?.title == "Record Shortcut")
        #expect(page.note.stringValue.contains("has no shortcut"))
        bin.tag = 9999
        page.clear(bin)
        page.change(bin)
        #expect(page.recording == nil, "an unknown action does nothing")
        #expect(ShortcutsPage.note("", taken: [.overview]).hasSuffix("Another app holds ⌥⌘O: Makiniri cannot use it."))
        page.restoreDefaults()
        #expect(StripAction.cycleWidth.keys == "⌥⌘R" && page.note.stringValue.contains("back"))
        #expect(ShortcutsPage.chord(of: try key(kVK_PageUp, [.option, .command], "")).text == "⌥⌘⇞")
        #expect(ShortcutsPage.chord(key: 10, flags: [.option, .command], characters: nil).text == "⌥⌘#10")
        // Every icon named exists, or the group's is used.
        for action in StripAction.allCases {
            let named = NSImage(systemSymbolName: ShortcutCatalog.symbol(action), accessibilityDescription: nil)
            #expect(named != nil, "\(action) \(ShortcutCatalog.symbol(action))")
        }
        #expect(ShortcutsPage.symbol("no.such.symbol").size == .zero)
        for group in ShortcutGroup.allCases {
            #expect(NSImage(systemSymbolName: group.symbol, accessibilityDescription: nil) != nil, "\(group)")
        }
    }
}
