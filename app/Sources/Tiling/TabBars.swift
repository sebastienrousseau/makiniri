// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's tab indicator: beside a tabbed column, a thin bar of one
// segment per tab, the tab showing filled. Makiniri's own click-through
// windows; it touches no other app.

import AppKit

/// A tabbed column as last laid out: its frame (AX coordinates), how
/// many tabs it holds, and which one shows, from 0.
public struct TabBar: Equatable, Sendable {
    public var frame: CGRect
    public var count: Int
    public var index: Int
}

/// One bar window per tabbed column, kept for reuse.
@MainActor
final class TabIndicator {
    static let width: CGFloat = 4
    /// The space between segments.
    static let space: CGFloat = 2
    private(set) var windows: [NSWindow] = []

    /// Draw a bar beside each column (on a primary display
    /// `primaryHeight` tall), and hide the bars left over.
    func show(_ bars: [TabBar], primaryHeight: CGFloat) {
        while windows.count < bars.count {
            windows.append(RingWindow.overlay())
        }
        for (window, bar) in zip(windows, bars) {
            // In the middle of the 12-point gap left of the column.
            let rect = CGRect(x: bar.frame.minX - 6 - Self.width / 2, y: primaryHeight - bar.frame.maxY,
                              width: Self.width, height: bar.frame.height)
            window.setFrame(rect, display: false)
            window.contentView?.layer?.sublayers = Self.segments(bar, height: rect.height)
            window.orderFrontRegardless()
        }
        windows.dropFirst(bars.count).forEach { $0.orderOut(nil) }
    }

    /// One rounded segment per tab, top to bottom, the one showing at
    /// full strength and full width, the others half as wide: the shape
    /// says which shows, not only the colour (beonux guidelines,
    /// Accessibility: shape first, colour second).
    static func segments(_ bar: TabBar, height: CGFloat) -> [CALayer] {
        let count = CGFloat(bar.count)
        let each = (height - space * (count - 1)) / count
        return (0..<bar.count).map { tab in
            let layer = CALayer()
            let top = height - CGFloat(tab) * (each + space)
            let wide = tab == bar.index ? width : width / 2
            layer.frame = CGRect(x: (width - wide) / 2, y: top - each, width: wide, height: each)
            layer.cornerRadius = wide / 2
            layer.backgroundColor = NSColor.controlAccentColor.cgColor
            layer.opacity = tab == bar.index ? 1 : 0.35
            return layer
        }
    }
}
