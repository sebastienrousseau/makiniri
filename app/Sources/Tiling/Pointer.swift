// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's `focus-follows-mouse` and `warp-mouse-to-focus`. The pointer
// focuses the tiled window it rests on, when that window shows whole on
// a display (so following never scrolls the strip under the pointer) and
// is the window macOS has on top there (so a floating window above is
// never passed over). A key that moves the focus brings the pointer to
// the middle of the focused window, unless it is already inside it.
//
// Data: the window under the pointer is found in the model's own frames;
// Accessibility is asked only when that window is not the focused one.

import AppKit
import ApplicationServices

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

    /// The pointer moved: focus the tiled window under it.
    func moved() {
        guard follows, let point = location(), let id = shown(at: point), id != tiler.focus,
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

    /// The tiled window shown whole on a display at `point`.
    private func shown(at point: CGPoint) -> Int? {
        tiler.placed.first { id, frame in
            tiler.parked[id] == nil && frame.contains(point) && tiler.displays.contains { $0.contains(frame) }
        }?.key
    }
}
