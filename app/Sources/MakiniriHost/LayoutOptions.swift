// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Settings > Layout: niri's behaviour options, where the view goes when
// the focus moves and how the pointer and the focus follow each other.
// Each choice is remembered and applies at once.

import AppKit
import Tiling

@MainActor final class LayoutOptions: NSObject {
    /// Where the view goes: one of `Behaviour.Centring.allCases`, in order.
    let scrolling = NSPopUpButton()
    let single = NSButton(checkboxWithTitle: "Centre a column that is on its own", target: nil, action: nil)
    let follows = NSButton(checkboxWithTitle: "Focus follows the pointer", target: nil, action: nil)
    let warps = NSButton(checkboxWithTitle: "Move the pointer to the focused window", target: nil, action: nil)
    private let tiling: TilingController
    private let defaults: UserDefaults

    static func title(_ mode: Behaviour.Centring) -> String {
        switch mode {
        case .never: "Only as far as needed"
        case .always: "Always centre the focused column"
        case .onOverflow: "Centre when it will not fit beside"
        }
    }

    /// The pop-up's entries, in `Behaviour.Centring.allCases` order.
    var centring: [NSMenuItem] { scrolling.itemArray }

    init(tiling: TilingController, defaults: UserDefaults) {
        self.tiling = tiling
        self.defaults = defaults
        super.init()
        tiling.behaviour = Behaviour.read(defaults)
        for (tag, mode) in Behaviour.Centring.allCases.enumerated() {
            scrolling.addItem(withTitle: Self.title(mode))
            let entry = scrolling.lastItem
            entry?.tag = tag
            entry?.target = self
            entry?.action = #selector(centre)
        }
        for (box, action) in [(single, #selector(toggleSingle)), (follows, #selector(toggleFollows)),
                              (warps, #selector(toggleWarps))] {
            box.target = self
            box.action = action
        }
        update()
    }

    /// Show the options in force.
    func update() {
        let now = tiling.behaviour
        for (tag, mode) in Behaviour.Centring.allCases.enumerated() where mode == now.centring {
            scrolling.selectItem(withTag: tag)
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
