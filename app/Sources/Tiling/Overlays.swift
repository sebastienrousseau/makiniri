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

    public init(windows: [CGRect] = [], focus: Int? = nil, tabs: [TabBar] = []) {
        self.windows = windows
        self.focus = focus
        self.tabs = tabs
    }

    /// The focused window's frame, if there is one.
    public var focusedFrame: CGRect? {
        focus.flatMap { windows.indices.contains($0) ? windows[$0] : nil }
    }

    /// How many columns: windows stacked in one share its left edge.
    public var columns: Int { Set(windows.map(\.minX)).count }

    /// Makiniri's mark: three columns, the focused middle one wider. The
    /// logo, cloudcdn.pro/makiniri/v1/logos/makiniri.svg, draws the same.
    public static let mark = TileLayout(
        windows: [
            CGRect(x: 0, y: 0, width: 30, height: 70),
            CGRect(x: 34, y: 0, width: 52, height: 70),
            CGRect(x: 90, y: 0, width: 30, height: 70),
        ],
        focus: 1
    )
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
        image.accessibilityDescription = "Makiniri: \(layout.columns) columns"
        return image
    }

    /// The menu-bar icon while not tiling: the mark.
    public static func mark() -> NSImage {
        let icon = image(.mark)
        icon.accessibilityDescription = "Makiniri"
        return icon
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
        for (index, bar) in bars(layout, in: bounds).enumerated() {
            let path = NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5)
            if index == layout.focus { path.fill() } else { path.lineWidth = 1; path.stroke() }
        }
    }
}
