// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Settings… (Command-Comma): what is set once and left, out of the menu,
// laid out as macOS's own settings are: a label on the left, its
// controls on the right. The controls are the host's; this only places
// them.

import AppKit

@MainActor
enum SettingsWindow {
    /// One row: a label, and its controls stacked.
    typealias Row = (label: String, views: [NSView])

    static func make(_ rows: [Row]) -> NSWindow {
        let grid = NSGridView(views: rows.map { row in
            let label = NSTextField(labelWithString: row.label.isEmpty ? "" : row.label + ":")
            label.alignment = .right
            let stack = NSStackView(views: row.views)
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 6
            return [label, stack]
        })
        grid.rowSpacing = 14
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        (0..<grid.numberOfRows).forEach { grid.row(at: $0).yPlacement = .top }
        grid.translatesAutoresizingMaskIntoConstraints = false
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Makiniri Settings"
        window.isReleasedWhenClosed = false
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20)
        ])
        window.contentView = content
        window.setContentSize(content.fittingSize) // as large as its rows, no larger
        window.center()
        return window
    }

    /// A line of secondary text, wrapping.
    static func note(_ text: String = "") -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.textColor = .secondaryLabelColor
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        field.preferredMaxLayoutWidth = 320
        return field
    }
}
