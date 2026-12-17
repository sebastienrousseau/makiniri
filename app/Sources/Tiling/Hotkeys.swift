// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Global shortcuts through Carbon's RegisterEventHotKey: public API that
// needs no event tap and no Input Monitoring grant, and consumes only
// the exact chords it registers (plan P1.5 replaces it with the real
// binding table).

import Carbon.HIToolbox

enum StripAction: UInt32, CaseIterable {
    case focusLeft = 1, focusRight, moveLeft, moveRight, cycleWidth, quit, fullWidth, keys
    case quarter, half, threeQuarters, whole

    /// Control-Option plus an arrow, a digit, Q or /; Shift added for moves. Letters
    /// other than Q are left to apps (a terminal uses Control-Option-R).
    var chord: (key: Int, modifiers: Int) {
        let base = controlKey | optionKey
        switch self {
        case .focusLeft: return (kVK_LeftArrow, base)
        case .focusRight: return (kVK_RightArrow, base)
        case .moveLeft: return (kVK_LeftArrow, base | shiftKey)
        case .moveRight: return (kVK_RightArrow, base | shiftKey)
        case .cycleWidth: return (kVK_UpArrow, base)
        case .quit: return (kVK_ANSI_Q, base)
        case .fullWidth: return (kVK_DownArrow, base)
        case .keys: return (kVK_ANSI_Slash, base)
        case .quarter: return (kVK_ANSI_1, base)
        case .half: return (kVK_ANSI_2, base)
        case .threeQuarters: return (kVK_ANSI_3, base)
        case .whole: return (kVK_ANSI_4, base)
        }
    }

    /// The model command for this action; quitting and the key guide
    /// have none.
    var command: String? {
        switch self {
        case .focusLeft: "focus-left"
        case .focusRight: "focus-right"
        case .moveLeft: "move-left"
        case .moveRight: "move-right"
        case .cycleWidth: "cycle-width"
        case .fullWidth: "toggle-full-width"
        case .quarter: "share 0.25"
        case .half: "share 0.5"
        case .threeQuarters: "share 0.75"
        case .whole: "share 1"
        case .quit, .keys: nil
        }
    }

    /// The chord as macOS menus write it.
    var keys: String {
        let shift = chord.modifiers & shiftKey != 0 ? "⇧" : ""
        let key = switch self {
        case .focusLeft, .moveLeft: "←"
        case .focusRight, .moveRight: "→"
        case .cycleWidth: "↑"
        case .fullWidth: "↓"
        case .quit: "Q"
        case .keys: "/"
        case .quarter: "1"
        case .half: "2"
        case .threeQuarters: "3"
        case .whole: "4"
        }
        return "⌃⌥" + shift + key
    }

    /// What it does, in a few words.
    var summary: String {
        switch self {
        case .focusLeft: "Focus the column on the left"
        case .focusRight: "Focus the column on the right"
        case .moveLeft: "Move the column left"
        case .moveRight: "Move the column right"
        case .cycleWidth: "Next width: quarters, thirds, half"
        case .fullWidth: "Full width, and back"
        case .keys: "Show these keys"
        case .quarter: "Width: one quarter"
        case .half: "Width: two quarters"
        case .threeQuarters: "Width: three quarters"
        case .whole: "Width: four quarters, the whole screen"
        case .quit: "Stop tiling, every window back"
        }
    }
}

@MainActor
enum Hotkeys {
    static var handler: ((StripAction) -> Void)?
    private static var installed = false
    private static var refs: [EventHotKeyRef] = []

    /// Register every chord. Returns the actions whose chord was taken.
    static func register(_ handler: @escaping (StripAction) -> Void) -> [StripAction] {
        self.handler = handler
        if !installed {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                MainActor.assumeIsolated {
                    if let action = StripAction(rawValue: id.id) { Hotkeys.handler?(action) }
                }
                return noErr
            }, 1, &spec, nil, nil)
            installed = true
        }
        return StripAction.allCases.filter { !registerChord(for: $0) }
    }

    /// Give every chord back to the system, so other apps may use it.
    static func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        handler = nil
    }

    private static func registerChord(for action: StripAction) -> Bool {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4D4B_5350), id: action.rawValue) // "MKSP"
        let status = RegisterEventHotKey(UInt32(action.chord.key), UInt32(action.chord.modifiers), id,
                                         GetApplicationEventTarget(), 0, &ref)
        refs += [ref].compactMap { $0 }
        return status == noErr
    }
}
