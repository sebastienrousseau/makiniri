// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// "Layout": niri's behaviour options, where the view goes when the focus
// moves and how the pointer and the focus follow each other. Each choice
// is remembered and applies at once.

import AppKit
import Tiling

@MainActor final class BehaviourMenu: NSObject {
    let item = NSMenuItem(title: "Layout", action: nil, keyEquivalent: "")
    private let menu = NSMenu()
    private let tiling: TilingController
    private let defaults: UserDefaults
    /// The centring entries, in `Behaviour.Centring.allCases` order.
    private(set) var centring: [NSMenuItem] = []
    private let single = NSMenuItem(title: "Centre a Column on Its Own", action: nil, keyEquivalent: "")
    private let follows = NSMenuItem(title: "Focus Follows the Pointer", action: nil, keyEquivalent: "")
    private let warps = NSMenuItem(title: "Move the Pointer to the Focus", action: nil, keyEquivalent: "")

    static func title(_ mode: Behaviour.Centring) -> String {
        switch mode {
        case .never: "Scroll Only as Far as Needed"
        case .always: "Always Centre the Focused Column"
        case .onOverflow: "Centre When It Will Not Fit Beside"
        }
    }

    init(tiling: TilingController, defaults: UserDefaults) {
        self.tiling = tiling
        self.defaults = defaults
        super.init()
        tiling.behaviour = Behaviour.read(defaults)
        for (tag, mode) in Behaviour.Centring.allCases.enumerated() {
            let entry = NSMenuItem(title: Self.title(mode), action: #selector(centre), keyEquivalent: "")
            entry.target = self
            entry.tag = tag
            centring.append(entry)
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        for (entry, action) in [(single, #selector(toggleSingle)), (follows, #selector(toggleFollows)),
                                (warps, #selector(toggleWarps))] {
            entry.action = action
            entry.target = self
            if entry === follows { menu.addItem(.separator()) }
            menu.addItem(entry)
        }
        item.submenu = menu
        update()
    }

    /// Tick the options in force.
    func update() {
        let now = tiling.behaviour
        for (entry, mode) in zip(centring, Behaviour.Centring.allCases) {
            entry.state = mode == now.centring ? .on : .off
        }
        single.state = now.centreSingle ? .on : .off
        follows.state = now.focusFollowsMouse ? .on : .off
        warps.state = now.warpPointer ? .on : .off
    }

    @objc func centre(_ sender: NSMenuItem) {
        let modes = Behaviour.Centring.allCases
        guard modes.indices.contains(sender.tag) else { return }
        choose { $0.centring = modes[sender.tag] }
    }

    @objc func toggleSingle() {
        choose { $0.centreSingle.toggle() }
    }

    @objc func toggleFollows() {
        choose { $0.focusFollowsMouse.toggle() }
    }

    @objc func toggleWarps() {
        choose { $0.warpPointer.toggle() }
    }

    /// Follow the config file over the choices kept here; with no file,
    /// the choices alone.
    func configure(_ file: ConfigFile?) {
        let chosen = Behaviour.read(defaults)
        tiling.behaviour = file?.overlaid(on: chosen) ?? chosen
        update()
    }

    private func choose(_ change: (inout Behaviour) -> Void) {
        var next = tiling.behaviour
        change(&next)
        next.write(defaults)
        tiling.behaviour = next
        update()
    }
}
