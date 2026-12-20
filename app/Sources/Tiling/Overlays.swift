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
    /// The focused display's shown workspace and how many it has, for
    /// the workspace indicator, as DMS's bar shows niri's.
    public var workspace: ColumnPlace?

    public init(windows: [CGRect] = [], focus: Int? = nil, tabs: [TabBar] = [], focusedApp: String? = nil,
                column: ColumnPlace? = nil, workspace: ColumnPlace? = nil) {
        self.windows = windows
        self.focus = focus
        self.tabs = tabs
        self.focusedApp = focusedApp
        self.column = column
        self.workspace = workspace
    }

    /// The workspace shown, when there is more than one: "Workspace 2 of
    /// 3", or "mail (1 of 3)" for a named one.
    public var workspaceWords: String? {
        workspace.flatMap { place in
            guard place.count > 1 else { return nil }
            let words = "\(place.index + 1) of \(place.count)"
            return place.name.map { "\($0) (\(words))" } ?? "Workspace \(words)"
        }
    }

    /// The focused window's frame, if there is one.
    public var focusedFrame: CGRect? {
        focus.flatMap { windows.indices.contains($0) ? windows[$0] : nil }
    }

    /// How many columns: windows stacked in one share its left edge.
    public var columns: Int { Set(windows.map(\.minX)).count }

    /// Where the focus is, as niri's bar would say it (plan P1.10):
    /// "Safari · 2 of 5", the focused column counted from the left, after
    /// "Workspace 2 of 3" when the display has more than one; just the
    /// count with no focus.
    public var position: String {
        let edges = Set(windows.map(\.minX)).sorted()
        let found = focusedFrame.flatMap { frame in
            edges.firstIndex(of: frame.minX).map { ColumnPlace(index: $0, count: edges.count) }
        }
        guard let place = column ?? found else {
            return ([workspaceWords] + [columns == 1 ? "1 column" : "\(columns) columns"])
                .compactMap(\.self).joined(separator: " · ")
        }
        let words = "\(place.index + 1) of \(place.count)"
        return [workspaceWords, focusedApp, words].compactMap(\.self).joined(separator: " · ")
    }
}

/// Where the focused column is in its strip: its place from 0 and how
/// many columns there are.
public struct ColumnPlace: Equatable, Sendable {
    public var index: Int
    public var count: Int
    /// A named workspace's name.
    public var name: String?

    public init(index: Int, count: Int, name: String? = nil) {
        self.index = index
        self.count = count
        self.name = name
    }
}

/// A click-through, borderless window that draws only a rounded border,
/// just outside the focused window, in the system accent colour.
@MainActor
final class FocusRing {
    static let width: CGFloat = 4
    let window: NSWindow
    let view = RingView()

    init() {
        window = RingWindow.overlay()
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

/// The ring itself: the accent colour chosen in System Settings >
/// Appearance, as it looks in Light or Dark (Auto follows them), drawn
/// again whenever the accent, the appearance or the display options
/// change. Reduce Transparency draws it solid; Increase Contrast wider.
final class RingView: NSView {
    private var watch: [NSObjectProtocol] = []
    /// How many times it was asked to draw again.
    private(set) var redraws = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        let redraw: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.redraw() }
        }
        watch = [NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification,
                                                        object: nil, queue: .main, using: redraw),
                 NSWorkspace.shared.notificationCenter.addObserver(
                    forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil,
                    queue: .main, using: redraw)]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        redraw()
    }

    func redraw() {
        redraws += 1
        needsDisplay = true
    }

    /// The colour and width for the appearance and display options.
    static func style(_ appearance: NSAppearance, solid: Bool, contrast: Bool) -> (color: CGColor, width: CGFloat) {
        let accent = NSColor.controlAccentColor.withAlphaComponent(solid ? 1 : 0.92)
        var color = accent.cgColor
        appearance.performAsCurrentDrawingAppearance { color = accent.cgColor }
        return (color, contrast ? FocusRing.width + 2 : FocusRing.width)
    }

    override func updateLayer() {
        let options = NSWorkspace.shared
        let style = Self.style(effectiveAppearance, solid: options.accessibilityDisplayShouldReduceTransparency,
                               contrast: options.accessibilityDisplayShouldIncreaseContrast)
        layer?.borderColor = style.color
        layer?.borderWidth = style.width
        layer?.cornerRadius = 12
    }
}

/// A window AppKit does not push below the menu bar: the ring goes
/// exactly where the focused window is.
final class RingWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    /// A clear, click-through window with a layer-backed view to draw in:
    /// the focus ring's and the tab bars'. It belongs to the Desktop it is
    /// shown on, so it slides away with that Desktop's windows, and moves
    /// to the Desktop in use when shown again.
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
        window.collectionBehavior = [.moveToActiveSpace, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let view = NSView()
        view.wantsLayer = true
        window.contentView = view
        return window
    }
}

/// The strip drawn for the menu bar: each column a rounded bar, the
/// focused one filled; with more than one workspace, a dot for each on
/// the right, top to bottom as niri stacks them, the shown one filled.
/// A template image, so it follows light and dark.
public enum StripIcon {
    static let size = NSSize(width: 36, height: 16)
    /// The room the workspace dots take on the right.
    static let dotsWidth: CGFloat = 6
    /// The most dots drawn: past it, the ones around the shown workspace.
    static let maxDots = 5

    public static func image(_ layout: TileLayout) -> NSImage {
        let place = layout.workspace.flatMap { $0.count > 1 ? $0 : nil }
        let width = size.width + (place == nil ? 0 : dotsWidth)
        let image = NSImage(size: NSSize(width: width, height: size.height), flipped: false) { bounds in
            let (strip, side) = bounds.divided(atDistance: size.width, from: .minXEdge)
            draw(layout, in: strip)
            place.map { drawDots($0, in: side) }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Makiniri: \(layout.position)"
        return image
    }

    /// The menu-bar icon while not tiling: the logo's mark
    /// (cloudcdn.pro/makiniri/v1/logos/makiniri-0.0.2.svg), three
    /// outlined columns glazed at 18% as beonux draws closed shapes, the
    /// focused one wider, at menu-bar height.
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
        // The logo strokes 2.5 units centred on a rect 1.25 inside, here
        // in whole pixels.
        let line = max((2.5 * scale * pixels).rounded(), 1) / pixels
        for unit in logo {
            let rect = CGRect(x: left + unit.minX * scale, y: bounds.minY + unit.minY * scale,
                              width: unit.width * scale, height: unit.height * scale)
            let inner = fitted(rect.insetBy(dx: line / 2, dy: line / 2), line: line, scale: pixels)
            let path = NSBezierPath(roundedRect: inner, xRadius: 2.5 * scale, yRadius: 2.5 * scale)
            NSColor.black.withAlphaComponent(0.18).setFill()
            path.fill()
            NSColor.black.setStroke()
            path.lineWidth = line
            path.stroke()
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

    /// A dot per workspace, up to `maxDots` around the shown one, top to
    /// bottom, each with whether it is the one shown.
    static func dots(_ place: ColumnPlace, in bounds: CGRect) -> [(rect: CGRect, shown: Bool)] {
        let count = min(place.count, maxDots)
        let first = max(0, min(place.index - maxDots / 2, place.count - count))
        let size: CGFloat = 2.5, step: CGFloat = 3.25
        let top = bounds.midY + (CGFloat(count) * step - (step - size)) / 2
        return (0..<count).map { row in
            let rect = CGRect(x: bounds.midX - size / 2, y: top - CGFloat(row) * step - size, width: size, height: size)
            return (rect, first + row == place.index)
        }
    }

    private static func drawDots(_ place: ColumnPlace, in bounds: CGRect) {
        for dot in dots(place, in: bounds) {
            let path = NSBezierPath(ovalIn: dot.rect)
            if dot.shown { path.fill() } else { path.lineWidth = 0.75; path.stroke() }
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
