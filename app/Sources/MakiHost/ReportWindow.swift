// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A plain, selectable text window for the capability report.

import AppKit

@MainActor
enum ReportWindow {
    static func make() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 480),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Makiniri Capability Report"
        window.isReleasedWhenClosed = false
        let scroll = NSTextView.scrollableTextView()
        if let text = scroll.documentView as? NSTextView {
            text.isEditable = false
            text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        }
        window.contentView = scroll
        window.center()
        return window
    }

    static func show(_ report: String, in window: NSWindow) {
        let scroll = window.contentView as? NSScrollView
        (scroll?.documentView as? NSTextView)?.string = report
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
