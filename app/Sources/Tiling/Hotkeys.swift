// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Global shortcuts through Carbon's RegisterEventHotKey: public API that
// needs no event tap and no Input Monitoring grant, and consumes only
// the exact chords it registers (plan P1.5 replaces it with the real
// binding table).

import Carbon.HIToolbox

public enum StripAction: UInt32, CaseIterable, Sendable {
    case focusLeft = 1, focusRight, moveLeft, moveRight, cycleWidth, quit, fullWidth, keys
    case quarter, half, threeQuarters, whole
    case focusUp, focusDown, stackLeft, stackRight, float
    case workspaceUp, workspaceDown, toWorkspaceUp, toWorkspaceDown
    case displayLeft, displayRight, toDisplayLeft, toDisplayRight
    case centerColumn, focusFirst, focusLast, moveFirst, moveLast, narrower, wider, tabbed
    case cycleHeight, resetHeights, overview, undo
    case workspace1, workspace2, workspace3, workspace4, workspace5, workspace6, workspace7, workspace8, workspace9
    case toWorkspace1, toWorkspace2, toWorkspace3, toWorkspace4, toWorkspace5
    case toWorkspace6, toWorkspace7, toWorkspace8, toWorkspace9
    case workspacePrevious, moveWorkspaceUp, moveWorkspaceDown, moveUp, moveDown
    case widthBack, expandWidth, centerVisible, floatFocus, scratchpad

    /// One action's chord, model command, key glyph and summary.
    struct Spec {
        let key: Int
        let modifiers: Int
        /// nil for actions the tiler handles itself (quit, keys, float,
        /// float focus, overview, scratchpad).
        let command: String?
        let glyph: String
        let summary: String
    }

    /// niri's default keys (its default-config.kdl), with Option-Command
    /// standing in for its Mod (Super) key: Option and Command sit side by
    /// side where Super is on a PC keyboard. niri's Ctrl layer (move) and
    /// Shift layer (displays, the other way) are kept as they are. Where
    /// macOS already owns the chord niri uses, niri's key gives way:
    /// Option-Command-W closes every window and -V moves a file in Finder,
    /// so tabs are on Backslash and floating on Return; Option-Command-D,
    /// -H and -M are macOS's and are not used. Command-Z itself stays the
    /// app's. While tiling these win over an app's own (browsers'
    /// Option-Command-Left and Right tab switching among them, D21); each
    /// can be changed in Settings (`Shortcuts`).
    /// In declaration order: `spec` is the row at `rawValue - 1`.
    private static let specs: [Spec] = {
        let mod = optionKey | cmdKey
        let ctrl = mod | controlKey
        let shift = mod | shiftKey
        let both = ctrl | shiftKey
        return [
            Spec(key: kVK_LeftArrow, modifiers: mod, command: "focus-left", glyph: "←",
                 summary: "Focus the column on the left"),
            Spec(key: kVK_RightArrow, modifiers: mod, command: "focus-right", glyph: "→",
                 summary: "Focus the column on the right"),
            Spec(key: kVK_LeftArrow, modifiers: ctrl, command: "move-left", glyph: "←",
                 summary: "Move the column left"),
            Spec(key: kVK_RightArrow, modifiers: ctrl, command: "move-right", glyph: "→",
                 summary: "Move the column right"),
            Spec(key: kVK_ANSI_R, modifiers: mod, command: "cycle-width", glyph: "R",
                 summary: "Next width: thirds, half, two thirds"),
            Spec(key: kVK_ANSI_Q, modifiers: mod, command: nil, glyph: "Q",
                 summary: "Stop tiling, every window back"),
            Spec(key: kVK_ANSI_F, modifiers: mod, command: "toggle-full-width", glyph: "F",
                 summary: "Full width, and back"),
            Spec(key: kVK_ANSI_Slash, modifiers: shift, command: nil, glyph: "/",
                 summary: "Show these keys"),
            Spec(key: kVK_ANSI_1, modifiers: shift, command: "share 0.25", glyph: "1",
                 summary: "Width: one quarter"),
            Spec(key: kVK_ANSI_2, modifiers: shift, command: "share 0.5", glyph: "2",
                 summary: "Width: half"),
            Spec(key: kVK_ANSI_3, modifiers: shift, command: "share 0.75", glyph: "3",
                 summary: "Width: three quarters"),
            Spec(key: kVK_ANSI_4, modifiers: shift, command: "share 1", glyph: "4",
                 summary: "Width: the whole screen"),
            Spec(key: kVK_UpArrow, modifiers: mod, command: "focus-up", glyph: "↑",
                 summary: "Focus the window above in the column"),
            Spec(key: kVK_DownArrow, modifiers: mod, command: "focus-down", glyph: "↓",
                 summary: "Focus the window below in the column"),
            Spec(key: kVK_ANSI_LeftBracket, modifiers: mod, command: "consume-or-expel-left", glyph: "[",
                 summary: "Stack into the column on the left, or take out"),
            Spec(key: kVK_ANSI_RightBracket, modifiers: mod, command: "consume-or-expel-right", glyph: "]",
                 summary: "Stack into the column on the right, or take out"),
            Spec(key: kVK_Return, modifiers: mod, command: nil, glyph: "↩",
                 summary: "Float the window, or tile it again"),
            Spec(key: kVK_PageUp, modifiers: mod, command: "workspace-up", glyph: "⇞",
                 summary: "Show the workspace above"),
            Spec(key: kVK_PageDown, modifiers: mod, command: "workspace-down", glyph: "⇟",
                 summary: "Show the workspace below"),
            Spec(key: kVK_PageUp, modifiers: ctrl, command: "move-to-workspace-up", glyph: "⇞",
                 summary: "Move the column to the workspace above"),
            Spec(key: kVK_PageDown, modifiers: ctrl, command: "move-to-workspace-down", glyph: "⇟",
                 summary: "Move the column to the workspace below"),
            Spec(key: kVK_LeftArrow, modifiers: shift, command: "focus-display-left", glyph: "←",
                 summary: "Focus the display on the left"),
            Spec(key: kVK_RightArrow, modifiers: shift, command: "focus-display-right", glyph: "→",
                 summary: "Focus the display on the right"),
            Spec(key: kVK_LeftArrow, modifiers: both, command: "move-to-display-left", glyph: "←",
                 summary: "Move the column to the display on the left"),
            Spec(key: kVK_RightArrow, modifiers: both, command: "move-to-display-right", glyph: "→",
                 summary: "Move the column to the display on the right"),
            Spec(key: kVK_ANSI_C, modifiers: mod, command: "center-column", glyph: "C",
                 summary: "Centre the column on the screen"),
            Spec(key: kVK_Home, modifiers: mod, command: "focus-first", glyph: "↖",
                 summary: "Focus the first column"),
            Spec(key: kVK_End, modifiers: mod, command: "focus-last", glyph: "↘",
                 summary: "Focus the last column"),
            Spec(key: kVK_Home, modifiers: ctrl, command: "move-first", glyph: "↖",
                 summary: "Move the column to the start"),
            Spec(key: kVK_End, modifiers: ctrl, command: "move-last", glyph: "↘",
                 summary: "Move the column to the end"),
            Spec(key: kVK_ANSI_Minus, modifiers: mod, command: "width-by -0.1", glyph: "-",
                 summary: "Narrower by a tenth of the screen"),
            Spec(key: kVK_ANSI_Equal, modifiers: mod, command: "width-by 0.1", glyph: "=",
                 summary: "Wider by a tenth of the screen"),
            Spec(key: kVK_ANSI_Backslash, modifiers: mod, command: "toggle-tabbed", glyph: "\\",
                 summary: "Show the column as tabs, and back"),
            Spec(key: kVK_ANSI_R, modifiers: both, command: "cycle-height", glyph: "R",
                 summary: "Next height in the column: thirds, half"),
            Spec(key: kVK_ANSI_R, modifiers: ctrl, command: "reset-heights", glyph: "R",
                 summary: "Equal heights in the column"),
            Spec(key: kVK_ANSI_O, modifiers: mod, command: nil, glyph: "O",
                 summary: "Overview: every workspace, pick a window"),
            Spec(key: kVK_ANSI_Z, modifiers: mod, command: "undo", glyph: "Z",
                 summary: "Undo the last layout change")
        ] + numbered(mod, "workspace", "Show workspace")
          + numbered(ctrl, "move-to-workspace", "Move the column to workspace")
          + [
            Spec(key: kVK_ANSI_0, modifiers: mod, command: "workspace-previous", glyph: "0",
                 summary: "Show the workspace shown before"),
            Spec(key: kVK_PageUp, modifiers: shift, command: "move-workspace-up", glyph: "⇞",
                 summary: "Move the workspace up the list"),
            Spec(key: kVK_PageDown, modifiers: shift, command: "move-workspace-down", glyph: "⇟",
                 summary: "Move the workspace down the list"),
            Spec(key: kVK_UpArrow, modifiers: ctrl, command: "move-up", glyph: "↑",
                 summary: "Move the window up its column"),
            Spec(key: kVK_DownArrow, modifiers: ctrl, command: "move-down", glyph: "↓",
                 summary: "Move the window down its column"),
            Spec(key: kVK_ANSI_R, modifiers: shift, command: "cycle-width-back", glyph: "R",
                 summary: "The width before"),
            Spec(key: kVK_ANSI_F, modifiers: ctrl, command: "expand-width", glyph: "F",
                 summary: "Widen to fill the room the columns on screen leave"),
            Spec(key: kVK_ANSI_C, modifiers: ctrl, command: "center-visible", glyph: "C",
                 summary: "Centre the columns on screen, together"),
            Spec(key: kVK_Return, modifiers: shift, command: nil, glyph: "↩",
                 summary: "Focus between floating and tiled windows"),
            Spec(key: kVK_ANSI_Quote, modifiers: mod, command: nil, glyph: "'",
                 summary: "Send the window to the scratchpad, or bring it back")]
    }()

    /// The digit keys 1 to 9, which macOS does not number in order.
    private static let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                                 kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]

    /// One row per workspace number, 1 to 9.
    private static func numbered(_ modifiers: Int, _ command: String, _ summary: String) -> [Spec] {
        digits.enumerated().map { index, key in
            Spec(key: key, modifiers: modifiers, command: "\(command) \(index + 1)",
                 glyph: String(index + 1), summary: "\(summary) \(index + 1)")
        }
    }

    /// The workspace number a numbered action goes to, if it is one.
    var workspaceNumber: Int? {
        let first = Int(StripAction.workspace1.rawValue)
        let offset = Int(rawValue) - first
        return (0..<18).contains(offset) ? offset % 9 + 1 : nil
    }

    // Every case has its row: `everyActionHasItsOwnRowAndChord` checks it.
    private var spec: Spec { Self.specs[Int(rawValue) - 1] }

    static var rows: Int { specs.count }

    /// niri's chord for this action.
    public var defaultChord: Chord { Chord(key: spec.key, modifiers: spec.modifiers, glyph: spec.glyph) }

    /// The chord in use: the person's (`Shortcuts`), or niri's; nil when
    /// the person turned the action off.
    public var chord: Chord? { Shortcuts.chosen[self] ?? defaultChord }

    /// The model command for this action, if the model does it.
    var command: String? { spec.command }

    /// The chord as macOS menus write it, or "Off".
    public var keys: String { chord?.text ?? "Off" }

    /// What it does, in a few words.
    public var summary: String { spec.summary }

    /// The key itself, without its modifiers.
    var glyph: String { chord?.glyph ?? "" }
}

@MainActor
enum Hotkeys {
    static var handler: ((StripAction) -> Void)?
    private static var installed = false
    private static var refs: [EventHotKeyRef] = []
    static let signature = OSType(0x4D4B_5350) // "MKSP"

    /// Register every chord, then the config's binds. Returns the actions
    /// whose chord was taken.
    static func register(_ handler: @escaping (StripAction) -> Void) -> [StripAction] {
        self.handler = handler
        let taken = StripAction.allCases.filter { !registerChord(for: $0) }
        registerBinds()
        return taken
    }

    /// Listen for the shortcuts, once.
    static func install() {
        if !installed {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                MainActor.assumeIsolated {
                    if let action = StripAction(rawValue: id.id) {
                        Hotkeys.handler?(action)
                    } else {
                        Hotkeys.pressed(id.id)
                    }
                }
                return noErr
            }, 1, &spec, nil, nil)
            installed = true
        }
    }

    /// Take the chords again after the person changed one: the binds and
    /// the handler stay. Returns the actions whose chord was taken.
    static func reload() -> [StripAction] {
        pause()
        return handler == nil ? [] : StripAction.allCases.filter { !registerChord(for: $0) }
    }

    /// Let every chord go while the person types a new one, so the keys
    /// reach the recorder; `reload` takes them again.
    static func pause() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
    }

    /// Give every chord back to the system, so other apps may use it; the
    /// binds are kept for the next `register`.
    static func unregister() {
        pause()
        unbind()
        handler = nil
    }

    private static func registerChord(for action: StripAction) -> Bool {
        var ref: EventHotKeyRef?
        install()
        let id = EventHotKeyID(signature: signature, id: action.rawValue)
        guard let chord = action.chord else { return true } // turned off: nothing to take
        let status = RegisterEventHotKey(UInt32(chord.key), UInt32(chord.modifiers), id,
                                         GetApplicationEventTarget(), 0, &ref)
        refs += [ref].compactMap { $0 }
        return status == noErr
    }
}
