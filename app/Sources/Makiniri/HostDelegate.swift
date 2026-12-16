// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The menu: Observe, Stop, Capability Report, Quit. Stop is always
// enabled and always visible: it ends observation at once.

import AppKit
import MakiPlatform

@MainActor
final class HostDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var timer: Timer?
    private let status = NSMenuItem(title: "Stopped", action: nil, keyEquivalent: "")
    private var reportWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Maki"
        item.menu = makeMenu()
        statusItem = item
    }

    private func makeMenu() -> NSMenu {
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

    @objc private func observe() {
        guard Observer.requestTrust() else {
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

    @objc private func stop() {
        timer?.invalidate()
        timer = nil
        status.title = "Stopped"
    }

    @objc private func showReport() {
        Observer.requestTrust()
        let window = reportWindow ?? ReportWindow.make()
        ReportWindow.show(currentReport(), in: window)
        reportWindow = window
    }

    @objc private func quit() {
        stop()
        NSApp.terminate(nil)
    }
}
