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
    let windows: [FixtureWindow]
    private let terminate: () -> Void

    /// `terminate` ends the app; tests pass their own.
    init(engine: StripEngine, windows: [FixtureWindow], terminate: @escaping () -> Void = { NSApp.terminate(nil) }) {
        self.engine = engine
        self.windows = windows
        self.terminate = terminate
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

    /// A shortcut's action; a model refusal leaves the windows as they are.
    func handle(_ action: PreviewAction) {
        perform(action)
    }

    func restoreAndQuit() {
        windows.forEach { FixtureWindows.place($0, at: $0.original) }
        print("restored \(windows.count) fixture windows")
        terminate()
    }
}

/// The main display's usable area in AX coordinates (top-left origin,
/// F55), from the main screen's visible frame and the primary screen's
/// frame; zero without screens.
func viewport(visible: CGRect?, primary: CGRect?) -> CGRect {
    guard let visible, let primary else { return .zero }
    return CGRect(x: visible.minX, y: primary.maxY - visible.maxY, width: visible.width, height: visible.height)
}
