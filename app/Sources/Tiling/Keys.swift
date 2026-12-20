// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The key guide, written from the chords themselves. Option-Shift-Command-/
// shows the few keys for every day (and so does the welcome window, and
// the panel for a few seconds the first time tiling starts); pressed
// again it shows every key, and a third time hides.

import AppKit

/// One line of the guide.
public struct KeyRow: Equatable, Sendable {
    public let keys: String
    public let summary: String
}

public enum KeyGuide {
    /// The app's icon at `size` points: the logo on Makiniri's screens.
    @MainActor public static func logo(size: CGFloat) -> NSImageView {
        let view = NSImageView(image: NSApp.applicationIconImage)
        view.imageScaling = .scaleProportionallyUpOrDown
        view.widthAnchor.constraint(equalToConstant: size).isActive = true
        view.heightAnchor.constraint(equalToConstant: size).isActive = true
        return view
    }

    /// A screen's header, as About's: the logo, Makiniri, and what the
    /// screen is, centred.
    @MainActor public static func header(subtitle: String) -> NSStackView {
        let name = NSTextField(labelWithString: "Makiniri")
        name.font = .boldSystemFont(ofSize: Golden.title)
        let what = NSTextField(labelWithString: subtitle)
        what.font = .systemFont(ofSize: Golden.body)
        what.textColor = .secondaryLabelColor
        let icon = logo(size: Golden.logo)
        let header = NSStackView(views: [icon, name, what])
        header.orientation = .vertical
        header.alignment = .centerX
        header.spacing = Golden.tight
        header.setCustomSpacing(Golden.row, after: icon)
        return header
    }

    /// The order the guide lists the shortcuts in: moving, workspaces,
    /// displays, stacking, sizing, niri's column actions, numbered
    /// workspaces, floating, help, then stopping last.
    public static let order: [StripAction] = [.focusLeft, .focusRight, .moveLeft, .moveRight,
                                       .workspaceUp, .workspaceDown, .toWorkspaceUp, .toWorkspaceDown,
                                       .workspacePrevious, .moveWorkspaceUp, .moveWorkspaceDown,
                                       .displayLeft, .displayRight, .toDisplayLeft, .toDisplayRight,
                                       .focusUp, .focusDown, .stackLeft, .stackRight, .moveUp, .moveDown,
                                       .cycleWidth, .widthBack, .expandWidth, .fullWidth,
                                       .quarter, .half, .threeQuarters, .whole,
                                       .centerColumn, .centerVisible, .focusFirst, .focusLast,
                                       .moveFirst, .moveLast,
                                       .narrower, .wider, .tabbed, .cycleHeight, .resetHeights, .overview, .undo]
        + StripAction.allCases.filter { $0.workspaceNumber != nil }
        + [.float, .floatFocus, .scratchpad, .keys, .quit]

    /// The keys for every day, a pair of directions on one line.
    public static var essentials: [KeyRow] {
        [pair(.focusLeft, .focusRight, "Focus left or right"),
         pair(.moveLeft, .moveRight, "Move the window left or right"),
         pair(.workspaceUp, .workspaceDown, "Workspace above or below"),
         KeyRow(keys: StripAction.cycleWidth.keys, summary: "Change the width"),
         KeyRow(keys: StripAction.fullWidth.keys, summary: "Full width, and back"),
         KeyRow(keys: StripAction.overview.keys, summary: "See every window"),
         KeyRow(keys: StripAction.undo.keys, summary: "Undo"),
         KeyRow(keys: StripAction.quit.keys, summary: "Stop tiling")]
    }

    /// The line under the everyday keys.
    public static var more: String { "Press \(StripAction.keys.keys) again for every key" }

    private static func pair(_ one: StripAction, _ other: StripAction, _ summary: String) -> KeyRow {
        // An action turned off drops out of its pair.
        KeyRow(keys: [one.keys, other.glyph].filter { !$0.isEmpty }.joined(separator: " "), summary: summary)
    }

    /// Every key, for the full guide.
    public static var rows: [KeyRow] {
        let swipe = KeyRow(keys: "⌥⌘ + swipe", summary: "Scroll the strip with two fingers")
        let chords = order.compactMap(row)
        return Array(chords.prefix(4)) + [swipe] + chords.dropFirst(4)
    }

    /// An action's row; workspaces 1 to 9 share one row each way, shown
    /// at workspace 1.
    static func row(_ action: StripAction) -> KeyRow? {
        switch action.workspaceNumber {
        case nil: KeyRow(keys: action.keys, summary: action.summary)
        case 1: KeyRow(keys: action.keys + "…9", summary: action.summary + " to 9")
        default: nil
        }
    }

    /// The everyday keys in one column, keys then summary.
    @MainActor
    public static func short() -> NSGridView {
        let grid = NSGridView(views: essentials.map(cells))
        proportion(grid, halves: 1)
        return grid
    }

    /// Every row in the system fonts, in two halves side by side, so the
    /// guide fits a laptop screen: keys and summary, then the second
    /// half's keys and summary.
    @MainActor
    public static func grid() -> NSGridView {
        // An odd count gets an empty row, so the halves match.
        let all = rows + Array(repeating: KeyRow(keys: "", summary: ""), count: rows.count % 2)
        let half = all.count / 2
        let grid = NSGridView(views: (0..<half).map { line in cells(all[line]) + cells(all[line + half]) })
        proportion(grid, halves: 2)
        return grid
    }

    /// Each half's keys and summary split 38 to 62, the halves a margin
    /// apart, rows a row apart. The keys stand at the right of theirs, a
    /// group's space from what they do, so the room is outside the pair.
    @MainActor
    static func proportion(_ grid: NSGridView, halves: Int) {
        grid.rowSpacing = Golden.row
        grid.columnSpacing = 0
        grid.rowAlignment = .none
        let widest = { (column: Int) in
            (0..<grid.numberOfRows).compactMap { grid.cell(atColumnIndex: column, rowIndex: $0).contentView }
                .map(\.fittingSize.width).reduce(0, max)
        }
        for half in 0..<halves {
            let keys = 2 * half, summary = keys + 1
            let (minor, major) = Golden.split(Golden.whole(fitting: widest(keys) + Golden.group, widest(summary)))
            grid.column(at: keys).width = minor - Golden.group
            grid.column(at: keys).trailingPadding = Golden.group
            grid.column(at: keys).xPlacement = .trailing
            grid.column(at: summary).width = major
            if half > 0 { grid.column(at: keys).leadingPadding = Golden.margin }
        }
        (0..<grid.numberOfRows).forEach { grid.row(at: $0).yPlacement = .center }
    }

    @MainActor
    private static func cells(_ row: KeyRow) -> [NSView] {
        let keys = NSImageView(image: KeyCaps.image(KeyCaps.split(row.keys)))
        let summary = NSTextField(labelWithString: row.summary)
        summary.font = .systemFont(ofSize: Golden.body)
        return [keys, summary]
    }
}

/// A heads-up panel with the key guide, over every app and never
/// taking focus or clicks.
@MainActor
final class KeyOverlay {
    let panel: NSPanel
    private var hideTimer: Timer?
    /// Watches for a click anywhere or Escape while shown.
    private var dismissWatch: Any?
    /// A click anywhere hides it, and so does Escape; it never takes
    /// focus, so the click still goes where it was aimed.
    private(set) lazy var dismissal: (NSEvent) -> Void = { [unowned self] event in
        if event.type != .keyDown || event.keyCode == 53 { hide() }
    }
    /// Showing every key, not only the everyday ones.
    private(set) var expanded = false

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        fill(KeyGuide.short(), footer: KeyGuide.more)
    }

    /// Put `grid` in the panel, under the title and above `footer`.
    private func fill(_ grid: NSGridView, footer: String?) {
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = Golden.corner
        effect.layer?.masksToBounds = true
        let title = KeyGuide.header(subtitle: "Keyboard Shortcuts")
        var views: [NSView] = [title, grid]
        if let footer {
            let note = NSTextField(labelWithString: footer)
            note.textColor = .secondaryLabelColor
            views.append(note)
        }
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = Golden.group
        stack.setCustomSpacing(Golden.margin, after: title)
        let edge = Golden.margin
        stack.edgeInsets = NSEdgeInsets(top: edge, left: edge, bottom: edge, right: edge)
        stack.translatesAutoresizingMaskIntoConstraints = false
        // As wide as its widest part and both margins: a stack left to
        // fit itself gives the margins away to a wide grid.
        let widest = views.map(\.fittingSize.width).reduce(0, max)
        stack.widthAnchor.constraint(equalToConstant: widest + 2 * edge).isActive = true
        effect.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            stack.topAnchor.constraint(equalTo: effect.topAnchor),
            stack.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        panel.contentView = effect
        panel.setContentSize(stack.fittingSize)
    }

    var isShown: Bool { panel.isVisible }

    /// The everyday keys, then every key, then nothing.
    func toggle() {
        if !isShown {
            fill(KeyGuide.short(), footer: KeyGuide.more) // the shortcuts as they are now
            show(for: nil)
        } else if !expanded {
            expanded = true
            fill(KeyGuide.grid(), footer: nil)
            show(for: nil)
        } else {
            hide()
        }
    }

    /// Show it centred on the main display; hide after `seconds`, if given.
    func show(for seconds: TimeInterval?) {
        if let screen = NSScreen.main?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2))
        }
        panel.orderFrontRegardless()
        dismissWatch = dismissWatch ?? NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown], handler: dismissal)
        hideTimer?.invalidate()
        hideTimer = seconds.map { seconds in
            Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.hide() }
            }
        }
    }

    func hide() {
        hideTimer?.invalidate()
        hideTimer = nil
        dismissWatch.map(NSEvent.removeMonitor)
        dismissWatch = nil
        panel.orderOut(nil)
        if expanded {
            expanded = false
            fill(KeyGuide.short(), footer: KeyGuide.more)
        }
    }
}
