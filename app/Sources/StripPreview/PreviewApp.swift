// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Starting the strip preview: find the fixtures, start the model, place
// the windows, and wait for shortcuts or an interrupt.

import AppKit
import FixtureKit

@MainActor
public enum PreviewApp {
    /// Run the preview. Returns an exit status and a message only when it
    /// cannot start; once running, it ends the process itself.
    public static func run(environment: [String: String], executable: String) -> (status: Int32, message: String) {
        setvbuf(stdout, nil, _IOLBF, 0) // line-buffered, so the log is live when piped
        let strip = environment["MAKI_STRIP"].map(URL.init(fileURLWithPath:))
            ?? URL(fileURLWithPath: executable).deletingLastPathComponent().appendingPathComponent("maki-strip")
        let windows = FixtureWindows.find()
        guard windows.count >= 2 else { return (2, "start at least two fixture apps first (found \(windows.count))") }
        guard let engine = StripEngine(executable: strip) else { return (2, "cannot start \(strip.path)") }
        let preview = Preview(engine: engine, windows: windows)
        let area = viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
        if case .failure(let error) = preview.start(viewport: area) { return (2, error.description) }
        NSApplication.shared.setActivationPolicy(.accessory)
        print(warning(taken: Hotkeys.register(preview.handle)), terminator: "")
        listenForInterrupt(preview)
        print("strip preview: \(windows.count) fixtures. Control-Option-H/L focus, +Shift move, -R width, -Q quit.")
        NSApplication.shared.run()
        return (0, "")
    }

    /// The line to print when this process already holds some shortcuts
    /// (Carbon refuses a second registration only within one process).
    static func warning(taken: [PreviewAction]) -> String {
        taken.isEmpty ? "" : "warning: shortcuts already taken: \(taken)\n"
    }

    private static var interrupt: DispatchSourceSignal?

    private static func listenForInterrupt(_ preview: Preview) {
        signal(SIGINT, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { preview.restoreAndQuit() } }
        source.resume()
        interrupt = source
    }
}
