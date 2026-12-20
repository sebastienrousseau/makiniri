// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's `binds` from the config file, as more global shortcuts beside
// Makiniri's own. The layout model has already read each chord into
// `Control+Option+Shift+Command+KEY` form and each action into a
// Makiniri command; this turns the chord into Carbon's key code and
// modifiers, and runs the command as `Makiniri msg action` does.
//
// Data: the binds registered, each with its chord and command, by id
// from `firstID`; the closure that runs a command.

import Carbon.HIToolbox

/// A config bind ready to register.
struct BoundKey: Equatable {
    let key: Int
    let modifiers: Int
    let command: String
}

enum KeyNames {
    /// The key codes by the names the config gives them.
    static let codes: [String: Int] = {
        let letters = zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init),
                          [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
                           kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
                           kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
                           kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z])
        let digits = zip("0123456789".map(String.init),
                         [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
                          kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9])
        let functions = zip((1...12).map { "F\($0)" },
                            [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                             kVK_F11, kVK_F12])
        let named: [(String, Int)] = [
            ("Left", kVK_LeftArrow), ("Right", kVK_RightArrow), ("Up", kVK_UpArrow), ("Down", kVK_DownArrow),
            ("Home", kVK_Home), ("End", kVK_End), ("Page_Up", kVK_PageUp), ("Page_Down", kVK_PageDown),
            ("Tab", kVK_Tab), ("Space", kVK_Space), ("Return", kVK_Return), ("Comma", kVK_ANSI_Comma),
            ("Period", kVK_ANSI_Period), ("Minus", kVK_ANSI_Minus), ("Equal", kVK_ANSI_Equal),
            ("Slash", kVK_ANSI_Slash), ("Semicolon", kVK_ANSI_Semicolon), ("Apostrophe", kVK_ANSI_Quote),
            ("BracketLeft", kVK_ANSI_LeftBracket), ("BracketRight", kVK_ANSI_RightBracket),
            ("Backslash", kVK_ANSI_Backslash), ("Grave", kVK_ANSI_Grave)
        ]
        return Dictionary(uniqueKeysWithValues: Array(letters) + Array(digits) + Array(functions) + named)
    }()

    static let modifiers = ["Control": controlKey, "Option": optionKey, "Shift": shiftKey, "Command": cmdKey]

    /// `Option+Command+H` as Carbon's key code and modifiers; nil for a
    /// key or modifier not known.
    static func chord(_ text: String) -> (key: Int, modifiers: Int)? {
        var parts = text.split(separator: "+").map(String.init)
        guard let key = parts.popLast().flatMap({ codes[$0.uppercased()] ?? codes[$0] }) else { return nil }
        let held = parts.map { modifiers[$0] }
        guard !held.contains(nil) else { return nil }
        return (key, held.compactMap(\.self).reduce(0, |))
    }

    /// The binds that can be registered: a known chord that is not one
    /// of Makiniri's own (whose keys keep their meaning).
    static func usable(_ binds: [Bind]) -> [BoundKey] {
        let own = Set(StripAction.allCases.compactMap(\.chord).map { "\($0.key) \($0.modifiers)" })
        return binds.compactMap { bind in
            chord(bind.chord).flatMap { chord in
                own.contains("\(chord.key) \(chord.modifiers)") ? nil
                    : BoundKey(key: chord.key, modifiers: chord.modifiers, command: bind.command)
            }
        }
    }
}

extension Hotkeys {
    /// Bind ids start here, past every action's.
    static let firstID: UInt32 = 1000
    /// The config's binds, registered while the shortcuts are.
    private(set) static var bound: [BoundKey] = []
    /// Runs a bind's command.
    static var onBind: ((String) -> Void)?
    private static var bindRefs: [EventHotKeyRef] = []

    /// Take the config's binds in place of the last ones; registered now
    /// if the shortcuts are, else when they next are. How many were
    /// registered.
    @discardableResult
    static func bind(_ binds: [Bind], run: @escaping (String) -> Void) -> Int {
        unbind()
        bound = KeyNames.usable(binds)
        onBind = run
        return handler == nil ? 0 : registerBinds()
    }

    /// Register the binds kept; how many were.
    @discardableResult
    static func registerBinds() -> Int {
        install()
        for (index, bind) in bound.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: signature, id: firstID + UInt32(index))
            RegisterEventHotKey(UInt32(bind.key), UInt32(bind.modifiers), id, GetApplicationEventTarget(), 0, &ref)
            bindRefs += [ref].compactMap(\.self)
        }
        return bindRefs.count
    }

    /// Give the binds' chords back to the system, keeping the binds.
    static func unbind() {
        bindRefs.forEach { UnregisterEventHotKey($0) }
        bindRefs.removeAll()
    }

    /// A pressed bind: run its command.
    static func pressed(_ id: UInt32) {
        let index = Int(id) - Int(firstID)
        if bound.indices.contains(index) { onBind?(bound[index].command) }
    }
}
