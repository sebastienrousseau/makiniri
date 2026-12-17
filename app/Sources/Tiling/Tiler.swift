// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The tiler: real windows in niri's scrolling strip, on the main display.
// The Rust model decides every frame (D2); this keeps the model in step
// with the windows on screen and writes the frames it returns.
//
// Data: `tiled` maps each model ID to its window and the frame it had
// when first seen, for the life of the process. A window is matched by
// its AXUIElement (CFEqual), never by title. `placed` holds the last
// frame written, so an unchanged window gets no write.

import AppKit
import ApplicationServices

@MainActor
final class Tiler {
    struct Tiled {
        let pid: pid_t
        let element: AXUIElement
        let original: CGRect
    }

    private let engine: StripEngine
    private let discover: () -> [Candidate]
    private var area = CGRect.zero
    private let focused: () -> AXUIElement?
    private(set) var tiled: [Int: Tiled] = [:]
    private var placed: [Int: CGRect] = [:]
    private(set) var focus: Int?
    private var nextID = 0

    /// `discover` lists the tileable windows wherever they are; `focused`
    /// names the window with keyboard focus.
    init(engine: StripEngine, discover: @escaping () -> [Candidate],
         focused: @escaping () -> AXUIElement? = AXWindows.focusedWindow) {
        self.engine = engine
        self.discover = discover
        self.focused = focused
    }

    func start(viewport: CGRect, gap: Double = 12) -> Result<Void, StripError> {
        area = viewport
        let numbers = "\(viewport.minX) \(viewport.minY) \(viewport.width) \(viewport.height) \(gap)"
        return run(["viewport \(numbers)"]).flatMap { refresh() }
    }

    /// Close what has gone, open what is new (right of the focus, as niri
    /// does), and follow a focus change the user made. A new window is
    /// tiled only when its centre is on the viewport's display; once tiled,
    /// it stays tiled wherever the strip scrolls it.
    func refresh() -> Result<Void, StripError> {
        let now = discover()
        var commands: [String] = []
        for (id, window) in tiled.sorted(by: { $0.key < $1.key })
        where !now.contains(where: { CFEqual($0.element, window.element) }) {
            tiled[id] = nil
            placed[id] = nil
            commands.append("close \(id)")
        }
        for candidate in now where id(of: candidate.element) == nil
            && area.contains(CGPoint(x: candidate.frame.midX, y: candidate.frame.midY)) {
            tiled[nextID] = Tiled(pid: candidate.pid, element: candidate.element, original: candidate.frame)
            commands.append("open \(nextID)")
            nextID += 1
        }
        if let id = focused().flatMap(id(of:)), id != focus {
            commands.append("focus \(id)")
        }
        return run(commands)
    }

    func perform(_ command: String) -> Result<Void, StripError> {
        run([command])
    }

    /// Put every window still tiled back where it was first seen.
    func restoreAll() -> Int {
        tiled.values.forEach { AXWindows.place($0.element, at: $0.original) }
        placed.removeAll()
        return tiled.count
    }

    private func id(of element: AXUIElement) -> Int? {
        tiled.first { CFEqual($0.value.element, element) }?.key
    }

    private func run(_ commands: [String]) -> Result<Void, StripError> {
        var state: StripState?
        for command in commands {
            switch engine.send(command) {
            case .success(let next): state = next
            case .failure(let error): return .failure(error)
            }
        }
        state.map(apply)
        return .success(())
    }

    private func apply(_ state: StripState) {
        // The model only frames IDs this tiler opened and has not closed.
        for (id, rect) in state.frames where placed[id] != rect {
            if let window = tiled[id] {
                AXWindows.place(window.element, at: rect)
                placed[id] = rect
            }
        }
        if state.focus != focus, let id = state.focus, let window = tiled[id] {
            AXWindows.raise(window.element, pid: window.pid)
        }
        focus = state.focus
    }
}
