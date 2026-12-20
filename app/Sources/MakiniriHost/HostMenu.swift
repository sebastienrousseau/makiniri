// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The menu and Settings: what they hold and how they are made and kept
// current. The host's state and actions are in `HostDelegate`.

import AppKit
import Tiling

extension HostDelegate {
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        status.isEnabled = false
        floatItem.target = self
        rescueItem.target = self
        configItem.isHidden = true
        let top: [NSMenuItem] = [tileItem, status, trial.item, trial.everyApp, .separator()]
        let app: [NSMenuItem] = [floatItem, widths.item, configItem, rescueItem, .separator()]
        let end: [NSMenuItem] = [entry("Keyboard Shortcuts…", #selector(showKeys), ""),
                                 entry("Settings…", #selector(showSettings), ","), .separator(),
                                 entry("Quit Makiniri", #selector(quit), "q")]
        (top + recovery.items + app + end).forEach(menu.addItem)
        menu.delegate = self
        return menu
    }

    /// The switch's row: "Tiling" and the switch, as macOS's own menus
    /// show one.
    func switchItem() -> NSMenuItem {
        let label = NSTextField(labelWithString: "Tiling")
        label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tileSwitch.controlSize = .small
        tileSwitch.target = self
        tileSwitch.action = #selector(switchTiling)
        tileSwitch.setAccessibilityLabel("Tiling")
        let row = NSStackView(views: [label, tileSwitch])
        row.distribution = .fill // the label takes the room: the switch at the right edge
        row.edgeInsets = NSEdgeInsets(top: 4, left: 14, bottom: 4, right: 14)
        row.frame = NSRect(x: 0, y: 0, width: 260, height: 30)
        let item = NSMenuItem(title: "Tiling", action: nil, keyEquivalent: "")
        item.view = row
        return item
    }

    /// The switch, flipped: tiling on or off; off with Option held leaves
    /// every window where it is. The switch then shows what happened, as
    /// starting can be refused.
    @objc func switchTiling() {
        if tiling.isTiling, optionHeld() {
            tiling.releaseAll()
        } else {
            toggleTiling()
        }
        tileSwitch.state = tiling.isTiling ? .on : .off
    }

    /// Settings, made once and shown in front.
    @objc func showSettings() {
        let report = NSButton(title: "Capability Report…", target: self, action: #selector(showReport))
        let window = settingsWindow ?? SettingsWindow.make([
            ("Scrolling", [layoutOptions.scrolling, layoutOptions.single]),
            ("Focus", [layoutOptions.follows, layoutOptions.warps]),
            ("Screen", [presentBox]),
            ("Displays", [spacesNote]),
            ("Startup", [loginBox]),
            ("Tiled apps", [appsNote]),
            ("", [report])
        ])
        settingsWindow = window
        refreshSettings()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Read what Settings shows afresh: Open at Login, the Spaces
    /// setting and where each app stands.
    func refreshSettings() {
        loginBox.state = login.isOn() ? .on : .off
        showSpaces(separate: Spaces.separate)
        let lines = tiling.coverage().map(\.line)
        appsNote.stringValue = lines.isEmpty ? "Shown once tiling starts." : lines.joined(separator: "\n")
        layoutOptions.update()
    }

    /// Name the app in use in "Always Float", ticked when it floats, and
    /// read where each app stands (a person's action, P1.10).
    func menuNeedsUpdate(_ menu: NSMenu) {
        recovery.update()
        trial.update(tiling: tiling.isTiling, trial: tiling.isTrial)
        if let notice = tiling.takeNotice() { status.title = notice }
        tileSwitch.state = tiling.isTiling ? .on : .off
        rescueItem.isHidden = tiling.isTiling
        let app = tiling.frontApp
        (floatItem.title, floatItem.state) = Self.floatEntry(for: app, floating: tiling.floatingApps)
        floatItem.representedObject = app?.bundleID
        floatItem.isEnabled = app != nil
        widths.update(for: app)
        refreshSettings()
    }
}
