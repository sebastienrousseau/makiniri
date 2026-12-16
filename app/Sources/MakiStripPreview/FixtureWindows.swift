// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture windows the preview arranges, and the AX writes that place
// them. Only fixtures: each pid comes from the fixture's own socket, so
// the preview cannot touch a real app's windows (F51).

import AppKit
import ApplicationServices
import FixtureKit

struct FixtureWindow {
    let name: FixtureName
    let pid: pid_t
    let element: AXUIElement
    let original: CGRect
}

enum FixtureWindows {
    /// Every running fixture with a window, in name order.
    static func find() -> [FixtureWindow] {
        FixtureName.allCases.compactMap { name in
            guard let reply = LineSocket.request("pid", to: name.socketPath), let pid = pid_t(reply),
                  let element = firstWindow(pid: pid), let frame = frame(of: element) else { return nil }
            return FixtureWindow(name: name, pid: pid, element: element, original: frame)
        }
    }

    static func place(_ window: FixtureWindow, at rect: CGRect) {
        var origin = rect.origin
        var size = rect.size
        if let position = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(window.element, kAXPositionAttribute as CFString, position)
        }
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window.element, kAXSizeAttribute as CFString, value)
        }
    }

    /// Raise the window and activate its app, so keystrokes go to it.
    static func focus(_ window: FixtureWindow) {
        AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: window.pid)?.activate()
    }

    private static func firstWindow(pid: pid_t) -> AXUIElement? {
        var value: CFTypeRef?
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else {
            return nil
        }
        return (value as? [AXUIElement])?.first
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = axValue(element, kAXPositionAttribute), AXValueGetValue(position, .cgPoint, &origin),
              let extent = axValue(element, kAXSizeAttribute), AXValueGetValue(extent, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: origin, size: size)
    }

    private static func axValue(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        // swiftlint:disable:next force_cast
        return (value as! AXValue)
    }
}
