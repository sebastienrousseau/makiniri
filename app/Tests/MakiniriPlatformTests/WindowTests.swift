// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Tests that need real windows: fixture apps launched from the test
// process, read and moved through Accessibility. They run one at a time,
// as they share the fixtures' sockets, the screen and global shortcuts.

import AppKit
import Carbon.HIToolbox
@testable import FixtureDriving
import FixtureKit
@testable import MakiniriHost
@testable import MakiniriPlatform
@testable import Tiling
import Testing

@Suite(.serialized) @MainActor struct WindowTests {
    @Test func aFixtureAnswersEveryCommandAndQuits() throws {
        let fixture = try Fixtures.launch(.a)
        #expect(Fixtures.request("ping", .a) == "pong A")
        #expect(Fixtures.request("pid", .a) == String(fixture.processIdentifier))
        #expect(Fixtures.request("generation", .a) == "0")
        #expect(Fixtures.request("redraw", .a) == "1")
        #expect(Fixtures.request("frame", .a)?.split(separator: " ").count == 4)
        #expect(Fixtures.request("stall 10", .a) == "stalling 10")
        #expect(Fixtures.request("bogus", .a) == "error unknown command")
        #expect(Fixtures.request("quit", .a) == "bye")
        fixture.waitUntilExit()
        #expect(fixture.terminationStatus == 0)
    }

    @Test func aFixtureWithoutItsSocketExits() throws {
        Fixtures.stop(.d)
        let path = FixtureName.d.socketPath
        try? FileManager.default.removeItem(atPath: path)
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(atPath: path) }
        let child = Child.run(Binaries.path("MakiniriFixtureD"), [])
        #expect(child.status == 3)
        #expect(child.stderr.contains("control socket unavailable"))
    }

    @Test func theDriverCommandLine() throws {
        let driver = Binaries.path("makiniri-fixture-driver")
        Fixtures.stop(.c)
        let usage = Child.run(driver, [])
        #expect(usage.status == 2 && usage.stderr.contains("usage:"))
        #expect(Child.run(driver, ["fly", "A"]).status == 2)
        #expect(Child.run(driver, ["ping", "C"]).stdout == "no fixture C\n")
        #expect(Child.run(driver, ["close", "C"]).stderr.contains("fixture C is not running"))
        #expect(Child.run(driver, ["move", "C", "1", "2"]).status == 2)
        #expect(Child.run(driver, ["move", "C", "x", "2"]).stderr.contains("must be numbers"))
        let fixture = try Fixtures.launch(.c)
        #expect(Child.run(driver, ["ping", "C"]).stdout == "pong C\n")
        #expect(Child.run(driver, ["frame", "C"]).status == 0)
        let moved = Child.run(driver, ["move", "C", "300", "200"])
        #expect(moved.status == 0 && moved.stdout == "applied 300 200\n")
        let clamped = Child.run(driver, ["move", "C", "300", "-20000"])
        #expect(clamped.status == 1 && clamped.stdout.hasPrefix("mismatch requested 300 -20000"))
        #expect(Child.run(driver, ["close", "C"]).stdout == "closed\n")
        fixture.waitUntilExit()
        #expect(Child.run(driver, ["close", "C"]).status == 2)
    }

    @Test func aStalledFixtureRefusesWrites() throws {
        let fixture = try Fixtures.launch(.b)
        defer { Fixtures.stop(.b); fixture.waitUntilExit() }
        let pid = try #require(Fixtures.request("pid", .b).flatMap { pid_t($0) })
        let window = try #require(Driver.firstWindow(pid: pid))
        AXUIElementSetMessagingTimeout(window, Driver.timeout)
        #expect(Driver.move(window, to: CGPoint(x: 260, y: 180)) == .applied(CGPoint(x: 260, y: 180)))
        // The stall outlasts the refused calls below (each waits out the
        // 0.25 s timeout) with room to spare on a slow runner.
        #expect(Fixtures.request("stall 6000", .b) == "stalling 6000")
        usleep(100_000)
        #expect(Driver.move(window, to: CGPoint(x: 280, y: 180)) == .refused(.cannotComplete))
        #expect(Driver.landed(window, .zero) == .noWindow)
        #expect(Driver.press(Driver.closeButton(of: window)).hasPrefix("refused AXError"))
        #expect(AXWindows.frame(of: window) == nil)
        #expect(MoveResult.refused(.cannotComplete).description == "refused AXError -25204")
        try wait("the fixture to recover", seconds: 10) { AXWindows.frame(of: window) != nil }
        #expect(Driver.closeWindow(pid: pid) == "closed")
        #expect(Driver.closeWindow(pid: -1) == "no window")
        #expect(Driver.move(pid: -1, to: .zero) == .noWindow)
        #expect(MoveResult.noWindow.description == "no window")
    }

    @Test func theObserverCountsNothingForAMissingApp() {
        let (error, count) = Observer.windowCount(pid: -1)
        #expect(error != .success && count == 0)
        #expect(Observer.name(nil, pid: 42) == "pid 42")
        #expect(Observer.name("Finder", pid: 42) == "Finder")
        #expect(PrivateSurfaces.state(of: "dlsym") == .unverified)
        #expect(PrivateSurfaces.state(of: "makiniri_no_such_symbol") == .absent)
    }

    @Test func theObserverSeesAFixtureWindow() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.stop(.a); fixture.waitUntilExit() }
        #expect(Observer.isTrusted())
        #expect(Observer.requestTrust())
        let seen = Observer.survey().first { $0.pid == fixture.processIdentifier }
        #expect(seen?.access == .allowed)
        #expect(seen?.windows == 1)
    }

    @Test func theHostMenuTilesRescuesReportsAndStops() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.stop($0.0); $0.1.waitUntilExit() } }
        let frames = { [FixtureName.a, .b].map { Fixtures.request("frame", $0) } }
        let before = frames()
        let pids = try [FixtureName.a, .b].map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let only = TileOptions(pids: pids)
        let strip = URL(fileURLWithPath: Binaries.strip)
        let refused = HostDelegate(trust: { false }, strip: strip, options: only)
        refused.toggleTiling()
        #expect(refused.status.title == "Allow Makiniri in Accessibility, then Start Tiling")
        let broken = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: "/nonexistent/strip"), options: only)
        broken.toggleTiling()
        #expect(broken.status.title.hasPrefix("cannot start"))

        let host = HostDelegate(trust: { true }, strip: strip, options: only)
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let item = try #require(host.statusItem)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let titles = ["Not tiling", "", "Start Tiling", "Rescue Windows", "Capability Report", "", "Quit Makiniri"]
        #expect(item.menu?.items.map(\.title) == titles)
        host.toggleTiling()
        #expect(host.status.title == "Tiling 2 windows" && host.tileItem?.title == "Stop Tiling")
        #expect(item.button?.image?.accessibilityDescription == "Makiniri: 2 columns")
        #expect(frames() != before)
        host.rescue()
        #expect(host.status.title == "Brought back 0 windows")
        host.toggleTiling()
        #expect(host.status.title == "Put 2 windows back" && host.tileItem?.title == "Start Tiling")
        #expect(item.button?.image === HostDelegate.symbol)
        #expect(frames() == before)
        host.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        let reporter = HostDelegate()
        reporter.showReport()
        reporter.showReport()
        let text = (reporter.reportWindow?.contentView as? NSScrollView)?.documentView as? NSTextView
        #expect(text?.string.contains("capability report") == true)
        reporter.reportWindow?.close()
        #expect(HostApp.version == "dev")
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
        host.waitUntilExit()
        #expect(host.terminationReason == .exit && host.terminationStatus == 0)
    }

    @Test func theStripPreviewArrangesAndRestoresFixtures() throws {
        let fixtures = try FixtureName.allCases.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.stop($0.0); $0.1.waitUntilExit() } }
        let before = FixtureName.allCases.map { Fixtures.request("frame", $0) }
        let windows = FixtureWindows.find()
        #expect(windows.map(\.name) == FixtureName.allCases)
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        var quit = false
        let preview = Preview(engine: engine, windows: windows, terminate: { quit = true })
        let screen = try #require(NSScreen.main)
        let area = viewport(visible: screen.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(try preview.start(viewport: area).get() == ())
        for action in [StripAction.focusLeft, .moveLeft, .moveRight, .cycleWidth, .fullWidth, .fullWidth] {
            #expect(try preview.perform(action).get() == ())
        }
        preview.handle(.focusRight)
        #expect(Fixtures.request("frame", .a) != before[0])
        preview.perform(.quit)
        #expect(quit)
        #expect(FixtureName.allCases.map { Fixtures.request("frame", $0) } == before)
        #expect(viewport(visible: nil, primary: nil) == .zero)
        #expect(AXWindows.windows(of: -1).isEmpty)
    }

    @Test func theStripEngineReportsRefusalsAndExits() throws {
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        if case .failure(let error) = engine.send("fly") {
            #expect(error.description == "model refused: send viewport first")
        } else {
            Issue.record("an unknown command was accepted")
        }
        #expect(StripEngine(executable: URL(fileURLWithPath: "/nonexistent/makiniri-strip")) == nil)
        let gone = try #require(StripEngine(executable: URL(fileURLWithPath: "/usr/bin/true")))
        usleep(200_000)
        for _ in 0..<2 {
            if case .failure(let error) = gone.send("focus-left") {
                #expect(error.description == "makiniri-strip exited")
            } else {
                Issue.record("an exited engine answered")
            }
        }
        let script = FileManager.default.temporaryDirectory.appendingPathComponent("makiniri-one-line-\(getpid())")
        try "#!/bin/sh\nread line\n".write(to: script, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: script) }
        chmod(script.path, 0o755)
        let quitter = try #require(StripEngine(executable: script))
        if case .failure(let error) = quitter.send("focus-left") {
            #expect(error.description == "makiniri-strip exited")
        } else {
            Issue.record("an engine that exited answered")
        }
        var state = StripState()
        StripEngine.parse("frame 1 a 2 3 4", into: &state)
        StripEngine.parse("focus x", into: &state)
        #expect(state.frames.isEmpty && state.focus == nil)
    }

    /// Shortcuts in-process (a second registration is refused), then the
    /// preview binary, which must refuse to start without fixtures or an
    /// engine, run, and restore on interrupt.
    @Test func shortcutsAndThePreviewBinary() throws {
        var received: [StripAction] = []
        #expect(Hotkeys.register { received.append($0) } == [])
        #expect(Hotkeys.register { received.append($0) } == StripAction.allCases)
        for id in StripAction.allCases.map(\.rawValue) + [99] {
            sendHotkey(id)
        }
        #expect(received == StripAction.allCases)
        Hotkeys.unregister()
        #expect(Hotkeys.register { _ in } == [])
        Hotkeys.unregister()
        #expect(PreviewApp.warning(taken: []).isEmpty)
        let warning = "warning: shortcuts already taken: [Tiling.StripAction.quit]\n"
        #expect(PreviewApp.warning(taken: [.quit]) == warning)

        let preview = Binaries.path("makiniri-strip-preview")
        let strip = ["MAKINIRI_STRIP": Binaries.strip]
        Fixtures.stop(.a); Fixtures.stop(.b); Fixtures.stop(.c); Fixtures.stop(.d)
        #expect(Child.run(preview, [], env: strip).stderr.contains("start at least two fixture apps"))
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.stop($0.0); $0.1.waitUntilExit() } }
        #expect(Child.run(preview, []).stderr.contains("cannot start"))
        let exits = ["MAKINIRI_STRIP": "/usr/bin/true"]
        #expect(Child.run(preview, [], env: exits).stderr.contains("makiniri-strip exited"))

        let running = Process()
        running.executableURL = URL(fileURLWithPath: preview)
        running.environment = ProcessInfo.processInfo.environment.merging(strip) { $1 }
        let out = Pipe()
        running.standardOutput = out
        try running.run()
        var log = ""
        try wait("the preview is ready") {
            log += Child.text(out.fileHandleForReading.availableData)
            return log.contains("strip preview: 2 fixtures")
        }
        kill(running.processIdentifier, SIGINT)
        running.waitUntilExit()
        #expect(running.terminationStatus == 0)
    }

    private func sendHotkey(_ id: UInt32) {
        var event: EventRef?
        let pressed = UInt32(kEventHotKeyPressed)
        CreateEvent(nil, OSType(kEventClassKeyboard), pressed, 0, EventAttributes(kEventAttributeNone), &event)
        var hotkey = EventHotKeyID(signature: OSType(0x4D4B_5350), id: id)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                          MemoryLayout<EventHotKeyID>.size, &hotkey)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }
}
