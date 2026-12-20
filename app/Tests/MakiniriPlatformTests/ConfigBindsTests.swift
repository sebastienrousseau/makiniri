// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's `binds` from the config file: each chord read into Carbon's key
// code and modifiers, one of Makiniri's own chords left to Makiniri, and
// a pressed bind running its command. The chord registered is one no
// person types (all four modifiers and F12), and is given back at once.

import Carbon.HIToolbox
import Testing
@testable import Tiling

extension WindowTests {
    @Test func aConfigBindRunsItsCommandAndLeavesMakinirisOwnChords() throws {
        let read = { (text: String) in KeyNames.chord(text).map { "\($0.key) \($0.modifiers)" } }
        #expect(read("Option+Command+H") == "\(kVK_ANSI_H) \(optionKey | cmdKey)")
        #expect(read("Control+Shift+h") == "\(kVK_ANSI_H) \(controlKey | shiftKey)", "a letter either case")
        #expect(read("Option+Command+Page_Down") == "\(kVK_PageDown) \(optionKey | cmdKey)")
        #expect(KeyNames.chord("Hyper+H") == nil && KeyNames.chord("Option+Nope") == nil)

        let rare = "Control+Option+Shift+Command+F12"
        let binds = [Bind(chord: "Option+Command+Left", command: "focus-first"), // Makiniri's focus-left
                     Bind(chord: "Option+Command+Nope", command: "focus-first"),
                     Bind(chord: rare, command: "workspace 2")]
        let usable = KeyNames.usable(binds)
        #expect(usable == [BoundKey(key: kVK_F12, modifiers: controlKey | optionKey | shiftKey | cmdKey,
                                    command: "workspace 2")])

        var ran: [String] = []
        #expect(Hotkeys.bind(binds) { ran.append($0) } == 0, "not registered while the shortcuts are not")
        var actions: [StripAction] = []
        #expect(Hotkeys.register { actions.append($0) } == [])
        defer { Hotkeys.unregister(); Hotkeys.bind([]) { _ in } }
        #expect(!Self.free(usable[0]), "the bind's chord is held")
        sendHotkey(Hotkeys.firstID)
        sendHotkey(Hotkeys.firstID + 1) // no such bind
        sendHotkey(StripAction.focusLeft.rawValue)
        #expect(ran == ["workspace 2"] && actions == [.focusLeft])
        #expect(Hotkeys.bind(binds) { ran.append("again \($0)") } == 1, "a reload while registered")
        sendHotkey(Hotkeys.firstID)
        #expect(ran.last == "again workspace 2")

        Hotkeys.unregister()
        #expect(Self.free(usable[0]), "given back with the shortcuts")
        #expect(Hotkeys.bound == usable, "kept for the next registration")
        #expect(Hotkeys.register { _ in } == [])
        #expect(!Self.free(usable[0]), "and taken again with them")
        sendHotkey(Hotkeys.firstID)
        #expect(ran.last == "again workspace 2" && ran.count == 3)
    }

    /// Whether macOS lets this process take the bind's chord now (it is
    /// given straight back).
    private static func free(_ bind: BoundKey) -> Bool {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x5445_5354), id: 1) // "TEST"
        let status = RegisterEventHotKey(UInt32(bind.key), UInt32(bind.modifiers), id,
                                         GetApplicationEventTarget(), 0, &ref)
        if let ref { UnregisterEventHotKey(ref) }
        return status == noErr
    }
}
