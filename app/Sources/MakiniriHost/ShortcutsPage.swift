// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Settings' Shortcuts page: the actions in four groups, each with its
// icon, its name, a line of explanation where needed, and its keys drawn
// as keys. Click the keys, then type the new ones; the bin clears them.
// Restore Defaults puts niri's back.

import AppKit
import Carbon.HIToolbox
import Tiling

@MainActor
final class ShortcutsPage: NSObject {
    let groups = NSSegmentedControl(labels: ShortcutGroup.allCases.map(\.rawValue), trackingMode: .selectOne,
                                    target: nil, action: nil)
    let list = TopDown()
    /// What the last change did, or how to make one.
    let note = SettingsWindow.note(ShortcutsPage.howTo)
    /// The keys button of each action shown.
    private(set) var keys: [StripAction: NSButton] = [:]
    /// The action whose new keys are being typed.
    private(set) var recording: StripAction?
    private var monitor: Any?
    /// Every key typed in Makiniri's windows while waiting.
    private(set) lazy var recorder: (NSEvent) -> NSEvent? = { [unowned self] event in record(event) }
    private let defaults: UserDefaults
    private let tiling: TilingController

    /// A detail line's width: the list less its edges, the icon, the
    /// bin, the keys and the four gaps between them.
    static let words = SettingsWindow.width - 2 * Golden.row - Golden.group - Golden.group - SettingsWindow.names
        - 4 * Golden.row

    static let howTo = "Click a shortcut, then type the new keys. Option-Command stands in for niri's Super key."

    init(defaults: UserDefaults, tiling: TilingController) {
        self.defaults = defaults
        self.tiling = tiling
        super.init()
        for (index, group) in ShortcutGroup.allCases.enumerated() {
            groups.setImage(NSImage(systemSymbolName: group.symbol, accessibilityDescription: nil), forSegment: index)
            groups.setImageScaling(.scaleProportionallyDown, forSegment: index)
        }
        groups.selectedSegment = 0
        groups.target = self
        groups.action = #selector(showGroup)
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = Golden.row
        let edge = Golden.row
        list.edgeInsets = NSEdgeInsets(top: edge, left: edge, bottom: edge, right: edge)
        reload()
    }

    /// The group shown.
    var group: ShortcutGroup { ShortcutGroup.allCases[max(groups.selectedSegment, 0)] }

    /// The page: the groups, the list, the note and Restore Defaults.
    func page() -> NSView {
        let scroll = NSScrollView()
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        list.translatesAutoresizingMaskIntoConstraints = false
        list.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor).isActive = true
        // A golden rectangle as wide as the page: 610 by 377.
        let width = SettingsWindow.width
        scroll.widthAnchor.constraint(equalToConstant: width).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: (width / Golden.ratio).rounded()).isActive = true
        note.preferredMaxLayoutWidth = width
        let restore = NSButton(title: "Restore Defaults", target: self, action: #selector(restoreDefaults))
        let stack = NSStackView(views: [groups, scroll, note, restore])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = Golden.group
        return stack
    }

    @objc func showGroup() {
        reload()
    }

    /// The group's rows, drawn again.
    func reload() {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        keys = [:]
        for action in group.actions {
            list.addArrangedSubview(row(action))
        }
    }

    private func row(_ action: StripAction) -> NSView {
        let icon = NSImageView(image: Self.symbol(ShortcutCatalog.symbol(action)))
        icon.contentTintColor = .secondaryLabelColor
        icon.widthAnchor.constraint(equalToConstant: Golden.group).isActive = true
        let name = NSTextField(labelWithString: action.summary)
        var words: [NSView] = [name]
        if let detail = ShortcutCatalog.details[action] {
            let line = NSTextField(wrappingLabelWithString: detail)
            line.font = .systemFont(ofSize: Golden.detail)
            line.textColor = .secondaryLabelColor
            line.preferredMaxLayoutWidth = Self.words
            words.append(line)
        }
        let text = NSStackView(views: words)
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = Golden.hairline
        let bin = NSButton(image: Self.symbol("trash"), target: self, action: #selector(clear))
        bin.setAccessibilityLabel("Clear")
        bin.isBordered = false
        bin.tag = Int(action.rawValue)
        bin.toolTip = "Clear this shortcut"
        bin.widthAnchor.constraint(equalToConstant: Golden.group).isActive = true
        bin.isHidden = action.chord == nil
        let title = Self.keycap(action, recording: recording == action)
        let key = NSButton(title: title, target: self, action: #selector(change))
        if recording != action, let chord = action.chord {
            // Drawn as keys, as the key guide draws them.
            key.image = KeyCaps.image(KeyCaps.split(chord.text))
            key.imagePosition = .imageOnly
            key.isBordered = false
            key.setAccessibilityLabel(title)
        }
        key.tag = Int(action.rawValue)
        key.toolTip = "Click to change"
        keys[action] = key
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [icon, text, spacer, bin, key])
        row.alignment = .centerY
        row.spacing = Golden.row
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    /// An SF Symbol by name; an empty image for a name macOS lacks.
    static func symbol(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }

    /// The keys as drawn on the button, a space between each.
    static func keycap(_ action: StripAction, recording: Bool) -> String {
        guard !recording else { return "Type the keys…" }
        guard let chord = action.chord else { return "Record Shortcut" }
        let marks = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { chord.modifiers & $0.0 != 0 }.map(\.1)
        return (marks + [chord.glyph]).joined(separator: " ")
    }

    @objc func change(_ sender: NSButton) {
        StripAction(rawValue: UInt32(sender.tag)).map(start)
    }

    @objc func clear(_ sender: NSButton) {
        guard let action = StripAction(rawValue: UInt32(sender.tag)) else { return }
        _ = Shortcuts.set(nil, for: action, in: defaults)
        finish("“\(action.summary)” has no shortcut now.")
    }

    /// Wait for `action`'s new keys; the chords are let go meanwhile.
    func start(_ action: StripAction) {
        recording = action
        tiling.pauseShortcuts()
        monitor = monitor ?? NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: recorder)
        note.stringValue = "Type the new keys for “\(action.summary)”, or Escape to cancel."
        reload()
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
        reload()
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

/// A list that starts at the top when it scrolls.
final class TopDown: NSStackView {
    override var isFlipped: Bool { true }
}
