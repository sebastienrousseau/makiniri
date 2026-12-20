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

extension Tiler {
    func floats(_ candidate: Candidate) -> Bool {
        floating.contains { CFEqual($0, candidate.element) } || floatsApp(candidate.pid)
    }

    func floatsApp(_ pid: pid_t) -> Bool {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
            .map { floatingApps.contains($0) || ruledApps.contains($0) || Self.floatsByDefault($0, defaultFloats) }
            == true
    }

    /// Apps that place and size their own window (CleanMyMac keeps its
    /// centred), by bundle ID, each with its helpers: they float as a
    /// dialog does in niri, without being asked.
    static let floatingByDefault = ["com.macpaw.CleanMyMac5"]

    static func floatsByDefault(_ app: String, _ list: [String] = floatingByDefault) -> Bool {
        list.contains { app == $0 || app.hasPrefix($0 + ".") }
    }

    /// Whether `candidate` comes onto the Desktop shown: a window not
    /// held yet, or one set aside that shows again.
    func arrives(_ candidate: Candidate) -> Bool {
        guard let id = id(of: candidate.element) else { return !floats(candidate) }
        return away.contains(id)
    }

    /// Whether `frame` covers `display`, within two points: a window
    /// filling its screen (macOS's Fill, or a zoomed window), which keeps
    /// it, edge to edge.
    /// A window first seen as wide as a full-width column, or wider, as
    /// one left full width on another Desktop is: it opens full width,
    /// not at the default width.
    static func wide(_ frame: CGRect, _ display: CGRect, gap: Double) -> Bool {
        frame.width >= display.width - 2 * gap - 2
    }

    static func fills(_ frame: CGRect, _ display: CGRect) -> Bool {
        [frame.minX - display.minX, frame.minY - display.minY, frame.width - display.width,
         frame.height - display.height].allSatisfy { abs($0) <= 2 }
    }
}
