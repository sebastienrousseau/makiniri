// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Tiling: the Makiniri binary's tiling modes and the controller its menu
// uses. Decisions are tested on plain values; the window
// tests drive the real tiler with `--pid` and the in-process equivalent,
// so they move fixture windows only.

import AppKit
import FixtureKit
@testable import Tiling
import Testing

@MainActor struct TilingDecisionTests {
    @Test func onlyStandardMovableResizableWindowsAreTiled() {
        let standard = WindowTraits(role: "AXWindow", subrole: "AXStandardWindow", minimized: false,
                                    fullScreen: false, movable: true, resizable: true)
        #expect(standard.tileable)
        var each = [standard, standard, standard, standard, standard, standard]
        each[0].role = "AXSheet"
        each[1].subrole = "AXDialog"
        each[2].minimized = true
        each[3].fullScreen = true
        each[4].movable = false
        each[5].resizable = false
        #expect(each.allSatisfy { !$0.tileable })
    }

    @Test func regularAppsAreTargetedExceptExcludedAndThisProcess() {
        let apps = [
            RunningApp(pid: 10, bundleID: "com.example.editor", regular: true),
            RunningApp(pid: 11, bundleID: nil, regular: true),
            RunningApp(pid: 12, bundleID: "com.example.agent", regular: false),
            RunningApp(pid: 13, bundleID: "com.example.skip", regular: true),
            RunningApp(pid: getpid(), bundleID: "com.example.self", regular: true),
        ]
        #expect(RealWindows.pids(of: apps, excluding: ["com.example.skip"]) == [10, 11])
    }

    @Test func rescueMeasuresWhatIsOnScreenAndCentresTheLost() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        #expect(Rescue.visibleFraction(of: .zero, on: [screen]) == 0)
        #expect(Rescue.visibleFraction(of: CGRect(x: 900, y: 0, width: 200, height: 100), on: [screen]) == 0.5)
        #expect(Rescue.visibleFraction(of: CGRect(x: 2000, y: 0, width: 10, height: 10), on: [screen]) == 0)
        #expect(Rescue.visibleFraction(of: CGRect(x: 0, y: 0, width: 10, height: 10), on: [screen, screen]) == 1)
        let big = Rescue.rescued(CGRect(x: -5000, y: 0, width: 3000, height: 300), into: screen)
        #expect(big == CGRect(x: 0, y: 250, width: 1000, height: 300))
    }

    @Test func optionsParseAndRefuseWithAReason() throws {
        func parse(_ words: [String]) -> Result<TileOptions, Refusal> { TileApp.parse(ArraySlice(words)) }
        #expect(try parse([]).get() == TileOptions())
        let full = try parse(["--list", "--pid", "7", "--exclude", "com.example.a", "--pid", "8"]).get()
        #expect(full == TileOptions(mode: .list, pids: [7, 8], exclude: ["com.example.a"]))
        #expect(try parse(["--rescue"]).get().mode == .rescue)
        #expect(try parse(["--list", "--tile"]).get().mode == .tile)
        #expect(try parse(["-h"]).get().mode == .help)
        #expect(try parse(["--help"]).get().mode == .help)
        #expect(try parse(["--record", "/tmp/t"]).get().record?.path == "/tmp/t")
        #expect(try parse(["--tile", "--latency"]).get().latency && !(try parse(["--tile"]).get().latency))
        for (words, reason) in [(["--pid"], "--pid needs a process ID"), (["--pid", "x"], "--pid needs a process ID"),
                                (["--exclude"], "--exclude needs a bundle ID"), (["--fly"], "unknown option --fly"),
                                (["--record"], "--record needs a file")] {
            #expect(throws: Refusal(description: reason)) { try parse(words).get() }
        }
        #expect(throws: Refusal.self) { try TileApp.access(trusted: false).get() }
        #expect(throws: Never.self) { try TileApp.access(trusted: true).get() }
        #expect(TileApp.targets(TileOptions(pids: [5])) == [5])
    }

    @Test func helpersReadOnlyWhatTheyExpect() {
        #expect(TileApp.enginePath(["MAKINIRI_STRIP": "/x/strip"], "/bin/Makiniri").path == "/x/strip")
        #expect(TileApp.enginePath([:], "/opt/makiniri/Makiniri").path == "/opt/makiniri/makiniri-strip")
        #expect(TileApp.listing([]).isEmpty)
        #expect(AXWindows.element(nil) == nil)
        #expect(AXWindows.element("text" as CFString) == nil)
        #expect(AXWindows.value(nil) == nil)
        #expect(AXWindows.value("text" as CFString) == nil)
        #expect(StripAction.allCases.filter { $0.command == nil }
                == [.quit, .keys, .float, .overview, .floatFocus, .scratchpad])
    }

    @Test func everyActionHasItsOwnRowAndChord() {
        #expect(StripAction.rows == StripAction.allCases.count)
        let chords = StripAction.allCases.map { "\($0.defaultChord.key) \($0.defaultChord.modifiers)" }
        #expect(Set(chords).count == chords.count)
        // Spot checks that the rows are in declaration order.
        #expect(StripAction.quit.keys == "⌥⌘Q" && StripAction.float.keys == "⌥⌘↩")
        #expect(StripAction.focusUp.keys == "⌥⌘↑" && StripAction.moveRight.keys == "⌃⌥⌘→")
        #expect(StripAction.workspaceDown.keys == "⌥⌘⇟" && StripAction.toWorkspaceUp.keys == "⌃⌥⌘⇞")
        #expect(StripAction.toDisplayRight.keys == "⌃⌥⇧⌘→" && StripAction.displayLeft.command == "focus-display-left")
        #expect(StripAction.stackRight.command == "consume-or-expel-right" && StripAction.whole.command == "share 1")
        #expect(StripAction.focusDown.summary == "Focus the window below in the column")
        // niri's own actions, on Option-Command.
        #expect(StripAction.centerColumn.keys == "⌥⌘C" && StripAction.centerColumn.command == "center-column")
        #expect(StripAction.focusLast.keys == "⌥⌘↘" && StripAction.moveFirst.keys == "⌃⌥⌘↖")
        #expect(StripAction.narrower.command == "width-by -0.1" && StripAction.wider.keys == "⌥⌘=")
        #expect(StripAction.workspace3.keys == "⌥⌘3" && StripAction.workspace3.command == "workspace 3")
        #expect(StripAction.toWorkspace9.keys == "⌃⌥⌘9" && StripAction.toWorkspace9.command == "move-to-workspace 9")
        #expect(StripAction.toWorkspace9.summary == "Move the column to workspace 9")
        #expect(StripAction.tabbed.keys == "⌥⌘\\" && StripAction.tabbed.command == "toggle-tabbed")
        #expect(StripAction.cycleHeight.keys == "⌃⌥⇧⌘R" && StripAction.resetHeights.command == "reset-heights")
        #expect(StripAction.overview.keys == "⌥⌘O")
    }
}

extension WindowTests {
    private func frames(_ names: [FixtureName]) -> [String?] {
        names.map { Fixtures.request("frame", $0) }
    }

    private func pid(_ name: FixtureName) throws -> pid_t {
        try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
    }

    @Test func theTilerTilesFollowsFocusAndRestores() throws {
        let fixtures = try [FixtureName.a, .b, .c].map { ($0, try Fixtures.launch($0)) }
        defer { (fixtures.map(\.0) + [.d]).forEach(Fixtures.stop) }
        let before = frames([.a, .b])
        var pids = try [pid(.a), pid(.b), pid(.c)]
        var focused: AXUIElement?
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          focused: { focused })
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        #expect(tiler.tiled.count == 3 && tiler.focus == 2)
        #expect(frames([.a, .b]) != before)
        #expect(throws: Never.self) { try tiler.perform("focus-left").get() }
        try drain(tiler)
        #expect(tiler.focus == 1)
        #expect(throws: Never.self) { try tiler.refresh().get() }

        focused = tiler.tiled[0]?.element
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.focus == 0)

        let third = try #require(tiler.tiled[2]?.element)
        AXUIElementSetAttributeValue(third, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        try wait("C is minimised", seconds: 5) { !RealWindows.traits(of: third).tileable }
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(tiler.tiled.count == 2)

        _ = try Fixtures.launch(.d)
        pids.append(try pid(.d))
        try wait("D is tiled", seconds: 5) { (try? tiler.refresh().get()) != nil && tiler.tiled.count == 3 }
        #expect(tiler.restoreAll() == 3)
        #expect(frames([.a, .b]) == before)
    }

    @Test func aTilerOnAnotherAreaTakesNothingAndASessionQuitsOnFailure() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.finish(.a, fixture) }
        let pids = [try pid(.a)]
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let elsewhere = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) })
        let far = CGRect(x: 50_000, y: 0, width: 800, height: 600)
        #expect(throws: Never.self) { try elsewhere.start(viewport: far).get() }
        #expect(elsewhere.tiled.isEmpty && elsewhere.restoreAll() == 0)
        #expect(RealWindows.candidates(pids: pids, within: CGRect(x: 50_000, y: 0, width: 9, height: 9)).isEmpty)

        let once = try script("read line\necho 'focus -'\necho end\n")
        let dying = try #require(StripEngine(executable: once))
        var windows: [Candidate] = []
        let tiler = Tiler(engine: dying, discover: { windows }, focused: { nil })
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        #expect(throws: Never.self) { try tiler.start(viewport: area).get() }
        try drain(tiler)
        windows = RealWindows.candidates(pids: pids, within: .infinite)
        var ends: [Stopped] = []
        let session = TileSession(tiler: tiler, ended: { ends.append($0) })
        session.handle(.focusLeft)
        session.handle(.keys)
        session.handle(.floatFocus) // nothing floats: nothing to switch to
        session.tick()
        #expect(ends.map(\.reason) == ["makiniri-strip exited"], "an error says why")
        #expect(session.answer("windows").isEmpty, "a model that has exited lists nothing")
        session.handle(.quit)
        #expect(ends.count == 2 && ends[1].reason == nil, "the person's stop needs no reason")
        #expect(throws: StripError.self) { try Tiler(engine: dying, discover: { [] }).start(viewport: area).get() }
    }

    @Test func rescueBringsBackAWindowLeftOffScreen() throws {
        let fixture = try Fixtures.launch(.b)
        defer { Fixtures.finish(.b, fixture) }
        let pids = [try pid(.b)]
        let window = try #require(RealWindows.candidates(pids: pids, within: .infinite).first)
        AXWindows.place(window.element, at: CGRect(x: -3000, y: 200, width: 400, height: 292))
        let primary = NSScreen.screens.first?.frame
        let screens = NSScreen.screens.map { viewport(visible: $0.frame, primary: primary) }
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: primary)
        let lost = RealWindows.candidates(pids: pids, within: .infinite)
        #expect(Rescue.run(lost, screens: screens, into: area) == 1)
        let back = try #require(AXWindows.frame(of: window.element))
        #expect(Rescue.visibleFraction(of: back, on: screens) == 1)
        #expect(TileApp.listing(lost).hasPrefix("\(pids[0]) - "))
    }

    @Test func theControllerStartsStopsAndRescues() throws {
        let fixture = try Fixtures.launch(.c)
        defer { Fixtures.finish(.c, fixture) }
        var stops: [Int] = []
        let only = TileOptions(pids: [try pid(.c)], state: Scratch.state())
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: only) {
            stops.append($0.restored)
        }
        #expect(!controller.isTiling && controller.windowCount == 0)
        #expect(controller.start(trusted: false)?.hasPrefix("Makiniri needs permission to control windows") == true)
        #expect(controller.start(trusted: true) == nil)
        #expect(controller.isTiling && controller.windowCount == 1)
        RunLoop.main.run(until: Date().addingTimeInterval(TilingController.backstop + 0.2)) // one poll
        controller.stop()
        controller.stop()
        #expect(!controller.isTiling && stops == [1])
        #expect(controller.rescue() == 0)
    }

    @Test func theBinaryListsRescuesTilesAndRestores() throws {
        let tile = Binaries.path("Makiniri")
        let strip = ["MAKINIRI_STRIP": Binaries.strip]
        #expect(Child.run(tile, ["--help"]).stdout.hasPrefix("usage: Makiniri"))
        #expect(Child.run(tile, ["--fly"]).status == 2)
        #expect(Child.run(tile, ["--list", "--exclude", "com.example.none"]).status == 0)
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let only = try ["--pid", String(pid(.a)), "--pid", String(pid(.b))]
        #expect(Child.run(tile, ["--list"] + only).stdout.split(separator: "\n").count == 2)
        #expect(Child.run(tile, ["--rescue"] + only).stdout == "Makiniri: brought back 0 window(s)\n")
        let missing = ["MAKINIRI_STRIP": "/nonexistent/makiniri-strip"]
        #expect(Child.run(tile, only, env: missing).stderr.contains("cannot start"))
        let exits = ["MAKINIRI_STRIP": "/usr/bin/true"]
        #expect(Child.run(tile, only, env: exits).stderr.contains("makiniri-strip exited"))

        let before = frames([.a, .b])
        let running = Process()
        running.executableURL = URL(fileURLWithPath: tile)
        let folder = Scratch.state()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let trace = folder.appendingPathComponent("session.trace")
        running.arguments = ["--tile", "--latency", "--record", trace.path] + only
        running.environment = Scratch.environment.merging(strip) { $1 }
        let out = Pipe()
        running.standardOutput = out
        try running.run()
        var log = ""
        try wait("the tiler is ready") {
            log += Child.text(out.fileHandleForReading.availableData)
            return log.contains("Makiniri: tiling 2 windows")
        }
        #expect(frames([.a, .b]) != before)
        usleep(700_000) // let it run a moment
        kill(running.processIdentifier, SIGINT)
        #expect(running.end(), "running exits")
        log += Child.text(out.fileHandleForReading.readDataToEndOfFile())
        #expect(running.terminationStatus == 0 && log.contains("Makiniri: restored 2 windows"))
        // --latency: one line for the fixtures' writes, timed (P0.2).
        #expect(log.contains(" writes attempts ") && log.contains(" success ") && log.contains(" p95 "), "\(log)")
        #expect(frames([.a, .b]) == before)
        // The session's trace replays, and names no window (F33).
        let recorded = try String(contentsOf: trace, encoding: .utf8)
        #expect(recorded.hasPrefix("# makiniri trace 1\ndisplays ") && recorded.contains("\nopen 1 0\n"))
        #expect(!recorded.contains("Fixture"))
        #expect(Child.run(Binaries.strip, ["--replay", trace.path]).stdout.contains("focus "))
    }

    /// A stand-in model: a shell script that answers as told, then exits.
    private func script(_ body: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("makiniri-strip-\(UUID().uuidString)")
        try "#!/bin/sh\n\(body)".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }
}
