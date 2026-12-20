// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The first-run welcome: what Makiniri does, an example strip to try
// before any permission (plan P1.10, Preview), the one permission it
// needs, the keys, and a button that starts tiling.

import AppKit
import Tiling

@MainActor
enum WelcomeWindow {
    static let summary = """
        \(HostApp.about)

        Try it below on example windows: Previous and Next, or the arrow keys. \
        Turning Tiling off in the menu, or Option-Command-Q, puts every window \
        back where it was. To try it on a few apps first, choose Try Layout \
        With in the menu.

        Start Tiling asks macOS for Accessibility the first time: allow \
        Makiniri in System Settings, then choose Start Tiling again.
        """

    /// `preview` is the example strip, left out when the model cannot run.
    static func make(target: AnyObject, start: Selector, later: Selector, preview: NSView?) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 300),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Welcome to Makiniri"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        let name = NSTextField(labelWithString: "Welcome to Makiniri")
        name.font = .systemFont(ofSize: 26, weight: .bold)
        let title = NSStackView(views: [KeyGuide.logo(size: 56), name])
        title.spacing = 14
        let body = NSTextField(wrappingLabelWithString: summary)
        body.preferredMaxLayoutWidth = 470
        let startButton = NSButton(title: "Start Tiling", target: target, action: start)
        startButton.keyEquivalent = "\r"
        let buttons = NSStackView(views: [NSButton(title: "Later", target: target, action: later), startButton])
        let stack = NSStackView(views: [title, body] + [preview].compactMap { $0 } + [KeyGuide.short(), buttons])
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
