// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The first-run welcome: what Makiniri does, the one permission it needs,
// the keys, and a button that starts tiling.

import AppKit
import Tiling

@MainActor
enum WelcomeWindow {
    static let summary = """
        Makiniri lays your windows out as niri does: one column per window, \
        side by side in a strip that scrolls to keep the focused one in view. \
        Stop Tiling, or Option-Command-Q, puts every window back where it was. \
        To try it on a few apps first, choose Try Layout With in the menu.

        Start Tiling asks macOS for Accessibility the first time: allow \
        Makiniri in System Settings, then choose Start Tiling again.
        """

    static func make(target: AnyObject, start: Selector, later: Selector) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 300),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Welcome to Makiniri"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        let title = NSTextField(labelWithString: "Welcome to Makiniri")
        title.font = .systemFont(ofSize: 26, weight: .bold)
        let body = NSTextField(wrappingLabelWithString: summary)
        body.preferredMaxLayoutWidth = 470
        let startButton = NSButton(title: "Start Tiling", target: target, action: start)
        startButton.keyEquivalent = "\r"
        let buttons = NSStackView(views: [NSButton(title: "Later", target: target, action: later), startButton])
        let stack = NSStackView(views: [title, body, KeyGuide.short(), buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 40, left: 26, bottom: 24, right: 26)
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        window.center()
        return window
    }
}
