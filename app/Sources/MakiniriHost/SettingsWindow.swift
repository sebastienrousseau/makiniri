// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Settings… (Command-Comma): what is set once and left, out of the menu,
// laid out as macOS's own settings are: a toolbar of pages, and on each
// page a section name on the left with its controls on the right, each
// explained in a line of secondary text. The controls are the host's;
// this only places them.

import AppKit
import Tiling

@MainActor
enum SettingsWindow {
    /// One section: its name, and its controls and notes stacked.
    typealias Section = (title: String, views: [NSView])

    /// One page: its toolbar name and SF Symbol, an optional view above
    /// its sections, and the sections.
    struct Page {
        let title: String
        let symbol: String
        var header: NSView?
        let sections: [Section]
    }

    /// A page's width inside its margins: 610 points, a Fibonacci
    /// number, so the golden splits below are whole.
    static let width: CGFloat = 610
    /// The section names' column: the minor part of the minor part
    /// (610 → 233 → 89 and 144), the same on every page so the controls
    /// do not shift.
    static let names: CGFloat = Golden.split(Golden.split(width).minor).major
    /// The controls' column, the rest after a column gap; notes wrap to it.
    static let column: CGFloat = width - names - Golden.group

    static func make(_ pages: [Page]) -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        for page in pages {
            let item = NSTabViewItem(viewController: controller(page))
            item.label = page.title
            item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: page.title)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    /// A page's view: its header, then a grid of its sections.
    private static func controller(_ page: Page) -> NSViewController {
        let grid = NSGridView(views: page.sections.map { section in
            let name = NSTextField(labelWithString: section.title)
            name.font = .boldSystemFont(ofSize: Golden.body)
            let stack = NSStackView(views: section.views)
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = Golden.near
            stack.widthAnchor.constraint(equalToConstant: column).isActive = true
            return [name, stack]
        })
        grid.rowSpacing = Golden.margin
        grid.columnSpacing = Golden.group
        if !page.sections.isEmpty {
            grid.column(at: 0).width = names
        }
        (0..<grid.numberOfRows).forEach { grid.row(at: $0).yPlacement = .top }
        let body = NSStackView(views: [page.header, page.sections.isEmpty ? nil : grid].compactMap { $0 })
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = Golden.margin
        let edge = Golden.margin
        body.edgeInsets = NSEdgeInsets(top: edge, left: edge, bottom: edge, right: edge)
        body.widthAnchor.constraint(equalToConstant: width + 2 * edge).isActive = true
        let controller = NSViewController()
        controller.view = body
        controller.title = page.title
        controller.preferredContentSize = body.fittingSize
        return controller
    }

    /// A line of secondary text, wrapping to the controls' column.
    static func note(_ text: String = "") -> NSTextField {
        let field = Note(wrappingLabelWithString: text)
        field.isHidden = text.isEmpty
        field.textColor = .secondaryLabelColor
        field.preferredMaxLayoutWidth = column
        return field
    }

    /// A link: blue text, no border, as System Settings shows one.
    static func link(_ title: String, target: AnyObject, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.isBordered = false
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: NSColor.linkColor, .font: NSFont.systemFont(ofSize: NSFont.systemFontSize)
        ])
        return button
    }

    /// What Makiniri is, for someone opening it for the first time: its
    /// icon, its name and version, and one paragraph.
    static func header(version: String, about: String) -> NSView {
        let name = NSTextField(labelWithString: "Makiniri")
        name.font = .boldSystemFont(ofSize: Golden.title)
        let text = note(about)
        text.preferredMaxLayoutWidth = width - Golden.logo - Golden.group
        let release = note("Version \(version)")
        let words = NSStackView(views: [name, release, text])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = Golden.tight
        words.setCustomSpacing(Golden.near, after: release)
        let header = NSStackView(views: [KeyGuide.logo(size: Golden.logo), words])
        header.alignment = .top
        header.spacing = Golden.group
        return header
    }

    /// Every view on every page, shown or not.
    static func views(in tabs: NSTabViewController) -> [NSView] {
        var found: [NSView] = []
        var next = tabs.children.map(\.view)
        while let view = next.popLast() {
            found.append(view)
            next += view.subviews
        }
        return found
    }
}

/// A note that takes no room while it says nothing, so a section's
/// spacing stays even.
final class Note: NSTextField {
    override var stringValue: String {
        didSet { isHidden = stringValue.isEmpty }
    }
}
