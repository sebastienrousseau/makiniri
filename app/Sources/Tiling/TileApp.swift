// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Makiniri's command line: tile from a terminal, list what would be
// tiled, or rescue windows. With no option, the binary runs the menu-bar
// app instead (MakiniriHost).

import AppKit
import MakiniriPlatform

@MainActor
public enum TileApp {
    static let usage = """
        usage: Makiniri [--tile | --list | --rescue | --report] [--pid PID]... [--exclude BUNDLE-ID]...
               Makiniri msg REQUEST (`Makiniri msg` lists the requests)
               Makiniri --check-config [FILE]
                        how Makiniri reads a config file, its own
                        (~/.config/makiniri/config.kdl) or niri's,
                        line by line; changes nothing
          (none)        run the menu-bar app
          --tile        tile from this terminal; Option-Command-Q or
                        Control-C puts every window back
          --list        print the windows it would tile, and change nothing
          --rescue      bring back every window more than half off screen
          --report      print the capability report
          --pid PID     only this process's windows (repeatable)
          --exclude ID  never tile this app (repeatable)
          --record FILE write each command sent to the layout model to FILE,
                        a trace that `makiniri-strip --replay FILE` replays
                        (window numbers and sizes, never titles)
          --latency     with --tile: at the end, print how long each app
                        took to answer frame writes and moves, and how
                        long its moved windows took to show at their
                        frames (by bundle ID)

        """

    private static var keepAlive: [AnyObject] = []

    /// Run a command-line mode. Returns when it ends without tiling
    /// (listing, rescue, help, errors); once tiling, it ends the process
    /// itself.
    public static func run(arguments: [String], environment: [String: String], executable: String)
        -> (status: Int32, message: String) {
        setvbuf(stdout, nil, _IOLBF, 0) // line-buffered, so the log is live when piped
        if arguments.dropFirst().first == "--check-config" {
            return checkConfig(arguments.dropFirst(2).first, environment: environment, executable: executable)
        }
        if arguments.dropFirst().first == "msg" {
            let path = Control.path(state: TileOptions.defaultState, environment: environment)
            return (ControlClient.send(Array(arguments.dropFirst(2)), to: path) { print($0) }, "")
        }
        switch parse(arguments.dropFirst()) {
        case .failure(let refusal): return (2, "\(refusal)\n\(usage)")
        case .success(let options): return run(options, strip: enginePath(environment, executable))
        }
    }

    static func parse(_ arguments: ArraySlice<String>, into options: TileOptions = TileOptions())
        -> Result<TileOptions, Refusal> {
        guard let flag = arguments.first else { return .success(options) }
        var next = options
        if let mode = modes[flag] {
            next.mode = mode
            return parse(arguments.dropFirst(), into: next)
        }
        if flag == "--latency" {
            next.latency = true
            return parse(arguments.dropFirst(), into: next)
        }
        let value = arguments.dropFirst().first
        switch flag {
        case "--pid":
            guard let pid = value.flatMap({ pid_t($0) }) else {
                return .failure(Refusal(description: "--pid needs a process ID"))
            }
            next.pids.append(pid)
        case "--exclude":
            guard let id = value else { return .failure(Refusal(description: "--exclude needs a bundle ID")) }
            next.exclude.append(id)
        case "--record":
            guard let path = value else { return .failure(Refusal(description: "--record needs a file")) }
            next.record = URL(fileURLWithPath: path)
        default: return .failure(Refusal(description: "unknown option \(flag)"))
        }
        return parse(arguments.dropFirst(2), into: next)
    }

    /// `--check-config [FILE]`: the report, or the error; 1 when the file
    /// is missing or is not KDL.
    static func checkConfig(_ path: String?, environment: [String: String], executable: String)
        -> (status: Int32, message: String) {
        let url = path.map { URL(fileURLWithPath: $0) } ?? ConfigFile.url(environment: environment)
        guard let config = ConfigFile.read(url, strip: enginePath(environment, executable)) else {
            return (1, "no config file at \(url.path)")
        }
        if let error = config.error { return (1, "\(url.path): \(error)") }
        print(config.report.joined(separator: "\n"))
        return (0, "")
    }

    static let modes: [String: TileOptions.Mode] = ["--tile": .tile, "--list": .list, "--rescue": .rescue,
                                                    "--help": .help, "-h": .help]

    static func run(_ options: TileOptions, strip: URL) -> (status: Int32, message: String) {
        switch options.mode {
        case .help:
            print(usage, terminator: "")
        case .list:
            print(listing(RealWindows.candidates(pids: targets(options), within: Screens.area)), terminator: "")
        case .rescue:
            let outcome = rescue(options)
            print((["Makiniri: brought back \(outcome.restored) window(s)"] + outcome.lines).joined(separator: "\n"))
        case .tile:
            let shown = options.latency ? OnScreen() : nil
            let controller = TilingController(strip: strip, options: options) { _ in
                if let shown {
                    let name: (pid_t) -> String = RealWindows.app(of:)
                    let times = [("writes", AXWindows.timings), ("moves", AXWindows.moveTimings),
                                 ("shown", shown.samples)]
                        .flatMap { Latency.report($0.1, kind: $0.0, name: name) }
                    (times + shown.supersededLines(name: name)).forEach { print("Makiniri: \($0)") }
                }
                NSApp.terminate(nil)
            }
            controller.onScreen = shown
            let config = ConfigFile.read(ConfigFile.url(), strip: strip)
            controller.appWidths = ConfigFile.layered(AppWidths.read(), config?.widths ?? [:])
            controller.behaviour = config?.overlaid(on: Behaviour()) ?? Behaviour()
            if let refusal = controller.start(trusted: AXIsProcessTrusted()) { return (2, refusal) }
            serve(controller)
        }
        return (0, "")
    }

    /// Everything that can fail before the first window moves. The lock
    /// comes first, then what a Makiniri that ended without restoring
    /// left moved goes back, and only then does tiling begin.
    static func prepare(_ options: TileOptions, areas: [DisplayArea], strip: URL, trusted: Bool,
                        floating: Set<String> = [], widths: [String: Double] = [:],
                        ended: @escaping (Stopped) -> Void) -> Result<TileSession, Refusal> {
        access(trusted: trusted)
            .flatMap { claim(options.state) }
            .flatMap { claim in
                let recovered = recover(from: claim.store)
                recovered.lines.forEach { print($0) }
                let tiler = tiler(options, areas: areas, strip: strip, rules: (floating, widths), claim: claim)
                if case .failure = tiler { claim.finish() }
                return tiler.map { tiler in
                    let session = TileSession(tiler: tiler, ended: ended)
                    session.recovered = recovered
                    return session
                }
            }
    }

    /// The tiling lock, or why another Makiniri has it.
    static func claim(_ state: URL) -> Result<JournalClaim, Refusal> {
        JournalClaim.take(JournalStore(directory: state)).map(Result.success)
            ?? .failure(Refusal(description: "Another Makiniri is tiling; stop it first"))
    }

    private static func tiler(_ options: TileOptions, areas: [DisplayArea], strip: URL,
                              rules: (floating: Set<String>, widths: [String: Double]),
                              claim: JournalClaim) -> Result<Tiler, Refusal> {
        let record = options.record.map { ["--record", $0.path] } ?? []
        guard let engine = StripEngine(executable: strip, arguments: record) else {
            return .failure(Refusal(description: "cannot start \(strip.path)"))
        }
        let tiler = Tiler(engine: engine, discover: discovery(options), animate: true, journal: claim)
        _ = tiler.floatApps(rules.floating) // nothing tiled yet: only remembered
        tiler.widths = rules.widths
        return tiler.start(keyed: areas)
            .map { tiler }
            .mapError { Refusal(description: $0.description) }
    }

    /// Put back the windows the journal names where they were, when each
    /// is certain; bring the rest on screen (P1.14). The journal is used
    /// once: a second recovery moves nothing.
    static func recover(from store: JournalStore) -> Recovery.Outcome {
        switch store.read() {
        case .none:
            return Recovery.Outcome()
        case .unreadable(let reason):
            store.putAside()
            return Recovery.Outcome(lost: [Recovery.Lost(app: "-", reason: reason)])
        case .journal(let journal):
            let windows = RealWindows.candidates(pids: Array(Set(journal.windows.map(\.pid))), within: .infinite)
            let seen = windows.map {
                Recovery.Seen(pid: $0.pid, started: $0.started, app: RealWindows.app(of: $0.pid), frame: $0.frame)
            }
            let plan = Recovery.plan(journal.windows, among: seen)
            plan.moves.forEach { AXWindows.place(windows[$0.window].element, at: $0.target) }
            store.clear()
            let moved = Set(plan.moves.map(\.window))
            let rest = windows.indices.filter { !moved.contains($0) }.map { windows[$0] }
            let rescued = Rescue.run(rest, screens: Screens.all, into: Screens.area)
            let choices = plan.choices.map { choice in
                RecoveryChoice(app: choice.app, original: choice.original,
                                 windows: choice.windows.map { windows[$0].element })
            }
            return Recovery.Outcome(restored: plan.moves.count + rescued, lost: plan.lost, choices: choices)
        }
    }
    static func access(trusted: Bool) -> Result<Void, Refusal> {
        trusted ? .success(()) : .failure(Refusal(description: """
            Makiniri needs permission to control windows: allow the app that runs it in
            \(PrivacyPane.path()), then try again.
            """))
    }

    /// Rescue Windows: what the journal names goes back where it was,
    /// then every window more than half off screen comes on. A journal a
    /// running Makiniri holds is left to it.
    static func rescue(_ options: TileOptions) -> Recovery.Outcome {
        var outcome = Recovery.Outcome()
        if let claim = JournalClaim.take(JournalStore(directory: options.state)) {
            outcome = recover(from: claim.store)
            claim.release()
        }
        outcome.restored += Rescue.run(RealWindows.candidates(pids: targets(options), within: .infinite),
                                       screens: Screens.all, into: Screens.area)
        return outcome
    }

    /// The windows to tile, wherever they are, read afresh each time.
    static func discovery(_ options: TileOptions) -> () -> [Candidate] {
        { RealWindows.candidates(pids: targets(options), within: .infinite) }
    }

    /// The processes to look at: those named, or every regular app; in a
    /// trial, only the chosen apps among them.
    static func targets(_ options: TileOptions) -> [pid_t] {
        let apps = RealWindows.runningApps()
        let pids = options.pids.isEmpty ? RealWindows.pids(of: apps, excluding: options.exclude) : options.pids
        return RealWindows.keep(pids, of: apps, only: options.only)
    }

    /// One line per window: process, app and frame. Never a title.
    static func listing(_ windows: [Candidate]) -> String {
        windows.map { window in
            let app = RealWindows.app(of: window.pid)
            let numbers = [window.frame.minX, window.frame.minY, window.frame.width, window.frame.height]
            return "\(window.pid) \(app) \(numbers.map { String(Int($0)) }.joined(separator: " "))\n"
        }.joined()
    }

    /// The model's executable: `MAKINIRI_STRIP`, or beside this binary (in
    /// the app bundle, `Contents/MacOS/makiniri-strip`).
    public static func enginePath(_ environment: [String: String], _ executable: String) -> URL {
        environment["MAKINIRI_STRIP"].map(URL.init(fileURLWithPath:))
            ?? URL(fileURLWithPath: executable).deletingLastPathComponent().appendingPathComponent("makiniri-strip")
    }

    private static func serve(_ controller: TilingController) {
        NSApplication.shared.setActivationPolicy(.accessory)
        print(controller.warning, terminator: "")
        keepAlive = [SIGINT, SIGTERM].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { controller.stop() } }
            source.resume()
            return source
        }
        let keys = "Option-Command-Left/Right focus, +Shift move, -Up width, -Q stop."
        print("Makiniri: tiling \(controller.windowCount) windows. \(keys)")
        NSApplication.shared.run()
    }
}
