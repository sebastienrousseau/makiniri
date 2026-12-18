// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Scrolling the strip: hold Option-Command and swipe sideways on the
// trackpad (or scroll a mouse's horizontal wheel). Every `step` points of
// travel moves the focus one column, as niri's touchpad scroll does. The
// swipe's momentum is ignored, so the focus stops when the fingers do.

import AppKit

/// One scroll event, as much of it as the gesture reads.
struct Scroll: Sendable {
    var deltaX: CGFloat
    var held: Bool
    var momentum = false

    /// Option and Command must both be held; other modifiers may be too.
    init(_ event: NSEvent) {
        deltaX = event.scrollingDeltaX
        held = event.modifierFlags.intersection([.option, .command]) == [.option, .command]
        momentum = !event.momentumPhase.isEmpty
    }

    init(deltaX: CGFloat, held: Bool, momentum: Bool = false) {
        self.deltaX = deltaX
        self.held = held
        self.momentum = momentum
    }
}

struct ScrollGesture {
    static let step: CGFloat = 60
    private(set) var travel: CGFloat = 0

    /// Feed one scroll event's horizontal travel; returns the move it
    /// completes, if any.
    mutating func feed(_ scroll: Scroll) -> StripAction? {
        guard scroll.held, !scroll.momentum else {
            travel = 0
            return nil
        }
        travel += scroll.deltaX
        if travel <= -Self.step {
            travel += Self.step
            return .focusRight
        }
        if travel >= Self.step {
            travel -= Self.step
            return .focusLeft
        }
        return nil
    }
}
