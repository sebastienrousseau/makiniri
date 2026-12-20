// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The menu-bar app: its menu, the first-run welcome, and the binary
// driven over Accessibility as a user would click it. Fixture windows
// only.

import AppKit
import FixtureKit
@testable import MakiniriHost
@testable import MakiniriPlatform
@testable import Tiling
import Testing

extension WindowTests {
    @Test func theHostMenuTilesRescuesReportsAndStops() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let frames = { [FixtureName.a, .b].map { Fixtures.request("frame", $0) } }
        let before = frames()
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let only = TileOptions(pids: pids, state: Scratch.state())
        let strip = URL(fileURLWithPath: Binaries.strip)
        let refused = HostDelegate(trust: { false }, strip: strip, options: only, config: Scratch.config())
        refused.toggleTiling()
        refused.refreshSettings()
        #expect(refused.accessNote.stringValue.contains("needs your permission") && !refused.accessButton.isHidden)
        #expect(refused.status.title == "Allow Makiniri in \(PrivacyPane.name()), then Start Tiling")
        let broken = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: "/nonexistent/strip"), options: only,
                                  config: Scratch.config())
        broken.toggleTiling()
        #expect(broken.status.title.hasPrefix("cannot start"))

        let host = HostDelegate(trust: { true }, strip: strip, options: only, defaults: try Self.welcomed(),
                                config: Scratch.config())
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let item = try #require(host.statusItem)
        defer { NSStatusBar.system.removeStatusItem(item) }
        // As simple as macOS's own menus: what is set once is in Settings.
        let titles = ["Tiling", "Not tiling", "Try Layout With", "Tile Every App", "", "Undo Layout",
                      "Which Window Was It?", "Always Float", "Width", "", "Rescue Windows", "",
                      "About Makiniri", "Keyboard Shortcuts…", "Settings…", "Restart to Update", "", "Quit Makiniri"]
        let menu = try #require(item.menu)
        #expect(menu.items.map(\.title) == titles && host.welcome == nil)
        #expect(menu.items.first?.view?.subviews.contains(host.tileSwitch) == true, "a switch, as macOS's are")
        #expect(host.recovery.undo.keyEquivalentModifierMask == [.option, .command], "never Command-Z alone")
        host.menuNeedsUpdate(menu)
        #expect(!host.rescueItem.isHidden && host.tileSwitch.state == .off, "Rescue Windows only when not tiling")
        // The setting said, either way, with what it means for the strip.
        host.showSpaces(separate: false)
        #expect(host.spacesNote.stringValue.contains("Off. ") && host.spacesNote.stringValue.contains("next display"))
        host.showSpaces(separate: true)
        #expect(host.spacesNote.stringValue.contains("On. ") && host.spacesNote.stringValue.contains("own strip"))
        host.tileSwitch.state = .on
        host.switchTiling()
        #expect(host.status.title == "Tiling 2 windows" && host.tileSwitch.state == .on)
        host.menuNeedsUpdate(menu)
        #expect(host.rescueItem.isHidden)
        // The icon says where the focus is, to VoiceOver and on hover.
        let said = try #require(item.button?.toolTip)
        #expect(item.button?.image?.accessibilityDescription == "Makiniri: \(said)")
        #expect(said == "2 columns" || said.hasSuffix(" of 2"), "\(said)")
        #expect(frames() != before)
        host.rescue()
        #expect(host.status.title == "Brought back 0 windows")
        host.switchTiling()
        #expect(host.status.title == "Put 2 windows back" && host.tileSwitch.state == .off)
        #expect(item.button?.image === HostDelegate.symbol)
        #expect(frames() == before)
        host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        let reporter = HostDelegate(config: Scratch.config())
        reporter.showReport()
        reporter.showReport()
        let text = (reporter.reportWindow?.contentView as? NSScrollView)?.documentView as? NSTextView
        #expect(text?.string.contains("capability report") == true)
        reporter.reportWindow?.close()
        #expect(HostApp.version == "dev")
    }

    /// Tiling resumes at launch after a quit, and says why it stopped on
    /// its own; once the person stops it, the next launch waits.
    @Test func tilingResumesAtLaunchUnlessThePersonStoppedIt() throws {
        let fixture = try Fixtures.launch(.b)
        defer { Fixtures.finish(.b, fixture) }
        let pid = try #require(Fixtures.request("pid", .b).flatMap { pid_t($0) })
        let defaults = try Self.welcomed()
        let launched = Notification(name: NSApplication.didFinishLaunchingNotification)
        let launch = {
            let host = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: Binaries.strip),
                                    options: TileOptions(pids: [pid], state: Scratch.state()), defaults: defaults,
                                    config: Scratch.config())
            host.applicationDidFinishLaunching(launched)
            host.statusItem.map(NSStatusBar.system.removeStatusItem)
            return host
        }
        let first = launch()
        #expect(!first.tiling.isTiling, "never tiled: the launch waits")
        first.toggleTiling()
        #expect(defaults.bool(forKey: HostDelegate.tilingKey))
        first.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        #expect(!first.tiling.isTiling && defaults.bool(forKey: HostDelegate.tilingKey), "a quit keeps it on")

        let second = launch()
        #expect(second.tiling.isTiling && second.status.title == "Tiling 1 windows")
        second.stopped(Stopped(restored: 1, reason: "makiniri-strip exited"))
        #expect(second.status.title == "Stopped: makiniri-strip exited; put 1 windows back")
        #expect(defaults.bool(forKey: HostDelegate.tilingKey), "an error keeps it on")
        second.toggleTiling()
        #expect(second.status.title == "Put 1 windows back" && !defaults.bool(forKey: HostDelegate.tilingKey))

        let third = launch()
        #expect(!third.tiling.isTiling, "the person stopped it: the launch waits")
    }

    /// Defaults that have already shown the welcome.
    static func welcomed(_ seen: Bool = true) throws -> UserDefaults {
        let suite = "com.sebastienrousseau.makiniri.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(seen, forKey: HostDelegate.welcomedKey)
        return defaults
    }

    @Test func theWelcomeShowsOnceAndStartsTiling() throws {
        let fixture = try Fixtures.launch(.b)
        defer { Fixtures.finish(.b, fixture) }
        let pid = try #require(Fixtures.request("pid", .b).flatMap { pid_t($0) })
        let defaults = try Self.welcomed(false)
        let launched = Notification(name: NSApplication.didFinishLaunchingNotification)
        let host = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: Binaries.strip),
                                options: TileOptions(pids: [pid], state: Scratch.state()), defaults: defaults,
                                    config: Scratch.config())
        host.applicationDidFinishLaunching(launched)
        defer { host.statusItem.map(NSStatusBar.system.removeStatusItem) }
        #expect(host.welcome?.isVisible == true && defaults.bool(forKey: HostDelegate.welcomedKey))
        // The example strip, before any permission is asked.
        let preview = try #require(host.preview)
        #expect(preview.content.window === host.welcome && preview.place.stringValue == "Browser · 2 of 5")
        host.startFromWelcome()
        #expect(host.welcome == nil && host.preview == nil && host.tiling.isTiling, "closed, its model stopped")
        host.startFromWelcome()
        #expect(host.tiling.isTiling)
        host.showKeys()
        #expect(host.tiling.keys.isShown)

        // "Always Float" names an app and floats it, remembered across launches.
        let menu = try #require(host.statusItem?.menu)
        host.menuNeedsUpdate(menu)
        #expect(host.floatItem.isEnabled == (host.tiling.frontApp != nil))
        host.floatItem.representedObject = "com.example.app"
        host.toggleFloatApp(host.floatItem)
        #expect(host.tiling.floatingApps == ["com.example.app"])
        #expect(defaults.stringArray(forKey: HostDelegate.floatingKey) == ["com.example.app"])
        host.toggleFloatApp(host.floatItem)
        #expect(host.tiling.floatingApps.isEmpty)
        host.floatItem.representedObject = nil
        host.toggleFloatApp(host.floatItem)
        #expect(host.tiling.floatingApps.isEmpty)
        #expect(HostDelegate.floatEntry(for: nil, floating: []) == ("Always Float", .off))
        let notes = (name: "Notes", bundleID: "com.apple.Notes")
        #expect(HostDelegate.floatEntry(for: notes, floating: ["com.apple.Notes"]) == ("Always Float Notes", .on))
        #expect(HostDelegate.floatEntry(for: notes, floating: []) == ("Always Float Notes", .off))
        host.toggleTiling()
        #expect(!host.tiling.isTiling && !host.tiling.keys.isShown)
        let again = HostDelegate(defaults: defaults, config: Scratch.config())
        again.applicationDidFinishLaunching(launched)
        defer { again.statusItem.map(NSStatusBar.system.removeStatusItem) }
        #expect(again.welcome == nil)
    }

    @Test func optionOnTheSwitchReleasesAndSettingsHoldWhatIsSetOnce() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let frames = { [FixtureName.a, .b].map { Fixtures.request("frame", $0) } }
        let before = frames()
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let host = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: Binaries.strip),
                                options: TileOptions(pids: pids, state: Scratch.state()),
                                defaults: try Self.welcomed(), config: Scratch.config())
        _ = host.makeMenu()
        // With Option held, turning tiling off leaves the windows as tiled.
        host.switchTiling()
        let tiled = frames()
        host.optionHeld = { true }
        host.switchTiling()
        #expect(host.status.title.hasPrefix("Released the windows where they are") && host.tileSwitch.state == .off)
        #expect(frames() == tiled && tiled != before)
        host.optionHeld = { false }
        // Settings: made once, the moved items in it, shown in front,
        // above the app that was (the owner's kitty, here fixture A).
        NSRunningApplication(processIdentifier: pids[0])?.activate()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        host.showSettings()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let order = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? [])
        let place = { (pid: pid_t) in order.firstIndex { $0[kCGWindowOwnerPID as String] as? pid_t == pid } }
        let mine = try #require(place(getpid())), theirs = try #require(place(pids[0]))
        #expect(mine < theirs, "Settings in front of the app that was")
        let settings = try #require(host.settingsWindow)
        host.showSettings()
        #expect(host.settingsWindow === settings && settings.isVisible && settings.title == "General")
        let tabs = try #require(settings.contentViewController as? NSTabViewController)
        #expect(tabs.tabViewItems.map(\.label) == ["General", "Layout", "Shortcuts", "Apps"])
        let shown = SettingsWindow.views(in: tabs)
        for control in [host.layoutOptions.scrolling, host.presentBox, host.loginBox, host.spacesNote, host.appsNote,
                        host.accessNote, host.updates.automatic, host.updates.checkNow] {
            #expect(shown.contains(control), "\(control) is in Settings")
        }
        #expect(host.accessNote.stringValue.hasPrefix("✓ Makiniri is allowed") && host.accessButton.isHidden,
                "trusted here: nothing to do")
        host.accessNote.stringValue = ""
        host.applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))
        #expect(!host.accessNote.stringValue.isEmpty, "read again on coming back, Settings open")
        settings.close()
        host.accessNote.stringValue = ""
        host.applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))
        #expect(host.accessNote.stringValue.isEmpty, "Settings closed: nothing to read")
        // About: macOS's own window, saying what Makiniri is.
        #expect(HostDelegate.credits.string.hasPrefix(HostApp.about))
        host.showAbout()
        let about = try #require(host.aboutWindow)
        about.close()
        host.showAbout()
        #expect(host.aboutWindow === about && about.isVisible, "the same window, in front again")
        about.close()
        var opened: [URL] = []
        host.openURL = { opened.append($0); return true }
        host.openPrivacy()
        #expect(opened.first?.absoluteString.hasSuffix("Privacy_Accessibility") == true)
    }

    /// P1.17: one switch, remembered across launches, that keeps app
    /// names off the screen (the overview shows icons only).
    @Test func presentationModeIsOneSwitchRememberedAcrossLaunches() throws {
        let defaults = try Self.welcomed()
        let launched = Notification(name: NSApplication.didFinishLaunchingNotification)
        let host = HostDelegate(trust: { true }, defaults: defaults)
        host.applicationDidFinishLaunching(launched)
        defer { host.statusItem.map(NSStatusBar.system.removeStatusItem) }
        #expect(host.presentBox.state == .off && !host.tiling.presenting)
        host.togglePresentation()
        #expect(host.presentBox.state == .on && host.tiling.presenting)
        #expect(defaults.bool(forKey: HostDelegate.presentingKey))
        let again = HostDelegate(trust: { true }, defaults: defaults)
        again.applicationDidFinishLaunching(launched)
        defer { again.statusItem.map(NSStatusBar.system.removeStatusItem) }
        #expect(again.presentBox.state == .on && again.tiling.presenting)
        again.togglePresentation()
        #expect(!again.tiling.presenting && !defaults.bool(forKey: HostDelegate.presentingKey))
    }

    /// Open at Login is the person's click, either way, and says when
    /// macOS refuses; a stand-in, so the Mac's login items never change.
    @Test func openAtLoginIsTheirClickAndARefusalIsSaid() throws {
        struct Refused: Error {}
        final class Login { var isOn = false; var refuse = false }
        let state = Login()
        let login = LoginItem(isOn: { state.isOn },
                              register: { if state.refuse { throw Refused() }; state.isOn = true },
                              unregister: { state.isOn = false })
        let host = HostDelegate(trust: { true }, defaults: try Self.welcomed(), login: login)
        let menu = host.makeMenu()
        host.menuNeedsUpdate(menu)
        #expect(host.loginBox.state == .off)
        host.toggleLogin()
        #expect(state.isOn && host.loginBox.state == .on)
        host.toggleLogin()
        #expect(!state.isOn && host.loginBox.state == .off)
        state.refuse = true
        host.toggleLogin()
        #expect(!state.isOn && host.loginBox.state == .off)
        #expect(host.status.title.hasPrefix("Cannot change Open at Login"))
        // Ticked from outside (System Settings): the menu says so.
        state.isOn = true
        host.menuNeedsUpdate(menu)
        #expect(host.loginBox.state == .on)
        // This app's own item is only read here, never changed.
        _ = LoginItem.app.isOn()
    }

    /// The host binary: `--report`, then the menu-bar app quit through
    /// its own menu, pressed over Accessibility as a user would click it.
    @Test func theHostBinaryReportsAndQuitsFromItsMenu() throws {
        let report = Child.run(Binaries.path("Makiniri"), ["--report"])
        #expect(report.status == 0 && report.stdout.contains("Makiniri dev capability report"))
        let host = Process()
        host.executableURL = URL(fileURLWithPath: Binaries.path("Makiniri"))
        try host.run()
        defer { if host.isRunning { host.terminate() } }
        let app = AXUIElementCreateApplication(host.processIdentifier)
        var item: AXUIElement?
        try wait("the status item appears") {
            item = AXRead.element(app, "AXExtrasMenuBar").flatMap { AXRead.children($0).first }
            return item != nil
        }
        AXUIElementPerformAction(try #require(item), kAXPressAction as CFString)
        var quit: AXUIElement?
        try wait("the menu opens") {
            let menus = item.map(AXRead.children) ?? []
            quit = menus.flatMap(AXRead.children).first { AXRead.title($0) == "Quit Makiniri" }
            return quit != nil
        }
        AXUIElementPerformAction(try #require(quit), kAXPressAction as CFString)
        #expect(host.end(), "host exits")
        #expect(host.terminationReason == .exit && host.terminationStatus == 0)
    }
}
