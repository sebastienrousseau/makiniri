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
    /// The space around windows, 0 to 32 points.
    let gaps = NSSlider(value: Behaviour.defaultGaps, minValue: 0, maxValue: 32, target: nil, action: nil)
    let gapsValue = NSTextField(labelWithString: "")
    /// A new window's width: one of `widths`.
    let width = NSPopUpButton()
    let animate = NSButton(checkboxWithTitle: "Animate windows as they move", target: nil, action: nil)
    /// The corner that opens the overview: off, then `Corner.allCases`.
    let corner = NSPopUpButton()

    static let widths: [(title: String, share: Double)] = [("One third", 1 / 3), ("Half", 0.5),
                                                           ("Two thirds", 2 / 3)]
    static let corners = ["Off", "Top left", "Top right", "Bottom left", "Bottom right"]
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
        width.addItems(withTitles: Self.widths.map(\.title))
        corner.addItems(withTitles: Self.corners)
        gaps.numberOfTickMarks = 5
        for (control, action) in [(single, #selector(toggleSingle)), (follows, #selector(toggleFollows)),
                                  (warps, #selector(toggleWarps)), (gaps, #selector(setGaps)),
                                  (width, #selector(setWidth)), (animate, #selector(toggleAnimate)),
                                  (corner, #selector(setCorner))] as [(NSControl, Selector)] {
            control.target = self
            control.action = action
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
        gaps.doubleValue = now.gaps
        gapsValue.stringValue = "\(Int(now.gaps.rounded())) pt"
        width.selectItem(at: Self.widths.firstIndex { abs($0.share - (now.defaultWidth ?? 0.5)) < 0.01 } ?? 1)
        animate.state = now.slowdown == nil ? .off : .on
        corner.selectItem(at: now.hotCorners.first.flatMap { Corner.allCases.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
    }

    /// The gaps row: the slider and its value.
    func gapsRow() -> NSView {
        // The slider takes the controls' column at the golden section.
        gaps.widthAnchor.constraint(equalToConstant: Golden.split(SettingsWindow.column).major).isActive = true
        let row = NSStackView(views: [gaps, gapsValue])
        row.spacing = Golden.near
        return row
    }

    @objc func setGaps() {
        let points = gaps.doubleValue.rounded()
        choose { $0.gaps = points }
    }

    @objc func setWidth() {
        let share = Self.widths[max(width.indexOfSelectedItem, 0)].share
        choose { $0.defaultWidth = share }
    }

    @objc func toggleAnimate() {
        choose { $0.slowdown = $0.slowdown == nil ? 1 : nil }
    }

    @objc func setCorner() {
        let index = corner.indexOfSelectedItem
        choose { $0.hotCorners = index > 0 ? [Corner.allCases[index - 1]] : [] }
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
