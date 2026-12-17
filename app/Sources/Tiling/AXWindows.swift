// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Reading and writing windows through public Accessibility API, shared by
// the strip preview (fixtures only) and the tiler (real windows). No
// window title is ever read (AGENTS.md rule 5).

import AppKit
import ApplicationServices

enum AXWindows {
    /// How long one Accessibility call may wait for an app that hangs.
    static let timeout: Float = 0.25

    static func place(_ element: AXUIElement, at rect: CGRect) {
        move(element, to: rect.origin)
        var size = rect.size
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
        }
    }

    /// Set a window's position only.
    static func move(_ element: AXUIElement, to point: CGPoint) {
        var origin = point
        if let position = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
        }
    }

    /// Raise the window and activate its app, so keystrokes go to it.
    static func raise(_ element: AXUIElement, pid: pid_t) {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    /// An app's windows, front to back; none when it does not answer.
    static func windows(of pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        return copy(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
    }

    static func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = value(copy(element, kAXPositionAttribute)), AXValueGetValue(position, .cgPoint, &origin),
              let extent = value(copy(element, kAXSizeAttribute)), AXValueGetValue(extent, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: origin, size: size)
    }

    /// The window that has keyboard focus, in whichever app is frontmost.
    static func focusedWindow() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        return element(copy(system, kAXFocusedApplicationAttribute)).flatMap {
            element(copy($0, kAXFocusedWindowAttribute))
        }
    }

    static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return value
    }

    /// A value read as an AXUIElement, checked by its Core Foundation type.
    static func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    /// A value read as an AXValue, checked by its Core Foundation type.
    static func value(_ value: CFTypeRef?) -> AXValue? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXValue.self)
    }
}
