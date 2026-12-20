// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Instant updates: one AXObserver per app, told when a window opens,
// takes focus, moves or is resized, and when the app's focused element
// goes away (a window closing). Every notification asks for one refresh
// `settle` seconds after the last of a burst, so a glide's own moves, or
// a person's drag, cost one refresh, not dozens. A window closed in the
// background is reported too. A slow poll stays as a backstop for apps
// whose notifications do not arrive (plan P1.4).

import AppKit
import ApplicationServices

@MainActor
final class WindowWatch {
    static let notifications = [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
                                kAXWindowMovedNotification, kAXWindowResizedNotification,
                                kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification]
    static let settle: TimeInterval = 0.05

    private var observers: [pid_t: AXObserver] = [:]
    private var pending: Timer?
    private let changed: () -> Void
    private(set) var signals = 0

    /// `changed` runs once a burst of notifications has settled.
    init(changed: @escaping () -> Void) {
        self.changed = changed
    }

    var watched: Set<pid_t> { Set(observers.keys) }

    /// Watch exactly these apps: start on new ones, stop on gone ones.
    func watch(_ pids: Set<pid_t>) {
        for pid in watched.subtracting(pids) { stop(pid) }
        for pid in pids.subtracting(watched) { start(pid) }
    }

    func stopAll() {
        watch([])
        pending?.invalidate()
        pending = nil
    }

    /// One notification arrived: refresh once things settle.
    func signal() {
        signals += 1
        pending?.invalidate()
        pending = Timer.scheduledTimer(withTimeInterval: Self.settle, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.fire() }
        }
    }

    private func fire() {
        pending = nil
        changed()
    }

    private func start(_ pid: pid_t) {
        var made: AXObserver?
        AXObserverCreate(pid, WindowWatch.callback, &made)
        let app = AXUIElementCreateApplication(pid)
        let context = Unmanaged.passUnretained(self).toOpaque()
        for observer in [made].compactMap(\.self) {
            for name in Self.notifications {
                AXObserverAddNotification(observer, app, name as CFString, context)
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
            observers[pid] = observer
        }
    }

    private func stop(_ pid: pid_t) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
    }

    /// AX calls this on the main run loop, where the source was added.
    private static let callback: AXObserverCallback = { _, _, _, context in
        context.map { pointer in
            let watch = Unmanaged<WindowWatch>.fromOpaque(pointer).takeUnretainedValue()
            MainActor.assumeIsolated { watch.signal() }
        }
    }
}
