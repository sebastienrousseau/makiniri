// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The config file, as niri's: read by the layout model, turned into
// settings, applied over the menu's choices, read again on a save, and
// reported line by line by `Makiniri --check-config`.

import AppKit
import Foundation
import Testing
@testable import MakiniriHost
@testable import Tiling

private let sample = """
    layout {
        gaps 20
        center-focused-column "always"
        preset-column-widths { proportion 0.25; proportion 0.75; }
        default-column-width { proportion 0.4; }
        preset-window-heights { proportion 0.5; proportion 1.0; }
        default-column-display "tabbed"
    }
    animations { slowdown 2.0; }
    input { focus-follows-mouse; workspace-auto-back-and-forth; }
    workspace "mail"
    window-rule {
        match app-id="com.apple.Safari"
        default-column-width { proportion 0.6; }
        open-floating true
        open-maximized true
        open-on-workspace "mail"
    }
    binds { Mod+H { focus-column-left; } }
    output "eDP-1" { scale 2; }

    """

/// A config file with `text`, in a folder of its own.
func configFile(_ text: String) throws -> URL {
    let url = Scratch.config()
    try text.write(to: url, atomically: true, encoding: .utf8)
    return url
}

private var strip: URL { URL(fileURLWithPath: Binaries.strip) }

@MainActor @Suite struct ConfigTests {
    @Test func aNiriStyleFileBecomesSettingsAndAReport() throws {
        let config = try #require(ConfigFile.read(try configFile(sample), strip: strip))
        #expect(config.error == nil)
        #expect(config.gaps == 20 && config.centring == .always && config.focusFollowsMouse == true)
        #expect(config.centreSingle == nil && config.warpPointer == nil, "unnamed: the menu's choice stands")
        #expect(config.presets == [0.25, 0.75] && config.defaultWidth == 0.4 && config.heights == [0.5, 1])
        #expect(config.tabbed == true && config.slowdown == 2 && config.glide == nil && config.backAndForth == true)
        #expect(config.workspaces == ["mail"])
        #expect(config.rules == ["com.apple.Safari": WindowRule(width: 0.6, floating: true, maximized: true,
                                                                workspace: "mail")])
        #expect(config.widths == ["com.apple.Safari": 0.6])
        #expect(config.binds == [Bind(chord: "Option+Command+H", command: "focus-left")])
        #expect(config.report.last == "20 ignored output: macOS sets each display's mode and scale")

        let chosen = Behaviour(centring: .onOverflow, centreSingle: true, warpPointer: true)
        let both = config.overlaid(on: chosen)
        #expect(both.centring == .always && both.centreSingle && both.focusFollowsMouse && both.warpPointer)
        let still = try #require(ConfigFile.read(try configFile("animations { off; slowdown 3; }"), strip: strip))
        #expect(both.slowdown == 2 && still.overlaid(on: chosen).slowdown == nil, "slowed, or off")
        #expect(ConfigFile().overlaid(on: both).slowdown == 2, "a file without animations: Settings' choice")
        #expect(both.gaps == 20 && both.presets == [0.25, 0.75] && both.defaultWidth == 0.4)
        #expect(ConfigFile().overlaid(on: both).gaps == 20, "a file without gaps: Settings' choice")
        #expect(ConfigFile().overlaid(on: Behaviour()).gaps == Behaviour.defaultGaps, "neither: niri's")
        let names = (["workspace-names"] + config.workspaces).joined(separator: " ")
        #expect(both.commands.suffix(5)
                == ["preset-widths 0.25 0.75", "preset-heights 0.5 1.0", "default-column-display tabbed",
                    "workspace-auto-back-and-forth on", names])
        #expect(Behaviour().commands.suffix(5)
                == ["preset-widths", "preset-heights", "default-column-display normal",
                    "workspace-auto-back-and-forth off", "workspace-names"],
                "none: niri's own")
    }

    @Test func aMissingFileIsNoneAndABrokenOneSaysWhere() throws {
        #expect(ConfigFile.read(Scratch.config(), strip: strip) == nil)
        let broken = try #require(ConfigFile.read(try configFile("layout {\n  gaps 4\n"), strip: strip))
        #expect(broken.error == "line 3: a `{` is never closed" && broken.gaps == nil)
        let noModel = ConfigFile.read(try configFile(sample), strip: URL(fileURLWithPath: "/nonexistent/strip"))
        #expect(noModel?.error == "the layout model did not start")
        #expect(ConfigFile.url(environment: ["MAKINIRI_CONFIG": "/c"]).path == "/c/config.kdl")
        #expect(ConfigFile.url(environment: [:]).path.hasSuffix("/.config/makiniri/config.kdl"))
    }

    @Test func theModelsLinesAreReadEvenWhenOdd() throws {
        // A model that names every switch, says a bare `set`, then one
        // that replies in bytes that are not UTF-8.
        let named = try fakeStrip("printf 'set always-center-single-column on\\nset warp-mouse-to-focus off\\nset\\n'")
        let config = try #require(ConfigFile.read(try configFile(sample), strip: named))
        #expect(config.centreSingle == true && config.warpPointer == false && config.error == nil)
        let garbled = try fakeStrip("printf '\\377\\n'")
        #expect(ConfigFile.read(try configFile(sample), strip: garbled) == ConfigFile())
        #expect(ConfigFile.layered(["a": 0.5, "b": 0.5], ["a": 0.25], ["b": 1]) == ["a": 0.25, "b": 1])
    }

    private func fakeStrip(_ body: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("makiniri-strip-\(UUID().uuidString)")
        try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    @Test func aSaveIsReadAgainAndOnlyAChangeIsTold() throws {
        let url = Scratch.config()
        var told: [ConfigFile?] = []
        let watch = ConfigWatch(url: url, strip: strip, every: 3600) { told.append($0) }
        defer { watch.stop() }
        #expect(told == [nil] && watch.file == nil, "no file yet: told so at once")
        watch.check()
        #expect(told.count == 1, "nothing changed")
        try "layout { gaps 8; }".write(to: url, atomically: true, encoding: .utf8)
        watch.check()
        #expect(told.last??.gaps == 8 && watch.file?.gaps == 8)
        try "layout { gaps 24; }".write(to: url, atomically: false, encoding: .utf8) // in place
        watch.check()
        #expect(told.last??.gaps == 24)
        try FileManager.default.removeItem(at: url)
        watch.check()
        #expect(told.count == 4 && told.last.map { $0 == nil } == true, "removed: back to the menu's choices")
        #expect(ConfigWatch.stamp(url) == nil)
    }

    @Test func checkConfigReportsLineByLineAndChangesNothing() throws {
        let environment = ["MAKINIRI_STRIP": Binaries.strip]
        let good = try configFile(sample)
        #expect(TileApp.checkConfig(good.path, environment: environment, executable: "/x") == (0, ""))
        let broken = try configFile("binds {")
        let refused = TileApp.checkConfig(broken.path, environment: environment, executable: "/x")
        #expect(refused.status == 1 && refused.message.hasSuffix(": line 1: a `{` is never closed"))
        let missing = TileApp.checkConfig(nil, environment: environment.merging(["MAKINIRI_CONFIG": "/no"]) { $1 },
                                          executable: "/x")
        #expect(missing == (1, "no config file at /no/config.kdl"))
        let viaRun = TileApp.run(arguments: ["Makiniri", "--check-config", good.path], environment: environment,
                                 executable: "/x")
        #expect(viaRun.status == 0)
    }

    @Test func theMenuFollowsTheFileAndKeepsTheLastGoodOne() throws {
        let defaults = try #require(UserDefaults(suiteName: "makiniri-config-\(UUID().uuidString)"))
        defaults.set(true, forKey: "welcomed")
        let url = Scratch.config()
        let host = HostDelegate(trust: { false }, strip: strip, options: TileOptions(pids: [0], state: Scratch.state()),
                                defaults: defaults, config: url)
        host.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { host.config?.stop() }
        #expect(host.configItem.isHidden && host.tiling.behaviour.gaps == Behaviour.defaultGaps)
        try sample.write(to: url, atomically: true, encoding: .utf8)
        host.config?.check()
        #expect(host.tiling.behaviour.centring == .always && host.tiling.behaviour.gaps == 20)
        #expect(host.tiling.appWidths["com.apple.Safari"] == 0.6)
        #expect(host.layoutOptions.scrolling.indexOfSelectedItem == 1, "Settings show what the file chose")
        try "layout { gaps".write(to: url, atomically: true, encoding: .utf8)
        host.config?.check()
        #expect(!host.configItem.isHidden && host.configItem.title.hasPrefix("Config File: line 1:"))
        #expect(host.tiling.behaviour.gaps == 20, "a broken file changes nothing")
        try FileManager.default.removeItem(at: url)
        host.config?.check()
        #expect(host.configItem.isHidden && host.tiling.behaviour.centring == .never)
        #expect(host.tiling.appWidths["com.apple.Safari"] == nil)
    }
}

extension WindowTests {
    /// niri's window rules: a new window opens maximised on its named
    /// workspace, a rule naming no workspace is left out, an app without
    /// a bundle ID is never ruled, and an app made to float leaves the
    /// strip and stays out of it.
    @Test func windowRulesPlaceANewWindowOrFloatIt() throws {
        let pid = try Fixtures.launchBundled(.a) // its own bundle ID, as a rule names one
        defer { Fixtures.stop(.a) }
        let plain = try Fixtures.launch(.c) // none: RealWindows names it "-"
        defer { Fixtures.finish(.c, plain) }
        let nameless = try #require(Fixtures.request("pid", .c).flatMap { pid_t($0) })
        var pids: [pid_t] = []
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: pids, within: .infinite) },
                          animate: false, budget: 1)
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        defer { _ = tiler.restoreAll() }
        let session = TileSession(tiler: tiler) { _ in }
        let app = RealWindows.app(of: pid)
        var behaviour = Behaviour()
        behaviour.workspaces = ["mail"]
        behaviour.rules = [app: WindowRule(maximized: true, workspace: "mail"),
                           "-": WindowRule(maximized: true), "com.example.none": WindowRule(workspace: "nowhere")]
        #expect(behaviour.opening == [app: ["toggle-full-width", "move-to-workspace mail"], "-": ["toggle-full-width"]])
        session.adopt(behaviour)

        pids = [nameless]
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        let other = try #require(tiler.tiled.keys.first)
        #expect((tiler.placed[other]?.width ?? 0) < screen.width / 2 + 2, "no rule for an app without a bundle ID")
        pids = [nameless, pid]
        #expect(throws: Never.self) { try tiler.refresh().get() }
        try drain(tiler)
        let id = try #require(tiler.tiled.keys.max())
        #expect(tiler.layout.workspace?.name == "mail")
        #expect(abs((tiler.placed[id]?.width ?? 0) - (screen.width - 24)) < 2, "maximised")

        behaviour.rules[app]?.floating = true
        session.adopt(behaviour)
        #expect(tiler.tiled[id] == nil && tiler.placed[id] == nil, "floated out of the strip")
        #expect(throws: Never.self) { try tiler.refresh().get() }
        #expect(Set(tiler.tiled.keys) == [other], "and not tiled again")
    }

    @Test func theFilesGapsWidthsAndPresetsApplyWhileTiling() throws {
        let fixture = try Fixtures.launch(.a)
        defer { Fixtures.finish(.a, fixture) }
        let pid = try #require(Fixtures.request("pid", .a).flatMap { pid_t($0) })
        try wait("the window listed") { !AXWindows.windows(of: pid).isEmpty }
        let screen = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        let engine = try #require(StripEngine(executable: URL(fileURLWithPath: Binaries.strip)))
        let tiler = Tiler(engine: engine, discover: { RealWindows.candidates(pids: [pid], within: .infinite) },
                          animate: false, budget: 1)
        tiler.defaultShare = 0.4 // `default-column-width`, for an app with no rule
        #expect(throws: Never.self) { try tiler.start(viewport: screen).get() }
        defer { _ = tiler.restoreAll() }
        try drain(tiler)
        let id = try #require(tiler.tiled.keys.first)
        let width = { (share: Double, gap: Double) in share * (screen.width - gap) - gap }
        #expect(abs((tiler.placed[id]?.width ?? 0) - width(0.4, 12)) < 2, "\(String(describing: tiler.placed[id]))")

        let session = TileSession(tiler: tiler) { _ in }
        var behaviour = Behaviour()
        behaviour.gaps = 30
        behaviour.presets = [0.25, 0.75]
        session.adopt(behaviour)
        try drain(tiler)
        let wider = try #require(tiler.placed[id])
        #expect(abs(wider.minX - (screen.minX + 30)) < 2 && abs(wider.minY - (screen.minY + 30)) < 2,
                "the new gap at the edge: \(wider)")
        #expect(throws: Never.self) { try tiler.perform("cycle-width").get() }
        #expect(abs((tiler.placed[id]?.width ?? 0) - width(0.75, 30)) < 2, "the file's next preset")
        session.adopt(behaviour) // the same gaps: nothing laid out again
        #expect(tiler.gap == 30)

        // Named workspaces: kept empty at the top, reached and listed by name.
        behaviour.workspaces = ["mail"]
        behaviour.binds = [Bind(chord: "Control+Option+Shift+Command+F12", command: "workspace mail")]
        session.adopt(behaviour) // the shortcuts are not registered here: nothing is taken
        defer { Hotkeys.bind([]) { _ in } }
        Hotkeys.onBind?("workspace mail") // as the bind's chord runs it
        #expect(session.answer("workspaces") == ["workspace 1 2 mail"])
        #expect(tiler.layout.workspaceWords == "mail (1 of 2)")
        #expect(session.answer("action workspace 2") == ["ok"])
        #expect(session.answer("workspaces") == ["workspace 2 2"], "the empty one at the end counted only when shown")
        #expect(tiler.layout.workspaceWords == "Workspace 2 of 2")
    }
}
