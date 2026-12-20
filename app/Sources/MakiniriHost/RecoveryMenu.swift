// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The menu's way back to work while tiling (plan P1.14): Undo Layout;
// releasing every window is the Tiling switch with Option held, and the
// overview finds a window. When recovery found a record several windows
// could be, "Which Window Was It?" asks: pointing at a choice rings that
// window, and picking it sends it back where it was before tiling.
// Tiling does the moving (AGENTS.md rule 1).

import AppKit
import Tiling

@MainActor
final class RecoveryMenu: NSObject, NSMenuDelegate {
    /// Shown with its global shortcut, Option-Command-Z; Command-Z stays
    /// the app's own.
    let undo = NSMenuItem(title: "Undo Layout", action: #selector(undoLayout), keyEquivalent: "z")
    let which = NSMenuItem(title: "Which Window Was It?", action: nil, keyEquivalent: "")
    private let tiling: TilingController

    init(tiling: TilingController) {
        self.tiling = tiling
        super.init()
        undo.target = self
        undo.keyEquivalentModifierMask = [.option, .command]
        which.submenu = NSMenu()
        which.submenu?.delegate = self
    }

    var items: [NSMenuItem] { [undo, which] }

    /// Match the items to tiling as it is now, as the menu opens.
    func update() {
        undo.isEnabled = tiling.isTiling
        which.isHidden = tiling.choices.isEmpty
        which.submenu?.items = tiling.choices.enumerated().flatMap { index, choice in
            asking(index, choice)
        }
    }

    /// One record's question: its app, each window it could be, and
    /// leaving them all where they are.
    private func asking(_ index: Int, _ choice: RecoveryChoice) -> [NSMenuItem] {
        let name = NSRunningApplication.runningApplications(withBundleIdentifier: choice.app).first?.localizedName
        let header = NSMenuItem(title: "A window of \(name ?? choice.app):", action: nil, keyEquivalent: "")
        header.isEnabled = false
        let windows = (0..<choice.count).map { window in
            item(choice.place(of: window), #selector(chose(_:)), Pick(choice: index, window: window))
        }
        let leave = item("Leave Them Where They Are", #selector(leave(_:)), Pick(choice: index, window: nil))
        return [header] + windows + [leave, .separator()]
    }

    /// Ring the window the pointer is on.
    private func item(_ title: String, _ action: Selector, _ pick: Pick) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.representedObject = pick
        item.target = self
        return item
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        let pick = item?.representedObject as? Pick
        guard let pick, let window = pick.window else { return tiling.unring() }
        tiling.highlight(pick.choice, window: window)
    }

    /// The item's window was the record's. An item that names none is
    /// not one of these and does nothing.
    @objc func chose(_ sender: NSMenuItem) {
        let pick = sender.representedObject as? Pick
        guard let pick, let window = pick.window else { return }
        tiling.choose(pick.choice, window: window)
    }

    @objc func leave(_ sender: NSMenuItem) {
        (sender.representedObject as? Pick).map { tiling.dismiss($0.choice) }
    }

    @objc func undoLayout() {
        tiling.undo()
    }
}

/// What an item of "Which Window Was It?" answers: the record, and the
/// window it names (none for leaving them all).
struct Pick: Equatable {
    let choice: Int
    let window: Int?
}
