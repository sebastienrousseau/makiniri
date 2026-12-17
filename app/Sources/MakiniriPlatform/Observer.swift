// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Observation mode (plan P0.1). This file only reads: the gate refuses
// any AX or event call that changes another app (xtask, WRITE_CALLS).

import AppKit
import ApplicationServices

public enum Observer {
    /// Seconds an app may take to answer one read before it counts as
    /// unknown. Set on each element used (F30), not process-wide.
    public static let readTimeout: Float = 0.25

    /// Whether this process holds the Accessibility grant at all.
    public static func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    /// Ask for the Accessibility grant. Called only after a person
    /// chooses Start Tiling or Capability Report, never at launch (P1.10).
    @discardableResult
    public static func requestTrust() -> Bool {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// One read of every regular app's window list.
    @MainActor
    public static func survey() -> [AppCapability] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
            .map(capability(of:))
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @MainActor
    static func capability(of app: NSRunningApplication) -> AppCapability {
        let (error, count) = windowCount(pid: app.processIdentifier)
        return AppCapability(
            pid: app.processIdentifier,
            name: name(app.localizedName, pid: app.processIdentifier),
            bundleID: app.bundleIdentifier,
            access: Capabilities.access(for: error),
            windows: count,
            axError: error.rawValue
        )
    }

    /// An app's display name, or its pid when it has none.
    static func name(_ localized: String?, pid: pid_t) -> String {
        localized ?? "pid \(pid)"
    }

    static func windowCount(pid: pid_t) -> (AXError, Int) {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, readTimeout)
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value)
        let count = (value as? [AXUIElement])?.count ?? 0
        return (error, count)
    }
}
