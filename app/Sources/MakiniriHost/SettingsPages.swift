// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What Settings and About say: Settings' pages (General, Layout, Apps),
// each control explained for someone opening Makiniri for the first
// time, and the About window macOS draws for every app.

import AppKit
import Tiling

extension HostDelegate {
    /// Settings, made once and shown in front.
    @objc func showSettings() {
        let window = settingsWindow ?? SettingsWindow.make(settingsPages())
        settingsWindow = window
        refreshSettings()
        HostApp.bringFront(window)
    }

    private func settingsPages() -> [SettingsWindow.Page] {
        typealias Page = SettingsWindow.Page
        let note = SettingsWindow.note
        let general = Page(title: "General", symbol: "gearshape",
                           header: SettingsWindow.header(version: HostApp.version, about: HostApp.about), sections: [
            ("Startup", [loginBox, note("""
                Makiniri tiles as soon as it opens. Turning Tiling off, or \
                Option-Command-Q, puts every window back where it was.
                """)]),
            ("Permission", [accessNote, SettingsWindow.link("Open Privacy & Security…", target: self,
                                                            action: #selector(openPrivacy))]),
            ("Sharing", [presentBox, note("""
                While you share your screen, the overview shows app icons \
                only. VoiceOver still names every window.
                """)])
        ])
        let layout = Page(title: "Layout", symbol: "rectangle.split.3x1", sections: [
            ("Scrolling", [layoutOptions.scrolling, note("""
                How far the strip moves to show the focused column. niri's \
                default moves only as far as needed.
                """), layoutOptions.single]),
            ("Focus", [layoutOptions.follows, layoutOptions.warps]),
            ("Displays", [spacesNote]),
            ("Config File", [note("""
                Gaps, widths, window rules and keys can also be set in \
                ~/.config/makiniri/config.kdl, in niri's own format. \
                Makiniri reads it again within a second of a save.
                """)])
        ])
        let apps = Page(title: "Apps", symbol: "macwindow.on.rectangle", sections: [
            ("Tiled", [appsNote]),
            ("Floating", [note("""
                Apps that place their own window, such as CleanMyMac, float \
                without being asked. To float the app in front, choose \
                Always Float for it in the Makiniri menu.
                """)]),
            ("Diagnostics", [note("What macOS lets Makiniri do with each running app's windows."),
                             SettingsWindow.link("Capability Report…", target: self, action: #selector(showReport))])
        ])
        let keys = Page(title: "Shortcuts", symbol: "keyboard", header: shortcuts.page(), sections: [])
        return [general, layout, keys, apps]
    }

    /// Read what Settings shows afresh: Open at Login, the permission,
    /// the Spaces setting and where each app stands.
    func refreshSettings() {
        loginBox.state = login.isOn() ? .on : .off
        accessNote.stringValue = trust()
            ? "Makiniri is allowed to arrange windows, in Privacy & Security > Accessibility."
            : "Makiniri is not allowed to arrange windows yet. Allow it in Privacy & Security > Accessibility."
        showSpaces(separate: Spaces.separate)
        let lines = tiling.coverage().map(\.line)
        appsNote.stringValue = lines.isEmpty ? "Shown once tiling starts." : lines.joined(separator: "\n")
        layoutOptions.update()
    }

    /// System Settings, at the Accessibility list.
    @objc func openPrivacy() {
        _ = Self.privacy.map(openURL)
    }

    static let privacy = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    /// macOS's own About window: the icon, name, version and copyright
    /// from the bundle, and what Makiniri is.
    @objc func showAbout() {
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "Makiniri", .credits: Self.credits])
        aboutWindow = aboutWindow ?? NSApp.windows.first { !before.contains(ObjectIdentifier($0)) }
        aboutWindow.map(HostApp.bringFront)
    }

    /// The About window's text: what Makiniri is and where it lives.
    static var credits: NSAttributedString {
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let text = NSMutableAttributedString(string: HostApp.about + "\n\n", attributes: [
            .font: small, .paragraphStyle: centred, .foregroundColor: NSColor.labelColor
        ])
        text.append(NSAttributedString(string: HostApp.home, attributes: [
            .font: small, .paragraphStyle: centred, .link: "https://" + HostApp.home
        ]))
        return text
    }
}
