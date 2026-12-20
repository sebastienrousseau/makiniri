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

    /// Option-Command plus an arrow, a digit, a bracket, Return, Page Up or
    /// Down, Home or End, minus or equals, a full stop or comma, a
    /// backslash, a backtick, Q, Z or /; Shift
    /// added for moves, Control for the stack, displays and numbered
    /// workspaces (niri's Mod+1 to 9, whose plain digits here set
    /// widths). Letters other than Q and Z (undo; Command-Z itself stays
    /// the app's) are left to apps (kitty uses Option-Command-K, R and S). While
    /// tiling these win over an app's own: browsers' Option-Command-Left
    /// and Right tab switching among them (the owner's choice, D21).
    /// In declaration order: `spec` is the row at `rawValue - 1`.
    private static let specs: [Spec] = {
        let base = optionKey | cmdKey
        let shift = base | shiftKey
        let stack = base | controlKey
        let screens = stack | shiftKey
        return [
            Spec(key: kVK_LeftArrow, modifiers: base, command: "focus-left", glyph: "←",
                  summary: "Focus the column on the left"),
            Spec(key: kVK_RightArrow, modifiers: base, command: "focus-right", glyph: "→",
                  summary: "Focus the column on the right"),
            Spec(key: kVK_LeftArrow, modifiers: shift, command: "move-left", glyph: "←",
                  summary: "Move the column left"),
            Spec(key: kVK_RightArrow, modifiers: shift, command: "move-right", glyph: "→",
                  summary: "Move the column right"),
            Spec(key: kVK_UpArrow, modifiers: base, command: "cycle-width", glyph: "↑",
                  summary: "Next width: quarters, thirds, half"),
            Spec(key: kVK_ANSI_Q, modifiers: base, command: nil, glyph: "Q",
                  summary: "Stop tiling, every window back"),
            Spec(key: kVK_DownArrow, modifiers: base, command: "toggle-full-width", glyph: "↓",
                  summary: "Full width, and back"),
            Spec(key: kVK_ANSI_Slash, modifiers: base, command: nil, glyph: "/",
                  summary: "Show these keys"),
            Spec(key: kVK_ANSI_1, modifiers: base, command: "share 0.25", glyph: "1",
                  summary: "Width: one quarter"),
            Spec(key: kVK_ANSI_2, modifiers: base, command: "share 0.5", glyph: "2",
                  summary: "Width: two quarters"),
            Spec(key: kVK_ANSI_3, modifiers: base, command: "share 0.75", glyph: "3",
                  summary: "Width: three quarters"),
            Spec(key: kVK_ANSI_4, modifiers: base, command: "share 1", glyph: "4",
                  summary: "Width: four quarters, the whole screen"),
            Spec(key: kVK_UpArrow, modifiers: stack, command: "focus-up", glyph: "↑",
                  summary: "Focus the window above in the column"),
            Spec(key: kVK_DownArrow, modifiers: stack, command: "focus-down", glyph: "↓",
                  summary: "Focus the window below in the column"),
            Spec(key: kVK_ANSI_LeftBracket, modifiers: base, command: "consume-or-expel-left",
                  glyph: "[", summary: "Stack into the column on the left, or take out"),
            Spec(key: kVK_ANSI_RightBracket, modifiers: base, command: "consume-or-expel-right",
                  glyph: "]", summary: "Stack into the column on the right, or take out"),
            Spec(key: kVK_Return, modifiers: base, command: nil, glyph: "↩",
                  summary: "Float the window, or tile it again"),
            Spec(key: kVK_PageUp, modifiers: base, command: "workspace-up", glyph: "⇞",
                  summary: "Show the workspace above"),
            Spec(key: kVK_PageDown, modifiers: base, command: "workspace-down", glyph: "⇟",
                  summary: "Show the workspace below"),
            Spec(key: kVK_PageUp, modifiers: shift, command: "move-to-workspace-up", glyph: "⇞",
                  summary: "Move the column to the workspace above"),
            Spec(key: kVK_PageDown, modifiers: shift, command: "move-to-workspace-down", glyph: "⇟",
                  summary: "Move the column to the workspace below"),
            Spec(key: kVK_LeftArrow, modifiers: stack, command: "focus-display-left", glyph: "←",
                  summary: "Focus the display on the left"),
            Spec(key: kVK_RightArrow, modifiers: stack, command: "focus-display-right", glyph: "→",
                  summary: "Focus the display on the right"),
            Spec(key: kVK_LeftArrow, modifiers: screens, command: "move-to-display-left", glyph: "←",
                  summary: "Move the column to the display on the left"),
            Spec(key: kVK_RightArrow, modifiers: screens, command: "move-to-display-right", glyph: "→",
                  summary: "Move the column to the display on the right"),
            Spec(key: kVK_ANSI_Period, modifiers: base, command: "center-column", glyph: ".",
                  summary: "Centre the column on the screen"),
            Spec(key: kVK_Home, modifiers: base, command: "focus-first", glyph: "↖",
                  summary: "Focus the first column"),
            Spec(key: kVK_End, modifiers: base, command: "focus-last", glyph: "↘",
                  summary: "Focus the last column"),
            Spec(key: kVK_Home, modifiers: shift, command: "move-first", glyph: "↖",
                  summary: "Move the column to the start"),
            Spec(key: kVK_End, modifiers: shift, command: "move-last", glyph: "↘",
                  summary: "Move the column to the end"),
            Spec(key: kVK_ANSI_Minus, modifiers: base, command: "width-by -0.1", glyph: "-",
                  summary: "Narrower by a tenth of the screen"),
            Spec(key: kVK_ANSI_Equal, modifiers: base, command: "width-by 0.1", glyph: "=",
                  summary: "Wider by a tenth of the screen"),
            Spec(key: kVK_ANSI_Backslash, modifiers: base, command: "toggle-tabbed", glyph: "\\",
                  summary: "Show the column as tabs, and back"),
            Spec(key: kVK_UpArrow, modifiers: shift, command: "cycle-height", glyph: "↑",
                  summary: "Next height in the column: thirds, half"),
            Spec(key: kVK_DownArrow, modifiers: shift, command: "reset-heights", glyph: "↓",
                  summary: "Equal heights in the column"),
            Spec(key: kVK_ANSI_Grave, modifiers: base, command: nil, glyph: "`",
                  summary: "Overview: every workspace, pick a window"),
            Spec(key: kVK_ANSI_Z, modifiers: base, command: "undo", glyph: "Z",
                  summary: "Undo the last layout change")
        ] + numbered(stack, "workspace", "Show workspace")
          + numbered(screens, "move-to-workspace", "Move the column to workspace")
          + [Spec(key: kVK_ANSI_0, modifiers: stack, command: "workspace-previous", glyph: "0",
                  summary: "Show the workspace shown before"),
             Spec(key: kVK_PageUp, modifiers: stack, command: "move-workspace-up", glyph: "⇞",
                  summary: "Move the workspace up the list"),
             Spec(key: kVK_PageDown, modifiers: stack, command: "move-workspace-down", glyph: "⇟",
                  summary: "Move the workspace down the list"),
             Spec(key: kVK_UpArrow, modifiers: screens, command: "move-up", glyph: "↑",
                  summary: "Move the window up its column"),
             Spec(key: kVK_DownArrow, modifiers: screens, command: "move-down", glyph: "↓",
                  summary: "Move the window down its column"),
             Spec(key: kVK_ANSI_Minus, modifiers: shift, command: "cycle-width-back", glyph: "-",
                  summary: "The width before"),
             Spec(key: kVK_ANSI_Equal, modifiers: shift, command: "expand-width", glyph: "=",
                  summary: "Widen to fill the room the columns on screen leave"),
             Spec(key: kVK_ANSI_Comma, modifiers: base, command: "center-visible", glyph: ",",
                  summary: "Centre the columns on screen, together"),
             Spec(key: kVK_Return, modifiers: shift, command: nil, glyph: "↩",
                  summary: "Focus between floating and tiled windows"),
             Spec(key: kVK_ANSI_Quote, modifiers: base, command: nil, glyph: "'",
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

    var chord: (key: Int, modifiers: Int) { (spec.key, spec.modifiers) }

    /// The model command for this action, if the model does it.
    var command: String? { spec.command }

    /// The chord as macOS menus write it.
    var keys: String {
        let mods = spec.modifiers
        return (mods & controlKey != 0 ? "⌃" : "") + "⌥" + (mods & shiftKey != 0 ? "⇧" : "") + "⌘" + spec.glyph
    }

    /// What it does, in a few words.
    var summary: String { spec.summary }

    /// The key itself, without its modifiers.
    var glyph: String { spec.glyph }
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

    /// Give every chord back to the system, so other apps may use it; the
    /// binds are kept for the next `register`.
    static func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        unbind()
        handler = nil
    }

    private static func registerChord(for action: StripAction) -> Bool {
        var ref: EventHotKeyRef?
        install()
        let id = EventHotKeyID(signature: signature, id: action.rawValue)
        let status = RegisterEventHotKey(UInt32(action.chord.key), UInt32(action.chord.modifiers), id,
                                         GetApplicationEventTarget(), 0, &ref)
        refs += [ref].compactMap { $0 }
        return status == noErr
    }
}
