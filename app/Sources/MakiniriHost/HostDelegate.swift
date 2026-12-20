// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The menu: Start or Stop Tiling, Rescue Windows, the recovery items
// (`RecoveryMenu`), Capability Report, Quit. Stop Tiling is always one click away and puts every window back;
// so does quitting. Tiling resumes at launch unless the person stopped it,
// and tiling that stops on its own says why. This file writes to no window itself: tiling lives in
// the Tiling module (AGENTS.md rule 1).

import AppKit
import MakiniriPlatform
import Tiling

@MainActor
final class HostDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private(set) var statusItem: NSStatusItem?
    let status = NSMenuItem(title: "Not tiling", action: nil, keyEquivalent: "")
    private(set) var tileItem: NSMenuItem?
    private(set) var reportWindow: NSWindow?
    private(set) var welcome: NSWindow?
    /// The welcome's example strip; its model runs only while the welcome is open.
    private(set) var preview: MockStripPanel?
    private let trust: () -> Bool
    private let defaults: UserDefaults
    static let welcomedKey = "welcomed"
    static let floatingKey = "floatingApps"
    /// On while tiling, and after a quit or an error; off once the person
    /// stops tiling.
    static let tilingKey = "tiling"
    /// Presentation mode (P1.17): no app name drawn on screen.
    static let presentingKey = "presenting"
    private var quitting = false
    let floatItem = NSMenuItem(title: "Always Float", action: #selector(toggleFloatApp), keyEquivalent: "")
    /// Which apps are in the layout and why the others are not (P1.10).
    let appsItem = NSMenuItem(title: "Apps in This Layout", action: nil, keyEquivalent: "")
    let spacesItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let presentItem = NSMenuItem(title: "Presentation Mode", action: #selector(togglePresentation),
                                 keyEquivalent: "")
    let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let login: LoginItem
    private(set) lazy var widths = WidthMenu(tiling: tiling, defaults: defaults)
    private(set) lazy var behaviour = BehaviourMenu(tiling: tiling, defaults: defaults)
    private let strip: URL
    private let options: TileOptions
    private let configURL: URL
    /// The config file, read again as it changes.
    private(set) var config: ConfigWatch?
    /// Shown only while the config file has an error, saying what it is;
    /// `Makiniri --check-config` reports the file line by line.
    let configItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private(set) lazy var tiling = TilingController(strip: strip, options: options) { [weak self] how in
        self?.stopped(how)
    }
    private(set) lazy var trial = TrialMenu(start: { [weak self] apps in self?.startTrial(apps) },
                                            commit: { [weak self] in self?.tileEveryApp() })
    private(set) lazy var recovery = RecoveryMenu(tiling: tiling) { [weak self] line in self?.status.title = line }

    /// `trust` asks for Accessibility access, `strip` is the layout model
    /// and `options` which windows to tile; tests pass their own.
    init(trust: @escaping () -> Bool = Observer.requestTrust, strip: URL = HostApp.strip,
         options: TileOptions = TileOptions(), defaults: UserDefaults = .standard, login: LoginItem = .app,
         config: URL = ConfigFile.url()) {
        self.trust = trust
        self.login = login
        self.defaults = defaults
        self.strip = strip
        self.options = options
        configURL = config
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Self.symbol
        item.menu = makeMenu()
        statusItem = item
        tiling.onLayout = { [weak self] layout in self?.show(layout) }
        tiling.floatingApps = Set(defaults.stringArray(forKey: Self.floatingKey) ?? [])
        _ = widths // the width rules, before tiling starts
        _ = behaviour // and the layout options
        config = ConfigWatch(url: configURL, strip: strip) { [weak self] file in self?.adopt(file) }
        present(defaults.bool(forKey: Self.presentingKey))
        if !defaults.bool(forKey: Self.welcomedKey) { showWelcome() }
        if defaults.bool(forKey: Self.tilingKey) { toggleTiling() }
    }

    /// Follow the config file. One with an error changes nothing, as in
    /// niri: the last good one stands, and the menu says what is wrong.
    func adopt(_ file: ConfigFile?) {
        configItem.isHidden = file?.error == nil
        configItem.title = file?.error.map { "Config File: \($0)" } ?? ""
        guard file?.error == nil else { return }
        behaviour.configure(file)
        widths.configured = file?.widths ?? [:]
    }

    /// The welcome window, once: on first launch.
    func showWelcome() {
        defaults.set(true, forKey: Self.welcomedKey)
        preview = MockStripPanel(strip: strip)
        let window = WelcomeWindow.make(target: self, start: #selector(startFromWelcome),
                                        later: #selector(closeWelcome), preview: preview?.content)
        window.delegate = self
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        welcome = window
    }

    @objc func startFromWelcome() {
        closeWelcome()
        if !tiling.isTiling { toggleTiling() }
    }

    @objc func closeWelcome() {
        welcome?.close()
    }

    /// The welcome closing, by its buttons or its close button: the
    /// example strip's model stops with it. The welcome is the only
    /// window this delegates for.
    func windowWillClose(_ notification: Notification) {
        welcome = nil
        preview = nil
    }

    static let symbol = StripIcon.mark()

    /// While tiling, the menu-bar icon is the strip itself, and says
    /// where the focus is (to VoiceOver, and on hover).
    func show(_ layout: TileLayout) {
        statusItem?.button?.image = layout.windows.isEmpty ? Self.symbol : StripIcon.image(layout)
        statusItem?.button?.toolTip = layout.windows.isEmpty ? nil : layout.position
    }

    /// Quitting by any route, logging out included, puts windows back.
    func applicationWillTerminate(_ notification: Notification) {
        quitting = true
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
        menu.addItem(trial.item)
        menu.addItem(trial.everyApp)
        menu.addItem(entry("Rescue Windows", #selector(rescue), "b"))
        recovery.items.forEach(menu.addItem)
        floatItem.target = self
        menu.addItem(floatItem)
        menu.addItem(widths.item)
        menu.addItem(behaviour.item)
        configItem.isHidden = true
        menu.addItem(configItem)
        appsItem.submenu = NSMenu()
        menu.addItem(appsItem)
        spacesItem.isEnabled = false
        showSpaces(separate: Spaces.separate)
        menu.addItem(spacesItem)
        presentItem.target = self
        menu.addItem(presentItem)
        menu.delegate = self
        menu.addItem(entry("Show Keys", #selector(showKeys), "k"))
        menu.addItem(entry("Capability Report", #selector(showReport), "r"))
        menu.addItem(.separator())
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(entry("Quit Makiniri", #selector(quit), "q"))
        return menu
    }

    @objc func togglePresentation() {
        present(presentItem.state != .on)
    }

    private func present(_ shown: Bool) {
        presentItem.state = shown ? .on : .off
        tiling.presenting = shown
        defaults.set(shown, forKey: Self.presentingKey)
    }

    /// Name the app in use in "Always Float", ticked when it floats, and
    /// read where each app stands (a person's action, P1.10).
    func menuNeedsUpdate(_ menu: NSMenu) {
        recovery.update()
        trial.update(tiling: tiling.isTiling, trial: tiling.isTrial)
        if let notice = tiling.takeNotice() { status.title = notice }
        let app = tiling.frontApp
        (floatItem.title, floatItem.state) = Self.floatEntry(for: app, floating: tiling.floatingApps)
        floatItem.representedObject = app?.bundleID
        floatItem.isEnabled = app != nil
        widths.update(for: app)
        showSpaces(separate: Spaces.separate)
        loginItem.state = login.isOn() ? .on : .off
        let lines = tiling.coverage().map(\.line)
        appsItem.isHidden = lines.isEmpty
        appsItem.submenu?.items = lines.map { line in
            let item = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            item.isEnabled = false
            return item
        }
    }

    /// Open at Login, on or off at the person's click; macOS may refuse.
    @objc func toggleLogin() {
        let wanted = loginItem.state != .on
        do {
            if wanted { try login.register() } else { try login.unregister() }
            loginItem.state = wanted ? .on : .off
        } catch {
            status.title = "Cannot change Open at Login: \(error.localizedDescription)"
        }
    }

    /// Whether each display keeps its own strip: the macOS setting, said.
    func showSpaces(separate: Bool) {
        (spacesItem.title, spacesItem.toolTip) = Spaces.note(separate: separate)
    }

    static func floatEntry(for app: (name: String, bundleID: String)?,
                           floating: Set<String>) -> (title: String, state: NSControl.StateValue) {
        guard let app else { return ("Always Float", .off) }
        return ("Always Float \(app.name)", floating.contains(app.bundleID) ? .on : .off)
    }

    /// Float every window of the app named in the item, or tile them again.
    @objc func toggleFloatApp(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        if tiling.floatingApps.remove(bundleID) == nil { tiling.floatingApps.insert(bundleID) }
        defaults.set(tiling.floatingApps.sorted(), forKey: Self.floatingKey)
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
        status.title = Self.tilingTitle(count: tiling.windowCount, recovered: tiling.recoveredCount)
        tileItem?.title = "Stop Tiling"
        defaults.set(true, forKey: Self.tilingKey)
    }

    /// Tile only the chosen apps' windows (P1.10). A trial is not
    /// remembered: a relaunch does not start one again.
    func startTrial(_ apps: [String]) {
        guard !tiling.isTiling else { return }
        guard trust() else {
            status.title = "Allow Makiniri in Accessibility, then Try Layout again"
            return
        }
        if let refusal = tiling.tryLayout(with: apps, trusted: true) {
            status.title = refusal
            return
        }
        status.title = "Trying the layout: \(tiling.windowCount) windows; every other window stays put"
        tileItem?.title = "Stop Tiling"
    }

    /// The trial becomes tiling: every app's windows, remembered.
    func tileEveryApp() {
        tiling.tileEveryApp()
        status.title = Self.tilingTitle(count: tiling.windowCount, recovered: 0)
        defaults.set(true, forKey: Self.tilingKey)
    }

    func stopped(_ how: Stopped) {
        status.title = Self.describe(how)
        tileItem?.title = "Start Tiling"
        if how.reason == nil, !quitting { defaults.set(false, forKey: Self.tilingKey) }
    }

    /// What the menu says while tiling, and what came back first from a
    /// session that ended without putting windows back.
    static func tilingTitle(count: Int, recovered: Int) -> String {
        let tiling = "Tiling \(count) windows"
        return recovered == 0 ? tiling : "\(tiling); put back \(recovered) left from before"
    }

    static func describe(_ how: Stopped) -> String {
        if how.released { return "Released the windows where they are; \(how.restored) hidden ones shown" }
        let back = "put \(how.restored) windows back"
        return how.reason.map { "Stopped: \($0); \(back)" } ?? "Put \(how.restored) windows back"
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
        quitting = true
        tiling.stop()
        NSApp.terminate(nil)
    }
}
