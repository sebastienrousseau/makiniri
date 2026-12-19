// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What tiling shows of itself: a ring around the focused column, as
// niri's focus border, and the strip drawn small in the menu bar. Both
// are Makiniri's own windows and images; neither touches another app.

import AppKit

/// The strip as last laid out: window frames column by column, top to
/// bottom (AX coordinates, top-left origin), and the focused window's
/// index.
public struct TileLayout: Equatable, Sendable {
    public var windows: [CGRect]
    public var focus: Int?
    /// Each tabbed column shown, for its indicator.
    public var tabs: [TabBar]
    /// The focused window's app, by name (never a window's title).
    public var focusedApp: String?
    /// The focused column's place from 0 and the strip's column count, as
    /// the model says: columns far off screen are parked, not framed.
    public var column: ColumnPlace?

    public init(windows: [CGRect] = [], focus: Int? = nil, tabs: [TabBar] = [], focusedApp: String? = nil,
                column: ColumnPlace? = nil) {
        self.windows = windows
        self.focus = focus
        self.tabs = tabs
        self.focusedApp = focusedApp
        self.column = column
    }

    /// The focused window's frame, if there is one.
    public var focusedFrame: CGRect? {
        focus.flatMap { windows.indices.contains($0) ? windows[$0] : nil }
    }

    /// How many columns: windows stacked in one share its left edge.
    public var columns: Int { Set(windows.map(\.minX)).count }

    /// Where the focus is, as niri's bar would say it (plan P1.10):
    /// "Safari · 2 of 5", the focused column counted from the left; just
    /// the count with no focus.
    public var position: String {
        let edges = Set(windows.map(\.minX)).sorted()
        let found = focusedFrame.flatMap { frame in
            edges.firstIndex(of: frame.minX).map { ColumnPlace(index: $0, count: edges.count) }
        }
        guard let place = column ?? found else {
            return columns == 1 ? "1 column" : "\(columns) columns"
        }
        let words = "\(place.index + 1) of \(place.count)"
        return focusedApp.map { "\($0) · \(words)" } ?? words
    }
}

/// Where the focused column is in its strip: its place from 0 and how
/// many columns there are.
public struct ColumnPlace: Equatable, Sendable {
    public var index: Int
    public var count: Int

    public init(index: Int, count: Int) {
        self.index = index
        self.count = count
    }
}

/// A click-through, borderless window that draws only a rounded border,
/// just outside the focused window, in the system accent colour.
@MainActor
final class FocusRing {
    static let width: CGFloat = 4
    let window: NSWindow

    init() {
        window = RingWindow.overlay()
        let layer = window.contentView?.layer
        layer?.borderWidth = Self.width
        layer?.cornerRadius = 12
        layer?.borderColor = NSColor.controlAccentColor.cgColor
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

    /// A clear, click-through window over every Space, with a layer-backed
    /// view to draw in: the focus ring's and the tab bars'.
    @MainActor
    static func overlay() -> RingWindow {
        let window = RingWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.setAccessibilityElement(false) // decoration: VoiceOver skips it
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let view = NSView()
        view.wantsLayer = true
        window.contentView = view
        return window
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
        image.accessibilityDescription = "Makiniri: \(layout.position)"
        return image
    }

    /// The menu-bar icon while not tiling: the logo's mark
    /// (cloudcdn.pro/makiniri/v1/logos/makiniri.svg), the focused column
    /// filled between two outlined ones, at menu-bar height.
    public static func mark() -> NSImage {
        let icon = NSImage(size: NSSize(width: 28, height: 16), flipped: false) { bounds in
            drawMark(in: bounds)
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "Makiniri"
        return icon
    }

    /// The logo's columns by their outer edges, in its units: 48 by 28.
    private static let logo = [
        CGRect(x: 0, y: 0, width: 12, height: 28),
        CGRect(x: 14, y: 0, width: 20, height: 28),
        CGRect(x: 36, y: 0, width: 12, height: 28)
    ]

    private static func drawMark(in bounds: CGRect) {
        let scale = bounds.height / 28
        let pixels = pixels()
        let left = bounds.minX + (bounds.width - 48 * scale) / 2
        NSColor.black.set()
        for (index, unit) in logo.enumerated() {
            let rect = CGRect(x: left + unit.minX * scale, y: bounds.minY + unit.minY * scale,
                              width: unit.width * scale, height: unit.height * scale)
            if index == 1 {
                NSBezierPath(roundedRect: fitted(rect, line: 0, scale: pixels), xRadius: 3.5 * scale,
                             yRadius: 3.5 * scale).fill()
            } else {
                // The logo strokes 2.5 units centred on a rect 1.25 inside,
                // here in whole pixels.
                let line = max((2.5 * scale * pixels).rounded(), 1) / pixels
                let inner = fitted(rect.insetBy(dx: line / 2, dy: line / 2), line: line, scale: pixels)
                let path = NSBezierPath(roundedRect: inner, xRadius: 2.5 * scale, yRadius: 2.5 * scale)
                path.lineWidth = line
                path.stroke()
            }
        }
    }

    /// A bar per window in proportion to the strip, scaled to fit
    /// `bounds`; stacked windows share their column's bar height.
    static func bars(_ layout: TileLayout, in bounds: CGRect) -> [CGRect] {
        guard let first = layout.windows.first, let last = layout.windows.last else { return [] }
        let scale = (bounds.width - 2) / max(last.maxX - first.minX, 1)
        let top = layout.windows.map(\.minY).reduce(first.minY, min)
        let bottom = layout.windows.map(\.maxY).reduce(first.maxY, max)
        let rise = (bounds.height - 4) / max(bottom - top, 1)
        return layout.windows.map { window in
            let x = bounds.minX + 1 + (window.minX - first.minX) * scale
            let width = max(window.width * scale - 1, 1.5)
            let height = max(window.height * rise - 1, 1.5)
            // The icon's origin is at the bottom; AX frames' at the top.
            let y = bounds.maxY - 2 - (window.minY - top) * rise - height
            return CGRect(x: x, y: y, width: width, height: height)
        }
    }

    private static func draw(_ layout: TileLayout, in bounds: CGRect) {
        NSColor.black.set()
        let scale = pixels()
        for (index, bar) in bars(layout, in: bounds).enumerated() {
            let focused = index == layout.focus
            let path = NSBezierPath(roundedRect: fitted(bar, line: focused ? 0 : 1, scale: scale),
                                    xRadius: 1.5, yRadius: 1.5)
            if focused { path.fill() } else { path.lineWidth = 1; path.stroke() }
        }
    }

    /// Pixels a point in the context drawn into: 2 on a Retina menu bar.
    static func pixels() -> CGFloat {
        NSGraphicsContext.current.map { abs($0.cgContext.userSpaceToDeviceSpaceTransform.a) } ?? 2
    }

    /// `rect` fitted to the pixel grid, as beonux fits its symbols: a
    /// stroke `line` points wide lands on whole pixels, a fill's edges
    /// (`line` 0) on pixel edges, so neither blurs across two pixels.
    static func fitted(_ rect: CGRect, line: CGFloat, scale: CGFloat) -> CGRect {
        let half = (line * scale / 2).truncatingRemainder(dividingBy: 1)
        let snap = { (edge: CGFloat) in ((edge * scale - half).rounded() + half) / scale }
        let minX = snap(rect.minX), minY = snap(rect.minY)
        return CGRect(x: minX, y: minY, width: max(snap(rect.maxX) - minX, 1 / scale),
                      height: max(snap(rect.maxY) - minY, 1 / scale))
    }
}
