// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The app the person is using: the frontmost one, or, while Makiniri
// itself is in front (its welcome window), the last other app that was.

import AppKit

enum FrontApp {
    nonisolated(unsafe) private static var last: pid_t?
    nonisolated(unsafe) private static var watcher: NSObjectProtocol?

    /// The app in use, never Makiniri.
    static var pid: pid_t? {
        choose(frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier,
               own: ProcessInfo.processInfo.processIdentifier, last: last)
    }

    static func choose(frontmost: pid_t?, own: pid_t, last: pid_t?) -> pid_t? {
        frontmost == own ? last : frontmost ?? last
    }

    /// Remember an app that came to the front, unless it is Makiniri.
    static func note(_ pid: pid_t?) {
        if let pid, pid != ProcessInfo.processInfo.processIdentifier { last = pid }
    }

    /// Follow activations from now on; once is enough.
    @MainActor
    static func watch() {
        guard watcher == nil else { return }
        note(NSWorkspace.shared.frontmostApplication?.processIdentifier)
        watcher = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main, using: noted)
    }

    static func noted(_ notification: Notification) {
        note((notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier)
    }
}
