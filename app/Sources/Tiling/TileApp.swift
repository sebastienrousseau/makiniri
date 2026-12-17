// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// `makiniri-tile`, the 0.0.1 alpha (D17): the scrolling strip over real
// windows on the main display, polled twice a second. Quitting, Control-C
// and a model failure all put every window back where it was found.

import AppKit

/// Why the tiler did not start, worded for the person running it.
struct Refusal: Error, Equatable, CustomStringConvertible {
    let description: String
}

struct TileOptions: Equatable {
    enum Mode { case tile, list, rescue, help }
    var mode = Mode.tile
    var pids: [pid_t] = []
    var exclude: [String] = []
}

/// A running tiler: shortcuts, the poll and the signals all end here.
@MainActor
final class TileSession {
    let tiler: Tiler
    private let terminate: () -> Void

    init(tiler: Tiler, terminate: @escaping () -> Void = { NSApp.terminate(nil) }) {
        self.tiler = tiler
        self.terminate = terminate
    }

    /// A shortcut's action; a model refusal leaves the windows as they are.
    func handle(_ action: StripAction) {
        guard let command = action.command else { return quit() }
        _ = tiler.perform(command)
    }

    /// One poll. A model that has gone cannot place windows any more, so
    /// every window goes back and the tiler stops.
    func tick() {
        if case .failure(let error) = tiler.refresh() {
            print("makiniri-tile: \(error.description); putting windows back")
            quit()
        }
    }

    func quit() {
        print("restored \(tiler.restoreAll()) windows")
        terminate()
    }
}

@MainActor
public enum TileApp {
    static let usage = """
        usage: makiniri-tile [--list | --rescue] [--pid PID]... [--exclude BUNDLE-ID]...
          (none)        tile every standard window on the main display;
                        Control-Option-Q or Control-C puts them all back
          --list        print the windows it would tile, and change nothing
          --rescue      bring back every window more than half off screen
          --pid PID     only this process's windows (repeatable)
          --exclude ID  never tile this app (repeatable)

        """

    private static var keepAlive: [AnyObject] = []

    /// Run `makiniri-tile`. Returns when it ends without running the app
    /// (listing, rescue, help, errors); once tiling, it ends the process
    /// itself.
    public static func run(arguments: [String], environment: [String: String], executable: String)
        -> (status: Int32, message: String) {
        setvbuf(stdout, nil, _IOLBF, 0) // line-buffered, so the log is live when piped
        switch parse(arguments.dropFirst()) {
        case .failure(let refusal): return (2, "\(refusal)\n\(usage)")
        case .success(let options): return run(options, strip: enginePath(environment, executable))
        }
    }

    static func parse(_ arguments: ArraySlice<String>, into options: TileOptions = TileOptions())
        -> Result<TileOptions, Refusal> {
        guard let flag = arguments.first else { return .success(options) }
        var next = options
        let value = arguments.dropFirst().first
        switch flag {
        case "--list": next.mode = .list
        case "--rescue": next.mode = .rescue
        case "--help", "-h": next.mode = .help
        case "--pid":
            guard let pid = value.flatMap({ pid_t($0) }) else {
                return .failure(Refusal(description: "--pid needs a process ID"))
            }
            next.pids.append(pid)
            return parse(arguments.dropFirst(2), into: next)
        case "--exclude":
            guard let id = value else { return .failure(Refusal(description: "--exclude needs a bundle ID")) }
            next.exclude.append(id)
            return parse(arguments.dropFirst(2), into: next)
        default: return .failure(Refusal(description: "unknown option \(flag)"))
        }
        return parse(arguments.dropFirst(), into: next)
    }

    static func run(_ options: TileOptions, strip: URL) -> (status: Int32, message: String) {
        let primary = NSScreen.screens.first?.frame
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: primary)
        switch options.mode {
        case .help:
            print(usage, terminator: "")
        case .list:
            print(listing(RealWindows.candidates(pids: targets(options), within: area)), terminator: "")
        case .rescue:
            let screens = NSScreen.screens.map { viewport(visible: $0.frame, primary: primary) }
            let windows = RealWindows.candidates(pids: targets(options), within: .infinite)
            print("rescued \(Rescue.run(windows, screens: screens, into: area)) window(s)")
        case .tile:
            switch prepare(options, area: area, strip: strip, trusted: AXIsProcessTrusted()) {
            case .failure(let refusal): return (2, refusal.description)
            case .success(let session): serve(session)
            }
        }
        return (0, "")
    }

    /// Everything that can fail before the first window moves.
    static func prepare(_ options: TileOptions, area: CGRect, strip: URL, trusted: Bool)
        -> Result<TileSession, Refusal> {
        access(trusted: trusted)
            .flatMap {
                StripEngine(executable: strip).map(Result.success)
                    ?? .failure(Refusal(description: "cannot start \(strip.path)"))
            }
            .flatMap { engine in
                let tiler = Tiler(engine: engine) {
                    RealWindows.candidates(pids: targets(options), within: .infinite)
                }
                return tiler.start(viewport: area)
                    .map { TileSession(tiler: tiler) }
                    .mapError { Refusal(description: $0.description) }
            }
    }

    static func access(trusted: Bool) -> Result<Void, Refusal> {
        trusted ? .success(()) : .failure(Refusal(description: """
            makiniri-tile needs Accessibility: allow the app that runs it (your terminal) in
            System Settings > Privacy & Security > Accessibility, then run it again.
            """))
    }

    /// The processes to look at: those named, or every regular app.
    static func targets(_ options: TileOptions) -> [pid_t] {
        guard options.pids.isEmpty else { return options.pids }
        return RealWindows.pids(of: RealWindows.runningApps(), excluding: options.exclude)
    }

    /// One line per window: process, app and frame. Never a title.
    static func listing(_ windows: [Candidate]) -> String {
        windows.map { window in
            let app = NSRunningApplication(processIdentifier: window.pid)?.bundleIdentifier ?? "-"
            let numbers = [window.frame.minX, window.frame.minY, window.frame.width, window.frame.height]
            return "\(window.pid) \(app) \(numbers.map { String(Int($0)) }.joined(separator: " "))\n"
        }.joined()
    }

    static func enginePath(_ environment: [String: String], _ executable: String) -> URL {
        environment["MAKINIRI_STRIP"].map(URL.init(fileURLWithPath:))
            ?? URL(fileURLWithPath: executable).deletingLastPathComponent().appendingPathComponent("makiniri-strip")
    }

    private static func serve(_ session: TileSession) {
        NSApplication.shared.setActivationPolicy(.accessory)
        print(PreviewApp.warning(taken: Hotkeys.register(session.handle)), terminator: "")
        let poll = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { session.tick() }
        }
        keepAlive = [poll] + [SIGINT, SIGTERM].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { session.quit() } }
            source.resume()
            return source
        }
        let keys = "Control-Option-H/L focus, +Shift move, -R width, -Q quit."
        print("makiniri-tile: \(session.tiler.tiled.count) windows. \(keys)")
        NSApplication.shared.run()
    }
}
