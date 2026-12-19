// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What the tiler believes from one listing of an app's windows (plan
// P1.11): a window missing from a listing is not taken as closed until
// it is seen gone or has been missed `patience` times in a row.

import AppKit
import ApplicationServices

extension Tiler {
    /// How many listings in a row may miss a window that is not seen
    /// gone before it is let go (plan P1.11).
    static let patience = 3

    /// Whether the window is seen gone: its app has quit, its element is
    /// dead, or it reads back and is no longer tileable (minimised, full
    /// screen), every read answered. A read that times out or fails
    /// otherwise says nothing, even after the role was read in time.
    static func gone(_ element: AXUIElement, pid: pid_t) -> Bool {
        guard NSRunningApplication(processIdentifier: pid) != nil else { return true }
        var role: CFTypeRef?
        AXUIElementSetMessagingTimeout(element, AXWindows.timeout)
        switch AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) {
        case .success:
            let traits = RealWindows.traits(of: element)
            return traits.answered && !traits.tileable
        case .invalidUIElement: return true
        default: return false
        }
    }

    /// Whether the window is still on screen but can no longer be moved
    /// or resized: control was lost, the window did not go (P1.10).
    static func stuck(_ element: AXUIElement) -> Bool {
        let traits = RealWindows.traits(of: element)
        return traits.shown && !traits.tileable
    }

    /// Whether two frames are the same place, to within two points.
    static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 && abs(a.height - b.height) <= 2
    }
}
