// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What tiling shows of itself: a ring around the focused column, as
// niri's focus border, and the strip drawn small in the menu bar. Both
// are Makiniri's own windows and images; neither touches another app.

import AppKit

/// The strip as last laid out: column frames in strip order (AX
/// coordinates, top-left origin) and the focused column's index.
public struct TileLayout: Equatable, Sendable {
    public var columns: [CGRect]
    public var focus: Int?

    public init(columns: [CGRect] = [], focus: Int? = nil) {
        self.columns = columns
        self.focus = focus
    }

    /// The focused column's frame, if there is one.
    public var focusedFrame: CGRect? {
        focus.flatMap { columns.indices.contains($0) ? columns[$0] : nil }
    }
}

/// A click-through, borderless window that draws only a rounded border,
/// just outside the focused window, in the system accent colour.
@MainActor
final class FocusRing {
    static let width: CGFloat = 4
    let window: NSWindow

    init() {
        window = RingWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let view = NSView()
        view.wantsLayer = true
        view.layer?.borderWidth = Self.width
        view.layer?.cornerRadius = 12
        view.layer?.borderColor = NSColor.controlAccentColor.cgColor
        window.contentView = view
    }

    /// Draw around `rect` (AX coordinates on a primary display
    /// `primaryHeight` tall), or hide when there is nothing focused.
    func show(around rect: CGRect?, primaryHeight: CGFloat) {
        guard let rect else { return window.orderOut(nil) }
        let outset = rect.insetBy(dx: -Self.width, dy: -Self.width)
        let cocoa = CGRect(x: outset.minX, y: primaryHeight - outset.maxY, width: outset.width, height: outset.height)
        window.setFrame(cocoa, display: true, animate: window.isVisible)
        window.orderFrontRegardless()
    }
}

/// A window AppKit does not push below the menu bar: the ring goes
/// exactly where the focused window is.
final class RingWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

/// The strip drawn for the menu bar: each column a rounded bar, the
/// focused one filled. A template image, so it follows light and dark.
public enum StripIcon {
    static let size = NSSize(width: 36, height: 16)

    public static func image(_ layout: TileLayout) -> NSImage {
        let image = NSImage(size: size, flipped: false) { bounds in
            draw(layout, in: bounds)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Makiniri: \(layout.columns.count) columns"
        return image
    }

    /// Bars in proportion to the columns, scaled to fit `bounds`.
    static func bars(_ layout: TileLayout, in bounds: CGRect) -> [CGRect] {
        guard let first = layout.columns.first, let last = layout.columns.last else { return [] }
        let span = max(last.maxX - first.minX, 1)
        let scale = (bounds.width - 2) / span
        return layout.columns.map { column in
            let x = bounds.minX + 1 + (column.minX - first.minX) * scale
            let width = max(column.width * scale - 1, 1.5)
            return CGRect(x: x, y: bounds.minY + 2, width: width, height: bounds.height - 4)
        }
    }

    private static func draw(_ layout: TileLayout, in bounds: CGRect) {
        NSColor.black.set()
        for (index, bar) in bars(layout, in: bounds).enumerated() {
            let path = NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5)
            if index == layout.focus { path.fill() } else { path.lineWidth = 1; path.stroke() }
        }
    }
}
