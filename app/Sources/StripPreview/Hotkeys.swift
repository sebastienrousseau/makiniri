// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Global shortcuts through Carbon's RegisterEventHotKey: public API that
// needs no event tap and no Input Monitoring grant, and consumes only
// the exact chords it registers (plan P1.5 replaces it with the real
// binding table).

import Carbon.HIToolbox

enum PreviewAction: UInt32, CaseIterable {
    case focusLeft = 1, focusRight, moveLeft, moveRight, cycleWidth, quit

    /// Control-Option plus a key; Shift added for moves.
    var chord: (key: Int, modifiers: Int) {
        let base = controlKey | optionKey
        switch self {
        case .focusLeft: return (kVK_ANSI_H, base)
        case .focusRight: return (kVK_ANSI_L, base)
        case .moveLeft: return (kVK_ANSI_H, base | shiftKey)
        case .moveRight: return (kVK_ANSI_L, base | shiftKey)
        case .cycleWidth: return (kVK_ANSI_R, base)
        case .quit: return (kVK_ANSI_Q, base)
        }
    }
}

@MainActor
enum Hotkeys {
    static var handler: ((PreviewAction) -> Void)?

    /// Register every chord. Returns the actions whose chord was taken.
    static func register(_ handler: @escaping (PreviewAction) -> Void) -> [PreviewAction] {
        self.handler = handler
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            MainActor.assumeIsolated {
                if let action = PreviewAction(rawValue: id.id) { Hotkeys.handler?(action) }
            }
            return noErr
        }, 1, &spec, nil, nil)
        return PreviewAction.allCases.filter { !registerChord(for: $0) }
    }

    private static func registerChord(for action: PreviewAction) -> Bool {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4D4B_5350), id: action.rawValue) // "MKSP"
        let status = RegisterEventHotKey(UInt32(action.chord.key), UInt32(action.chord.modifiers), id,
                                         GetApplicationEventTarget(), 0, &ref)
        return status == noErr
    }
}
