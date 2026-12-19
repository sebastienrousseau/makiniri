// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// "Try Layout With": the first five minutes' trial (plan P1.10). The
// person ticks a few of the apps running now, by name, and Try Layout
// tiles only their windows; every other window stays where it is. While
// the trial runs, "Tile Every App" takes in the rest, and Stop Tiling
// puts every window back. The list is read when the menu opens, from the
// running apps alone: no app is asked anything before the person acts.
// Once an app is ticked, a line says how many windows Try Layout would
// tile and how many it leaves where they are, counted from the window
// list.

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
    /// The windows on screen now, counted per app by bundle ID.
    private let windows: @MainActor () -> [String: Int]

    init(apps: @escaping @MainActor () -> [(name: String, bundleID: String)] = TrialMenu.running,
         windows: @escaping @MainActor () -> [String: Int] = TrialMenu.onScreen,
         start: @escaping ([String]) -> Void, commit: @escaping () -> Void) {
        self.apps = apps
        self.windows = windows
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

    /// Each app's ordinary windows on screen now, from the window list:
    /// counted, never read, and nothing asked of any app.
    static func onScreen() -> [String: Int] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return count(list as? [[CFString: Any]]) {
            NSRunningApplication(processIdentifier: $0)?.bundleIdentifier
        }
    }

    /// The ordinary (layer 0) windows in a window list, per app; a window
    /// whose app has no bundle ID is not counted, and no list counts none.
    static func count(_ list: [[CFString: Any]]?, app: (pid_t) -> String?) -> [String: Int] {
        var counts: [String: Int] = [:]
        for window in list ?? [] where window[kCGWindowLayer] as? Int == 0 {
            guard let pid = window[kCGWindowOwnerPID] as? pid_t, let id = app(pid) else { continue }
            counts[id, default: 0] += 1
        }
        return counts
    }

    /// The before-and-after line: what Try Layout moves, and what it
    /// leaves where it is.
    static func preview(chosen: [String], windows: [String: Int]) -> String {
        let moved = chosen.reduce(0) { $0 + windows[$1, default: 0] }
        let kept = windows.values.reduce(0, +) - moved
        let plural = { (count: Int) in count == 1 ? "1 window" : "\(count) windows" }
        return "Tiles \(plural(moved)), leaves \(plural(kept)) where they are"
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
        if !chosen.isEmpty {
            let line = NSMenuItem(title: Self.preview(chosen: chosen, windows: windows()), action: nil,
                                  keyEquivalent: "")
            line.isEnabled = false
            menu.addItem(line)
        }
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
