// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// "Try Layout With": the first five minutes' trial (plan P1.10). The
// person ticks a few of the apps running now, by name, and Try Layout
// tiles only their windows; every other window stays where it is. While
// the trial runs, "Tile Every App" takes in the rest, and Stop Tiling
// puts every window back. The list is read when the menu opens, from the
// running apps alone: no app is asked anything before the person acts.

import AppKit
import Tiling

@MainActor final class TrialMenu: NSObject {
    let item = NSMenuItem(title: "Try Layout With", action: nil, keyEquivalent: "")
    let everyApp = NSMenuItem(title: "Tile Every App", action: nil, keyEquivalent: "")
    private let menu = NSMenu()
    private(set) var chosen: [String] = []
    /// The apps to offer, by name and bundle ID.
    private let apps: @MainActor () -> [(name: String, bundleID: String)]
    private let start: ([String]) -> Void

    init(apps: @escaping @MainActor () -> [(name: String, bundleID: String)] = TrialMenu.running,
         start: @escaping ([String]) -> Void, commit: @escaping () -> Void) {
        self.apps = apps
        self.start = start
        self.commit = commit
        super.init()
        menu.autoenablesItems = false
        item.submenu = menu
        everyApp.target = self
        everyApp.action = #selector(tileEveryApp)
    }

    private let commit: () -> Void

    /// The regular apps running now, but Makiniri, in name order.
    static func running() -> [(name: String, bundleID: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap { offer(name: $0.localizedName, bundleID: $0.bundleIdentifier) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// An app is offered by its name, or its bundle ID when it has none;
    /// one without a bundle ID cannot be chosen.
    static func offer(name: String?, bundleID: String?) -> (name: String, bundleID: String)? {
        bundleID.map { (name ?? $0, $0) }
    }

    /// Offered only while not tiling; "Tile Every App" only in a trial.
    func update(tiling: Bool, trial: Bool) {
        item.isHidden = tiling
        everyApp.isHidden = !trial
        guard !tiling else { return }
        let offered = apps()
        chosen = chosen.filter { id in offered.contains { $0.bundleID == id } }
        menu.items = offered.map { app in
            let entry = NSMenuItem(title: app.name, action: #selector(toggle), keyEquivalent: "")
            entry.target = self
            entry.representedObject = app.bundleID
            entry.state = chosen.contains(app.bundleID) ? .on : .off
            return entry
        }
        menu.addItem(.separator())
        let tryItem = NSMenuItem(title: Self.goTitle(chosen.count), action: #selector(tryLayout), keyEquivalent: "")
        tryItem.target = self
        tryItem.isEnabled = !chosen.isEmpty
        menu.addItem(tryItem)
    }

    static func goTitle(_ count: Int) -> String {
        count == 0 ? "Try Layout: tick an app first" : "Try Layout with \(count) \(count == 1 ? "App" : "Apps")"
    }

    @objc func toggle(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if let index = chosen.firstIndex(of: id) { chosen.remove(at: index) } else { chosen.append(id) }
        update(tiling: false, trial: false)
    }

    @objc func tryLayout() {
        start(chosen)
    }

    @objc func tileEveryApp() {
        commit()
    }
}
