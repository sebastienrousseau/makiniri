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
            ("Permission", [accessNote, accessButton]),
            ("Updates", [updates.automatic, updates.checkNow, updates.note]),
            ("Sharing", [presentBox, note("""
                While you share your screen, the overview shows app icons \
                only. VoiceOver still names every window.
                """)]),
            ("Troubleshooting", [note("""
                Report a Problem opens a new issue on GitHub with a report \
                of what macOS lets Makiniri do with each app. You read it \
                and send it yourself; it names apps, never window titles.
                """),
                SettingsWindow.link("Report a Problem…", target: self, action: #selector(reportProblem as () -> Void)),
                SettingsWindow.link("Show Report…", target: self, action: #selector(showReport))])
        ])
        let layout = Page(title: "Layout", symbol: "rectangle.split.3x1", sections: [
            ("Scrolling", [layoutOptions.scrolling, note("""
                How far the strip moves to show the focused column. niri's \
                default moves only as far as needed.
                """), layoutOptions.single]),
            ("Windows", [layoutOptions.width, note("How wide a new window opens."), layoutOptions.animate]),
            ("Gaps", [layoutOptions.gapsRow()]),
            ("Focus", [layoutOptions.follows, layoutOptions.warps]),
            ("Overview", [layoutOptions.corner, note("Move the pointer into this corner to see every window.")]),
            ("Displays", [spacesNote])
        ])
        let apps = Page(title: "Apps", symbol: "macwindow.on.rectangle", sections: [
            ("Tiled", [appsNote]),
            ("Floating", [note("""
                Apps that place their own window, such as CleanMyMac, float \
                without being asked. To float the app in front, choose \
                Always Float for it in the Makiniri menu.
                """)])
        ])
        let keys = Page(title: "Shortcuts", symbol: "keyboard", header: shortcuts.page(), sections: [])
        return [general, layout, keys, apps]
    }

    /// Read what Settings shows afresh: Open at Login, the permission,
    /// the Spaces setting and where each app stands.
    func refreshSettings() {
        loginBox.state = login.isOn() ? .on : .off
        let allowed = trust()
        accessNote.stringValue = allowed
            ? "✓ Makiniri is allowed to arrange your windows."
            : "Makiniri needs your permission to arrange windows. Click the button, then turn Makiniri on."
        accessButton.isHidden = allowed
        showSpaces(separate: Spaces.separate)
        let lines = tiling.coverage().map(\.line)
        appsNote.stringValue = lines.isEmpty ? "Shown once tiling starts." : lines.joined(separator: "\n")
        layoutOptions.update()
    }

    /// System Settings, at the list that allows control (`PrivacyPane`).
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
