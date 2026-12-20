// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Settings > General > Updates and the menu's Restart to Update: whether
// Makiniri keeps itself up to date (on unless turned off), a check once a
// day and on demand, and the release put in place when Makiniri quits.
// The App Store updates its own copy, so there it shows nothing to set.

import AppKit

@MainActor
final class UpdateControls: NSObject {
    static let key = "automaticUpdates"
    static let day: TimeInterval = 86_400

    let updater: Updater
    let automatic = NSButton(checkboxWithTitle: "Automatically keep Makiniri up to date", target: nil, action: nil)
    let note = SettingsWindow.note()
    let checkNow = NSButton(title: "Check Now", target: nil, action: nil)
    let restart = NSMenuItem(title: "Restart to Update", action: nil, keyEquivalent: "")
    /// Whether the App Store looks after this copy.
    let fromStore: Bool
    /// Starting Makiniri again once this one has quit.
    var relaunch: (URL) -> Void = { Updater.relaunch($0) }
    /// Quitting as the menu does: every window back first.
    var quit: () -> Void = { _ = NSApp.sendAction(#selector(HostDelegate.quit), to: NSApp.delegate, from: nil) }
    private let defaults: UserDefaults
    private(set) var timer: Timer?
    /// How often it looks while on: a day.
    var interval = UpdateControls.day

    init(updater: Updater, defaults: UserDefaults, fromStore: Bool) {
        self.updater = updater
        self.defaults = defaults
        self.fromStore = fromStore
        super.init()
        for (control, action) in [(automatic, #selector(toggle)), (checkNow, #selector(check))] {
            control.target = self
            control.action = action
        }
        restart.target = self
        restart.action = #selector(restartNow)
        restart.isHidden = true
        note.stringValue = fromStore ? "The App Store keeps Makiniri up to date." : ""
        automatic.isHidden = fromStore
        checkNow.isHidden = fromStore
        automatic.state = isOn ? .on : .off
    }

    /// On unless the person turned it off, and never for the App Store's copy.
    var isOn: Bool {
        !fromStore && defaults.object(forKey: Self.key) as? Bool != false
    }

    /// Check now and once a day while it is on.
    func schedule() {
        timer?.invalidate()
        timer = nil
        guard isOn else { return }
        check()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    @objc func toggle() {
        defaults.set(automatic.state == .on, forKey: Self.key)
        schedule()
    }

    /// Look for a release; when one is ready, offer to restart for it.
    @objc func check() {
        note.stringValue = "Checking…"
        Task { await checked(updater.check()) }
    }

    func checked(_ said: String) {
        note.stringValue = said
        restart.isHidden = updater.staged == nil
        restart.title = updater.staged.map { "Restart to Update to \($0.version)" } ?? "Restart to Update"
    }

    /// Quitting: the release ready goes in place.
    func quitting() {
        updater.install()
    }

    @objc func restartNow() {
        guard updater.install() else { return checked("The update could not be installed.") }
        relaunch(updater.app)
        quit()
    }
}

extension Updater {
    /// Open `app` once process `pid` (this one) has gone.
    static func relaunch(_ app: URL, after pid: pid_t = ProcessInfo.processInfo.processIdentifier) {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$1\"",
                           String(pid), app.path]
        try? shell.run()
    }
}
