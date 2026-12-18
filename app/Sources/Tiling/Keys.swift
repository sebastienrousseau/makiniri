// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The key guide: every shortcut tiling registers, written from the
// chords themselves, shown in a heads-up panel (Option-Command-/, and for
// a few seconds the first time tiling starts) and in the welcome window.

import AppKit

/// One line of the guide.
public struct KeyRow: Equatable, Sendable {
    public let keys: String
    public let summary: String
}

public enum KeyGuide {
    /// The order the guide lists the shortcuts in: moving, workspaces,
    /// displays, stacking, sizing, niri's column actions, numbered
    /// workspaces, floating, help, then stopping last.
    static let order: [StripAction] = [.focusLeft, .focusRight, .moveLeft, .moveRight,
                                       .workspaceUp, .workspaceDown, .toWorkspaceUp, .toWorkspaceDown,
                                       .displayLeft, .displayRight, .toDisplayLeft, .toDisplayRight,
                                       .focusUp, .focusDown, .stackLeft, .stackRight,
                                       .cycleWidth, .fullWidth, .quarter, .half, .threeQuarters, .whole,
                                       .centerColumn, .focusFirst, .focusLast, .moveFirst, .moveLast,
                                       .narrower, .wider, .tabbed, .cycleHeight, .resetHeights, .overview, .undo]
        + StripAction.allCases.filter { $0.workspaceNumber != nil }
        + [.float, .keys, .quit]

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

    /// The rows in the system fonts, in two halves side by side, so the
    /// guide fits a laptop screen: keys and summary, then the second
    /// half's keys and summary.
    @MainActor
    public static func grid() -> NSGridView {
        // An odd count gets an empty row, so the halves match.
        let all = rows + Array(repeating: KeyRow(keys: "", summary: ""), count: rows.count % 2)
        let half = all.count / 2
        let grid = NSGridView(views: (0..<half).map { line in cells(all[line]) + cells(all[line + half]) })
        grid.columnSpacing = 20
        grid.rowSpacing = 8
        return grid
    }

    @MainActor
    private static func cells(_ row: KeyRow) -> [NSView] {
        let keys = NSTextField(labelWithString: row.keys)
        keys.font = .monospacedSystemFont(ofSize: 15, weight: .semibold)
        return [keys, NSTextField(labelWithString: row.summary)]
    }
}

/// A heads-up panel with the key guide, over every app and never
/// taking focus or clicks.
@MainActor
final class KeyOverlay {
    let panel: NSPanel
    private var hideTimer: Timer?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 18
        effect.layer?.masksToBounds = true
        let title = NSTextField(labelWithString: "Makiniri")
        title.font = .boldSystemFont(ofSize: 17)
        let stack = NSStackView(views: [title, KeyGuide.grid()])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 26, bottom: 22, right: 26)
        stack.translatesAutoresizingMaskIntoConstraints = false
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

    func toggle() {
        if isShown { hide() } else { show(for: nil) }
    }

    /// Show it centred on the main display; hide after `seconds`, if given.
    func show(for seconds: TimeInterval?) {
        if let screen = NSScreen.main?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2))
        }
        panel.orderFrontRegardless()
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
        panel.orderOut(nil)
    }
}
