// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The menu: Observe, Stop, Capability Report, Quit. Stop is always
// enabled and always visible: it ends observation at once.

import AppKit
import MakiniriPlatform

@MainActor
final class HostDelegate: NSObject, NSApplicationDelegate {
    private(set) var statusItem: NSStatusItem?
    private(set) var timer: Timer?
    let status = NSMenuItem(title: "Stopped", action: nil, keyEquivalent: "")
    private(set) var reportWindow: NSWindow?
    private let trust: () -> Bool

    /// `trust` asks for Accessibility access; a test passes its own to
    /// reach the waiting state without a prompt.
    init(trust: @escaping () -> Bool = Observer.requestTrust) {
        self.trust = trust
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Maki"
        item.menu = makeMenu()
        statusItem = item
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())
        menu.addItem(entry("Observe", #selector(observe), "o"))
        menu.addItem(entry("Stop", #selector(stop), "s"))
        menu.addItem(entry("Capability Report", #selector(showReport), "r"))
        menu.addItem(.separator())
        menu.addItem(entry("Quit Makiniri", #selector(quit), "q"))
        return menu
    }

    private func entry(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc func observe() {
        guard trust() else {
            status.title = "Waiting for Accessibility access"
            return
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        tick()
    }

    private func tick() {
        let apps = Observer.survey()
        let windows = apps.reduce(0) { $0 + $1.windows }
        status.title = "Observing \(windows) windows in \(apps.count) apps"
    }

    @objc func stop() {
        timer?.invalidate()
        timer = nil
        status.title = "Stopped"
    }

    @objc func showReport() {
        _ = trust()
        let window = reportWindow ?? ReportWindow.make()
        ReportWindow.show(HostApp.report(), in: window)
        reportWindow = window
    }

    @objc func quit() {
        stop()
        NSApp.terminate(nil)
    }
}
