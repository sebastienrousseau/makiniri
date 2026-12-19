// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's overview, as plan P2.3 first slice: every workspace's columns
// laid out as buttons naming each window's app, with its icon. It needs
// no screen capture and shows no window title (rule 5). A click focuses
// that window, showing its workspace; Escape or the chord again closes.

import AppKit

/// A window in the overview: where the model keeps it and its app's
/// name (nil when the app has gone) and icon.
struct OverviewItem {
    let place: Place
    let app: String?
    let icon: NSImage?
}

/// A panel that can take Escape without activating Makiniri.
final class OverviewWindow: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

@MainActor
final class OverviewPanel {
    let panel: OverviewWindow
    /// Told the window picked.
    var onPick: ((Int) -> Void)?
    private(set) var buttons: [NSButton] = []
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
    }

    var isShown: Bool { panel.isVisible }

    /// Lay out `items` (in the model's order) and show the panel, centred
    /// on the main display.
    func show(_ items: [OverviewItem]) {
        buttons = []
        let groups = Dictionary(grouping: items) { [$0.place.display, $0.place.workspace] }
            .sorted { $0.key.lexicographicallyPrecedes($1.key) }
        let displays = Set(items.map(\.place.display)).count
        headings = groups.map { group in
            let (display, workspace) = (group.key[0] + 1, group.key[1] + 1)
            return displays > 1 ? "Display \(display), workspace \(workspace)" : "Workspace \(workspace)"
        }
        let rows = zip(groups, headings).map { group, heading in row(heading, group.value) }
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 26, bottom: 22, right: 26)
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 18
        effect.addSubview(stack)
        panel.contentView = effect
        panel.setContentSize(stack.fittingSize)
        stack.frame = CGRect(origin: .zero, size: stack.fittingSize)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        panel.orderOut(nil)
    }

    /// A workspace: its heading over its columns side by side, each
    /// column its windows top to bottom.
    private func row(_ heading: String, _ items: [OverviewItem]) -> NSView {
        let title = NSTextField(labelWithString: heading)
        title.font = .boldSystemFont(ofSize: 15)
        let columns = Dictionary(grouping: items, by: \.place.column).sorted { $0.key < $1.key }
        let views = columns.map { column in
            let stack = NSStackView(views: column.value.map(button))
            stack.orientation = .vertical
            stack.alignment = .leading
            return stack as NSView
        }
        let strip = NSStackView(views: views)
        strip.alignment = .top
        strip.spacing = 14
        let stack = NSStackView(views: [title, strip])
        stack.orientation = .vertical
        stack.alignment = .leading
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
}
