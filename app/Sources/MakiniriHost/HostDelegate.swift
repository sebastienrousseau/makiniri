// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The menu: Start or Stop Tiling, Rescue Windows, Capability Report,
// Quit. Stop Tiling is always one click away and puts every window back;
// so does quitting. This file writes to no window itself: tiling lives in
// the Tiling module (AGENTS.md rule 1).

import AppKit
import MakiniriPlatform
import Tiling

@MainActor
final class HostDelegate: NSObject, NSApplicationDelegate {
    private(set) var statusItem: NSStatusItem?
    let status = NSMenuItem(title: "Not tiling", action: nil, keyEquivalent: "")
    private(set) var tileItem: NSMenuItem?
    private(set) var reportWindow: NSWindow?
    private(set) var welcome: NSWindow?
    private let trust: () -> Bool
    private let defaults: UserDefaults
    static let welcomedKey = "welcomed"
    private let strip: URL
    private let options: TileOptions
    private(set) lazy var tiling = TilingController(strip: strip, options: options) { [weak self] restored in
        self?.stopped(restored)
    }

    /// `trust` asks for Accessibility access, `strip` is the layout model
    /// and `options` which windows to tile; tests pass their own.
    init(trust: @escaping () -> Bool = Observer.requestTrust, strip: URL = HostApp.strip,
         options: TileOptions = TileOptions(), defaults: UserDefaults = .standard) {
        self.trust = trust
        self.defaults = defaults
        self.strip = strip
        self.options = options
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Self.symbol
        item.menu = makeMenu()
        statusItem = item
        tiling.onLayout = { [weak self] layout in self?.show(layout) }
        if !defaults.bool(forKey: Self.welcomedKey) { showWelcome() }
    }

    /// The welcome window, once: on first launch.
    func showWelcome() {
        defaults.set(true, forKey: Self.welcomedKey)
        let window = welcome ?? WelcomeWindow.make(target: self, start: #selector(startFromWelcome),
                                                   later: #selector(closeWelcome))
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        welcome = window
    }

    @objc func startFromWelcome() {
        closeWelcome()
        if !tiling.isTiling { toggleTiling() }
    }

    @objc func closeWelcome() {
        welcome?.orderOut(nil)
    }

    static let symbol = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "Makiniri")

    /// While tiling, the menu-bar icon is the strip itself.
    func show(_ layout: TileLayout) {
        statusItem?.button?.image = layout.columns.isEmpty ? Self.symbol : StripIcon.image(layout)
    }

    /// Quitting by any route, logging out included, puts windows back.
    func applicationWillTerminate(_ notification: Notification) {
        tiling.stop()
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())
        let tile = entry("Start Tiling", #selector(toggleTiling), "t")
        menu.addItem(tile)
        tileItem = tile
        menu.addItem(entry("Rescue Windows", #selector(rescue), "b"))
        menu.addItem(entry("Show Keys", #selector(showKeys), "k"))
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

    @objc func toggleTiling() {
        guard !tiling.isTiling else { return tiling.stop() }
        guard trust() else {
            status.title = "Allow Makiniri in Accessibility, then Start Tiling"
            return
        }
        if let refusal = tiling.start(trusted: true) {
            status.title = refusal
            return
        }
        status.title = "Tiling \(tiling.windowCount) windows"
        tileItem?.title = "Stop Tiling"
    }

    private func stopped(_ restored: Int) {
        status.title = "Put \(restored) windows back"
        tileItem?.title = "Start Tiling"
    }

    @objc func rescue() {
        status.title = "Brought back \(tiling.rescue()) windows"
    }

    @objc func showKeys() {
        tiling.showKeys()
    }

    @objc func showReport() {
        _ = trust()
        let window = reportWindow ?? ReportWindow.make()
        ReportWindow.show(HostApp.report(), in: window)
        reportWindow = window
    }

    @objc func quit() {
        tiling.stop()
        NSApp.terminate(nil)
    }
}
