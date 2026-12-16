// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The strip preview: niri's scrolling strip over the fixture apps only,
// brought forward from 0.0.4 so the model can be seen. No animation, no
// parking: columns off screen are wherever macOS lets them sit (P0.6
// decides parking). Quitting puts every fixture back where it was.
//
//   Control-Option-H / L          focus the column left / right
//   Control-Option-Shift-H / L    move the column left / right
//   Control-Option-R              cycle width: 1/3, 1/2, 2/3
//   Control-Option-Q              quit and restore

import AppKit
import FixtureKit

@MainActor
final class Preview {
    private let engine: StripEngine
    private let windows: [FixtureWindow]

    init(engine: StripEngine, windows: [FixtureWindow]) {
        self.engine = engine
        self.windows = windows
    }

    func start(viewport: CGRect) -> Result<Void, StripError> {
        let gap = 12.0
        let setup = ["viewport \(viewport.minX) \(viewport.minY) \(viewport.width) \(viewport.height) \(gap)"]
            + windows.indices.map { "open \($0)" } + ["focus-left", "focus-left", "focus-left"]
        for command in setup {
            if case .failure(let error) = engine.send(command) { return .failure(error) }
        }
        return perform(.focusRight)
    }

    @discardableResult
    func perform(_ action: PreviewAction) -> Result<Void, StripError> {
        let command: String
        switch action {
        case .focusLeft: command = "focus-left"
        case .focusRight: command = "focus-right"
        case .moveLeft: command = "move-left"
        case .moveRight: command = "move-right"
        case .cycleWidth: command = "cycle-width"
        case .quit: restoreAndQuit(); return .success(())
        }
        return engine.send(command).map(apply)
    }

    private func apply(_ state: StripState) {
        for (id, rect) in state.frames where windows.indices.contains(id) {
            FixtureWindows.place(windows[id], at: rect)
        }
        if let focus = state.focus, windows.indices.contains(focus) {
            FixtureWindows.focus(windows[focus])
            let columns = state.frames.map { "\(windows[$0.id].name.rawValue)@\(Int($0.rect.minX))" }
            print("focus \(windows[focus].name.rawValue): \(columns.joined(separator: " "))")
        }
    }

    func restoreAndQuit() {
        windows.forEach { FixtureWindows.place($0, at: $0.original) }
        print("restored \(windows.count) fixture windows")
        NSApp.terminate(nil)
    }
}

/// The main display's usable area in AX coordinates (top-left origin, F55).
@MainActor
func viewport() -> CGRect {
    guard let screen = NSScreen.main, let primary = NSScreen.screens.first else { return .zero }
    let visible = screen.visibleFrame
    return CGRect(x: visible.minX, y: primary.frame.maxY - visible.maxY, width: visible.width, height: visible.height)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("maki-strip-preview: \(message)\n".utf8))
    exit(2)
}

setvbuf(stdout, nil, _IOLBF, 0) // line-buffered, so the log is live when piped
let stripURL = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent().appendingPathComponent("maki-strip")
let windows = FixtureWindows.find()
guard windows.count >= 2 else { fail("start at least two fixture apps first (found \(windows.count))") }
guard let engine = StripEngine(executable: stripURL) else { fail("cannot start \(stripURL.path)") }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let preview = Preview(engine: engine, windows: windows)
if case .failure(let error) = preview.start(viewport: viewport()) { fail(error.description) }
let taken = Hotkeys.register { preview.perform($0) }
if !taken.isEmpty { print("warning: shortcuts already taken: \(taken)") }
signal(SIGINT, SIG_IGN)
let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
interrupt.setEventHandler { MainActor.assumeIsolated { preview.restoreAndQuit() } }
interrupt.resume()
print("strip preview: \(windows.count) fixtures. Control-Option-H/L focus, +Shift move, -R width, -Q quit.")
app.run()
