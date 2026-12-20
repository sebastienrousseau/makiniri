// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's overview, as plan P2.3 first slice: every workspace's columns
// laid out as buttons naming each window's app, with its icon. It needs
// no screen capture and shows no window title (rule 5). A click focuses
// that window, showing its workspace; Escape or the chord again closes.
// The keys work too, as in niri's overview: the arrows (or H, J, K, L)
// move the selection, which starts on the focused window, and Return
// or Space picks it.

import AppKit
import Carbon.HIToolbox

/// A window in the overview: where the model keeps it and its app's
/// name (nil when the app has gone) and icon.
struct OverviewItem {
    let place: Place
    let app: String?
    let icon: NSImage?
}

/// A panel that can take keys without activating Makiniri.
final class OverviewWindow: NSPanel {
    var onCancel: (() -> Void)?
    /// A key pressed; whether it was used.
    var onKey: ((Int) -> Bool)?

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        if onKey?(Int(event.keyCode)) != true { super.keyDown(with: event) }
    }
}

/// Where a button is: its workspace row, column and place in the column.
struct OverviewCell: Equatable {
    let row: Int
    let column: Int
    let slot: Int
}

@MainActor
final class OverviewPanel {
    let panel: OverviewWindow
    /// Told the window picked.
    var onPick: ((Int) -> Void)?
    private(set) var buttons: [NSButton] = []
    /// Each button's place, in the same order.
    private(set) var cells: [OverviewCell] = []
    /// The button the keys have chosen.
    private(set) var selected: Int?
    private(set) var headings: [String] = []
    /// Presentation mode (P1.17): icons only, no app name on screen.
    var iconsOnly = false

    init() {
        panel = OverviewWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onCancel = { [unowned self] in hide() }
        panel.onKey = { [unowned self] key in press(key) }
    }

    var isShown: Bool { panel.isVisible }

    /// Lay out `items` (in the model's order) and show the panel, centred
    /// on the main display, with the `focused` window selected.
    func show(_ items: [OverviewItem], focused: Int? = nil) {
        buttons = []
        cells = []
        let groups = Dictionary(grouping: items) { [$0.place.display, $0.place.workspace] }
            .sorted { $0.key.lexicographicallyPrecedes($1.key) }
        let displays = Set(items.map(\.place.display)).count
        headings = groups.map { group in
            let (display, workspace) = (group.key[0] + 1, group.key[1] + 1)
            return displays > 1 ? "Display \(display), workspace \(workspace)" : "Workspace \(workspace)"
        }
        let rows = zip(groups, headings).enumerated().map { index, pair in row(index, pair.1, pair.0.value) }
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Golden.group
        let edge = Golden.margin
        stack.edgeInsets = NSEdgeInsets(top: edge, left: edge, bottom: edge, right: edge)
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = Golden.corner
        effect.addSubview(stack)
        panel.contentView = effect
        panel.setContentSize(stack.fittingSize)
        stack.frame = CGRect(origin: .zero, size: stack.fittingSize)
        panel.center()
        select(buttons.firstIndex { $0.tag == focused } ?? (buttons.isEmpty ? nil : 0))
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        panel.orderOut(nil)
    }

    /// A workspace: its heading over its columns side by side, each
    /// column its windows top to bottom.
    private func row(_ index: Int, _ heading: String, _ items: [OverviewItem]) -> NSView {
        let title = NSTextField(labelWithString: heading)
        title.font = .boldSystemFont(ofSize: Golden.body)
        let columns = Dictionary(grouping: items, by: \.place.column).sorted { $0.key < $1.key }
        let views = columns.enumerated().map { column, pair in
            let stack = NSStackView(views: pair.value.enumerated().map { slot, item in
                cells.append(OverviewCell(row: index, column: column, slot: slot))
                return button(item)
            })
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = Golden.near
            return stack as NSView
        }
        let strip = NSStackView(views: views)
        strip.alignment = .top
        strip.spacing = Golden.row
        let stack = NSStackView(views: [title, strip])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Golden.near
        return stack
    }

    private func button(_ item: OverviewItem) -> NSButton {
        let name = item.app ?? "App"
        let button = NSButton(title: iconsOnly ? "" : name, target: self, action: #selector(picked(_:)))
        button.tag = item.place.id
        button.image = item.icon
        button.imagePosition = iconsOnly ? .imageOnly : .imageLeading
        button.setAccessibilityLabel(name) // spoken, never drawn
        button.bezelStyle = .flexiblePush
        buttons.append(button)
        return button
    }

    @objc private func picked(_ sender: NSButton) {
        hide()
        onPick?(sender.tag)
    }

    /// Move the selection by a key, or pick it; whether the key was one.
    func press(_ key: Int) -> Bool {
        switch key {
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space:
            if let selected { picked(buttons[selected]) }
        case kVK_LeftArrow, kVK_ANSI_H: select(step(column: -1))
        case kVK_RightArrow, kVK_ANSI_L: select(step(column: 1))
        case kVK_UpArrow, kVK_ANSI_K: select(step(slot: -1))
        case kVK_DownArrow, kVK_ANSI_J: select(step(slot: 1))
        default: return false
        }
        return true
    }

    /// The button beside the selection: the next column in its row (the
    /// nearest place in it), or the next window down or up, crossing to
    /// the next workspace; the selection itself at an edge.
    private func step(column: Int = 0, slot: Int = 0) -> Int? {
        guard let selected else { return nil }
        let now = cells[selected]
        let target: [OverviewCell]
        if column != 0 {
            target = cells.filter { $0.row == now.row && $0.column == now.column + column }
            return index(of: target.last { $0.slot <= now.slot } ?? target.first) ?? selected
        }
        let next = OverviewCell(row: now.row, column: now.column, slot: now.slot + slot)
        if let index = index(of: next) { return index }
        target = cells.filter { $0.row == now.row + slot }
        let column = target.last { $0.column <= now.column }?.column
        let landing = target.filter { $0.column == column }
        return index(of: slot > 0 ? landing.first : landing.last) ?? selected
    }

    private func index(of cell: OverviewCell?) -> Int? {
        cell.flatMap { cells.firstIndex(of: $0) }
    }

    private func select(_ index: Int?) {
        selected = index
        for (place, button) in buttons.enumerated() {
            button.bezelColor = place == index ? .controlAccentColor : nil
        }
    }
}
