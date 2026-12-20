// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Settings' Shortcuts page, as macOS's Keyboard settings show theirs:
// each action with a tick to turn it off and its keys; double-click the
// keys, then type the new ones. Restore Defaults puts niri's back.

import AppKit
import Carbon.HIToolbox
import Tiling

@MainActor
final class ShortcutsTable: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let actions = KeyGuide.order
    let table = NSTableView()
    /// What the last change did, or how to make one.
    let note = SettingsWindow.note(ShortcutsTable.howTo)
    /// The action whose new keys are being typed.
    private(set) var recording: StripAction?
    private var monitor: Any?
    /// Every key typed in Makiniri's windows while waiting.
    private(set) lazy var recorder: (NSEvent) -> NSEvent? = { [unowned self] event in record(event) }
    private let defaults: UserDefaults
    private let tiling: TilingController

    static let howTo = "To change a shortcut, double-click its keys, then type the new ones. "
        + "Option-Command stands in for niri's Super key."

    init(defaults: UserDefaults, tiling: TilingController) {
        self.defaults = defaults
        self.tiling = tiling
        super.init()
        for (name, width) in [("on", 24.0), ("what", 330.0), ("keys", 110.0)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(name))
            column.width = width
            table.addTableColumn(column)
        }
        table.headerView = nil
        table.style = .inset
        table.usesAlternatingRowBackgroundColors = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(doubleClicked)
    }

    /// The page: the list, the note under it, and Restore Defaults.
    func page() -> NSView {
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.heightAnchor.constraint(equalToConstant: 340).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 520).isActive = true
        let restore = NSButton(title: "Restore Defaults", target: self, action: #selector(restoreDefaults))
        let stack = NSStackView(views: [note, scroll, restore])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        note.preferredMaxLayoutWidth = 520
        return stack
    }

    func numberOfRows(in tableView: NSTableView) -> Int { actions.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let action = actions[row]
        switch column?.identifier.rawValue {
        case "on":
            let box = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggled))
            box.state = action.chord == nil ? .off : .on
            box.tag = row
            return box
        case "keys":
            let keys = NSTextField(labelWithString: recording == action ? "Type the keys…" : action.keys)
            keys.alignment = .right
            return keys
        default:
            return NSTextField(labelWithString: action.summary)
        }
    }

    /// A tick: off takes the action's keys away, on gives niri's back.
    @objc func toggled(_ sender: NSButton) {
        let action = actions[sender.tag]
        if sender.state == .off {
            _ = Shortcuts.set(nil, for: action, in: defaults)
        } else {
            Shortcuts.reset(action, in: defaults)
        }
        finish("")
    }

    @objc func doubleClicked() {
        open(row: table.clickedRow)
    }

    /// A double-click on `row` waits for its new keys; one on no row
    /// (-1: the empty space under the list) does nothing.
    func open(row: Int) {
        if actions.indices.contains(row) { start(actions[row]) }
    }

    /// Wait for `action`'s new keys; the chords are let go meanwhile.
    func start(_ action: StripAction) {
        recording = action
        tiling.pauseShortcuts()
        monitor = monitor ?? NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: recorder)
        note.stringValue = "Type the new keys for “\(action.summary)”, or Escape to cancel."
        table.reloadData()
    }

    /// A key typed while waiting: Escape cancels, anything else is tried.
    func record(_ event: NSEvent) -> NSEvent? {
        guard let action = recording else { return event }
        guard event.keyCode != kVK_Escape else {
            finish("")
            return nil
        }
        switch Shortcuts.set(Self.chord(of: event), for: action, in: defaults) {
        case .fine: finish("")
        case .warn(let cost): finish(cost)
        case .refused(let why): finish(why + " Nothing changed.")
        }
        return nil
    }

    @objc func restoreDefaults() {
        Shortcuts.restore(defaults)
        finish("niri's shortcuts are back.")
    }

    /// Stop waiting, take the chords again, and say what happened.
    private func finish(_ said: String) {
        recording = nil
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        note.stringValue = Self.note(said, taken: tiling.shortcutsChanged())
        table.reloadData()
    }

    /// The note after a change: what it did, or how to make one, then the
    /// chords another app holds, which Makiniri cannot use.
    static func note(_ said: String, taken: [StripAction]) -> String {
        let held = taken.isEmpty ? "" : " Another app holds \(taken.map(\.keys).joined(separator: ", ")): "
            + "Makiniri cannot use it."
        return (said.isEmpty ? howTo : said) + held
    }

    /// The chord a key event is: its key, its modifiers as Carbon's
    /// flags, and how the key is written.
    static func chord(of event: NSEvent) -> Chord {
        chord(key: Int(event.keyCode), flags: event.modifierFlags, characters: event.charactersIgnoringModifiers)
    }

    /// A key without characters (a dead key) is written by its code.
    static func chord(key: Int, flags: NSEvent.ModifierFlags, characters: String?) -> Chord {
        let modifiers = [(NSEvent.ModifierFlags.control, controlKey), (.option, optionKey), (.shift, shiftKey),
                         (.command, cmdKey)].filter { flags.contains($0.0) }.reduce(0) { $0 | $1.1 }
        let glyph = special[key] ?? characters?.uppercased() ?? "#\(key)"
        return Chord(key: key, modifiers: modifiers, glyph: glyph)
    }

    /// How the keys without a letter are written.
    static let special: [Int: String] = [
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_Home: "↖", kVK_End: "↘", kVK_Return: "↩",
        kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦"
    ]
}
