// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Makiniri's proportions, one scale for every screen, from the golden
// ratio φ (1.618). Spaces are Fibonacci numbers, each about φ times the
// last, so they stay whole points; type grows by φ from macOS's 13-point
// body; a screen splits 38 to 62.

import AppKit

public enum Golden {
    /// φ, (1 + √5) / 2.
    public static let ratio = (1 + 5.0.squareRoot()) / 2

    /// Between a key and the next key.
    public static let hairline: CGFloat = 3
    /// Between a title and its subtitle.
    public static let tight: CGFloat = 5
    /// Between the lines of one item.
    public static let near: CGFloat = 8
    /// Between rows.
    public static let row: CGFloat = 13
    /// Between columns and groups.
    public static let group: CGFloat = 21
    /// A window's margins, and between its sections.
    public static let margin: CGFloat = 34
    /// The logo at the head of a screen.
    public static let logo: CGFloat = 55
    /// The spaces, smallest first.
    public static let spaces: [CGFloat] = [hairline, tight, near, row, group, margin, logo]

    /// macOS's body text.
    public static let body: CGFloat = 13
    /// A screen's title: the body times φ.
    public static let title: CGFloat = 21
    /// The welcome's display line: the title times φ.
    public static let display: CGFloat = 34
    /// Explanations under a name: macOS's small size, kept for
    /// legibility (13 / φ would be 8).
    public static let detail: CGFloat = NSFont.smallSystemFontSize

    /// A panel's corners, and a key's.
    public static let corner: CGFloat = 21
    public static let keyCorner: CGFloat = 5

    /// `whole` split at the golden section: the minor part (38%) and the
    /// major (62%), adding up to `whole`.
    public static func split(_ whole: CGFloat) -> (minor: CGFloat, major: CGFloat) {
        let major = (whole / ratio).rounded()
        return (whole - major, major)
    }

    /// The smallest whole that fits `minor` and `major` once split.
    public static func whole(fitting minor: CGFloat, _ major: CGFloat) -> CGFloat {
        // From just under the exact answer, up a point at a time: the
        // split rounds, so the exact answer can be a point off.
        var whole = (max(minor * ratio * ratio, major * ratio) - 2).rounded(.down)
        while split(whole).minor < minor || split(whole).major < major { whole += 1 }
        return whole
    }
}

/// Keys drawn as keys: each modifier and key on its own cap.
public enum KeyCaps {
    /// A cap is a title tall (21 points).
    public static let height = Golden.title
    static var font: NSFont { .systemFont(ofSize: Golden.body, weight: .medium) }

    /// The caps a written shortcut is drawn as: each modifier, then each
    /// key; "+" between words is left out.
    public static func split(_ keys: String) -> [String] {
        let marks = keys.prefix { "⌃⌥⇧⌘".contains($0) }.map(String.init)
        let rest = keys.dropFirst(marks.count).split(separator: " ").map(String.init)
        return marks + rest.filter { $0 != "+" }
    }

    /// A cap's width: its glyph with a little room, never narrower than
    /// it is tall.
    public static func width(_ cap: String) -> CGFloat {
        max(height, (cap.size(withAttributes: [.font: font]).width + 2 * Golden.tight).rounded(.up))
    }

    /// The caps side by side, drawn in the colours of wherever they show,
    /// light or dark.
    public static func image(_ caps: [String]) -> NSImage {
        let widths = caps.map(width)
        let total = widths.reduce(0, +) + Golden.hairline * CGFloat(max(caps.count - 1, 0))
        let image = NSImage(size: NSSize(width: total, height: height), flipped: false) { _ in
            var left: CGFloat = 0
            for (cap, width) in zip(caps, widths) {
                draw(cap, in: NSRect(x: left, y: 0, width: width, height: height))
                left += width + Golden.hairline
            }
            return true
        }
        image.accessibilityDescription = caps.joined(separator: " ")
        return image
    }

    private static func draw(_ cap: String, in box: NSRect) {
        let shape = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: Golden.keyCorner,
                                 yRadius: Golden.keyCorner)
        NSColor.quaternaryLabelColor.setFill()
        shape.fill()
        NSColor.tertiaryLabelColor.setStroke()
        shape.stroke()
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        let size = cap.size(withAttributes: attributes)
        cap.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2), withAttributes: attributes)
    }
}
