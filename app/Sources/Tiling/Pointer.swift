// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's `focus-follows-mouse` and `warp-mouse-to-focus`. The pointer
// focuses the tiled window it rests on, when that window shows whole on
// a display (so following never scrolls the strip under the pointer) and
// is the window macOS has on top there (so a floating window above is
// never passed over). A key that moves the focus brings the pointer to
// the middle of the focused window, unless it is already inside it.
// niri's hot corners: the pointer reaching a display's corner opens the
// overview, once until it leaves. Only the corner point itself counts,
// so the Apple menu beside the top-left corner is still the menu's.
//
// Data: the window under the pointer is found in the model's own frames;
// Accessibility is asked only when that window is not the focused one.

import AppKit
import ApplicationServices

/// A display corner, for niri's `hot-corners`.
public enum Corner: String, CaseIterable, Sendable {
    case topLeft = "top-left", topRight = "top-right", bottomLeft = "bottom-left", bottomRight = "bottom-right"

    /// The corner's point of `frame`, top-left origin.
    func point(of frame: CGRect) -> CGPoint {
        CGPoint(x: self == .topLeft || self == .bottomLeft ? frame.minX : frame.maxX,
                y: self == .topLeft || self == .topRight ? frame.minY : frame.maxY)
    }
}

@MainActor
final class Pointer {
    private let tiler: Tiler
    let windowAt: (CGPoint) -> AXUIElement?
    let location: () -> CGPoint?
    let warp: (CGPoint) -> Void
    /// niri's `focus-follows-mouse`.
    var follows = false
    /// niri's `warp-mouse-to-focus`.
    var warps = false
    /// niri's `hot-corners`: the corners that open the overview.
    var corners: [Corner] = []
    /// Told when the pointer reaches a hot corner.
    var onCorner: () -> Void = {}
    /// Every display's whole frame, top-left origin.
    var screens: () -> [CGRect] = { Screens.all }
    private var cornered = false

    init(tiler: Tiler,
         windowAt: @escaping (CGPoint) -> AXUIElement? = AXWindows.window(at:),
         location: @escaping () -> CGPoint? = Pointer.location,
         warp: @escaping (CGPoint) -> Void = Pointer.warp(to:)) {
        self.tiler = tiler
        self.windowAt = windowAt
        self.location = location
        self.warp = warp
    }

    /// Where the pointer is, top-left origin, as AX frames are.
    nonisolated static func location() -> CGPoint? {
        CGEvent(source: nil)?.location
    }

    /// Move the pointer to `point`.
    nonisolated static func warp(to point: CGPoint) {
        CGWarpMouseCursorPosition(point)
    }

    /// The pointer moved: open the overview at a hot corner; focus the
    /// tiled window under it.
    func moved() {
        guard let point = location() else { return }
        corner(point)
        guard follows, let id = shown(at: point), id != tiler.focus,
              let window = tiler.tiled[id], windowAt(point).map({ CFEqual($0, window.element) }) == true else {
            return
        }
        _ = tiler.perform("focus \(id)")
    }

    /// A key moved the focus: bring the pointer to the focused window.
    func focusMoved() {
        guard warps, let id = tiler.focus, let frame = tiler.placed[id], tiler.parked[id] == nil,
              location().map(frame.contains) == false else {
            return
        }
        warp(CGPoint(x: frame.midX, y: frame.midY))
    }

    /// Open the overview as the pointer reaches a hot corner (the last
    /// point of the display, 2 points either way), and not again until
    /// it has left.
    private func corner(_ point: CGPoint) {
        let near = { (corner: CGPoint) in abs(corner.x - point.x) <= 2 && abs(corner.y - point.y) <= 2 }
        let now = !corners.isEmpty && screens().contains { frame in corners.contains { near($0.point(of: frame)) } }
        if now && !cornered { onCorner() }
        cornered = now
    }

    /// The tiled window shown whole on a display at `point`.
    private func shown(at point: CGPoint) -> Int? {
        tiler.placed.first { id, frame in
            tiler.parked[id] == nil && frame.contains(point) && tiler.displays.contains { $0.contains(frame) }
        }?.key
    }
}
