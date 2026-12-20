// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// "Width for [App]": the width the app in use opens at (niri's
// `default-column-width`), from full to a quarter, or Default. A choice
// is remembered per app and resizes its windows at once; rules in
// ~/.config/makiniri/apps.conf apply where no choice was made.

import AppKit
import Tiling

@MainActor final class WidthMenu: NSObject {
    /// Where the menu's choices are kept: bundle ID to share.
    static let key = "appWidths"
    let item = NSMenuItem(title: "Width", action: nil, keyEquivalent: "")
    private let menu = NSMenu()
    private let tiling: TilingController
    private let defaults: UserDefaults
    private let file: URL

    init(tiling: TilingController, defaults: UserDefaults, file: URL = AppWidths.file()) {
        self.tiling = tiling
        self.defaults = defaults
        self.file = file
        super.init()
        refresh()
        let entries = AppWidths.choices.map(\.name).map { $0 == "full" ? "Full Width" : $0 } + ["Default"]
        for (tag, title) in entries.enumerated() {
            let entry = NSMenuItem(title: title, action: #selector(choose), keyEquivalent: "")
            entry.target = self
            entry.tag = tag
            menu.addItem(entry)
        }
        item.submenu = menu
    }

    /// The config file's widths: over apps.conf's, under the menu's.
    var configured: [String: Double] = [:] {
        didSet { refresh() }
    }

    private func refresh() {
        tiling.appWidths = ConfigFile.layered(AppWidths.read(file), configured, chosen)
    }

    private var chosen: [String: Double] {
        (defaults.dictionary(forKey: Self.key) as? [String: Double]) ?? [:]
    }

    /// Name the app in use, and tick its width.
    func update(for app: (name: String, bundleID: String)?) {
        item.title = app.map { "Width for \($0.name)" } ?? "Width"
        item.isEnabled = app != nil
        let share = app.flatMap { tiling.appWidths[$0.bundleID] }
        for entry in menu.items {
            entry.representedObject = app?.bundleID
            let choice = entry.tag < AppWidths.choices.count ? AppWidths.choices[entry.tag].share : nil
            entry.state = choice == share ? .on : .off
        }
    }

    /// Keep the choice for the app named in the item, and apply it.
    @objc func choose(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        let share = sender.tag < AppWidths.choices.count ? AppWidths.choices[sender.tag].share : nil
        var kept = chosen
        kept[bundleID] = share
        defaults.set(kept, forKey: Self.key)
        tiling.setWidth(share ?? configured[bundleID] ?? AppWidths.read(file)[bundleID], for: bundleID)
    }
}
