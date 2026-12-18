// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The tiler: real windows in niri's scrolling strips, one per display
// and workspace.
// The Rust model decides every frame (D2); this keeps the model in step
// with the windows on screen and writes the frames it returns.
//
// Data: `tiled` maps each model ID to its window and the frame it had
// when first seen, for the life of the process. A window is matched by
// its AXUIElement (CFEqual), never by title. `placed` holds the frame
// each window is going to, so an unchanged window gets no write. With
// `animate`, a window already on screen glides to its new place over
// `Motion.duration`; a step slower than `budget` ends the glide at once.
// `floating` holds the windows the person lifted out of the strip, and
// `floatingApps` the bundle IDs whose windows are never tiled; a floating
// window goes back to the frame it had when first seen. `displays` are the
// usable areas, left to right, display 0 first; a window on a workspace
// not shown is parked in a corner of its display (`parked`), one point
// on screen, as tilers that keep SIP on do.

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
    private(set) var displays: [CGRect] = []
    private var parked: Set<Int> = []
    private let focused: () -> AXUIElement?
    private(set) var tiled: [Int: Tiled] = [:]
    private var placed: [Int: CGRect] = [:]
    private(set) var focus: Int?
    private var nextID = 0
    private let animate: Bool
    private let budget: TimeInterval
    private(set) var motion: Motion?
    private(set) var layout = TileLayout()
    /// The frame each window was last put back to after it strayed: a
    /// window that will not go there (an app that refuses a height) is
    /// left alone rather than fought every refresh.
    private var snapped: [Int: CGRect] = [:]
    private(set) var floating: [AXUIElement] = []
    private(set) var floatingApps: Set<String> = []

    /// Told every new layout, after its frames are written or started.
    var onLayout: ((TileLayout) -> Void)?

    /// `discover` lists the tileable windows wherever they are; `focused`
    /// names the window with keyboard focus.
    init(engine: StripEngine, discover: @escaping () -> [Candidate],
         focused: @escaping () -> AXUIElement? = AXWindows.focusedWindow,
         animate: Bool = false, budget: TimeInterval = 0.05) {
        self.engine = engine
        self.discover = discover
        self.focused = focused
        self.animate = animate
        self.budget = budget
    }

    /// The first display's area: where the mouse's edge zone is measured
    /// when the pointer is on no display.
    var area: CGRect { displays.first ?? .zero }

    func start(viewport: CGRect, gap: Double = 12) -> Result<Void, StripError> {
        start(displays: [viewport], gap: gap)
    }

    /// Tile on these displays, left to right.
    func start(displays: [CGRect], gap: Double = 12) -> Result<Void, StripError> {
        self.displays = displays
        let commands = displays.enumerated().map { index, rect in
            "\(index == 0 ? "viewport" : "display") \(rect.minX) \(rect.minY) \(rect.width) \(rect.height) \(gap)"
        }
        return run(commands).flatMap { refresh() }
    }

    /// The display holding `point`, by index.
    func display(at point: CGPoint) -> Int? {
        displays.firstIndex { $0.contains(point) }
    }

    /// The display holding `point`, or the first.
    func screen(at point: CGPoint) -> CGRect {
        display(at: point).map { displays[$0] } ?? area
    }

    /// Close what has gone, open what is new (right of the focus, as niri
    /// does), and follow a focus change the user made. A new window is
    /// tiled only when its centre is on the viewport's display; once tiled,
    /// it stays tiled wherever the strip scrolls it.
    func refresh() -> Result<Void, StripError> {
        let now = discover()
        floating.removeAll { element in !now.contains { CFEqual($0.element, element) } }
        var commands = honour(now)
        for (id, window) in tiled.sorted(by: { $0.key < $1.key })
        where !now.contains(where: { CFEqual($0.element, window.element) }) {
            tiled[id] = nil
            placed[id] = nil
            parked.remove(id)
            commands.append("close \(id)")
        }
        for candidate in now where id(of: candidate.element) == nil && !floats(candidate) {
            guard let screen = display(at: CGPoint(x: candidate.frame.midX, y: candidate.frame.midY)) else { continue }
            tiled[nextID] = Tiled(pid: candidate.pid, element: candidate.element, original: candidate.frame)
            commands.append("open \(nextID) \(screen)")
            nextID += 1
        }
        // The window macOS says is in use: at start, after a click, and a
        // new window (which macOS focuses as it opens).
        if let id = focused().flatMap(id(of:)), id != focus {
            commands.append("focus \(id)")
        }
        return run(commands)
    }

    /// A window whose width is not the one placed was resized, by the
    /// person or by an app that will not take that width: the column
    /// keeps the width it has, and its neighbours move. A stacked window
    /// keeps a height it was given, and the rows beside it make room. Any
    /// other stray (height, position) is put back once.
    private func honour(_ now: [Candidate]) -> [String] {
        guard motion?.isRunning != true else { return [] }
        var commands: [String] = []
        for candidate in now {
            guard let id = id(of: candidate.element), !parked.contains(id), let target = placed[id] else { continue }
            let frame = candidate.frame
            if abs(frame.width - target.width) > 2 {
                commands.append("width \(id) \(frame.width)")
            } else if abs(frame.height - target.height) > 2, stacked(target) {
                commands.append("height \(id) \(frame.height)")
            } else if !Self.near(frame, target), snapped[id] != target {
                AXWindows.place(candidate.element, at: target)
                snapped[id] = target
            }
        }
        return commands
    }

    static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 && abs(a.height - b.height) <= 2
    }

    /// Every tiled window's place on every workspace, for the overview.
    func places() -> Result<[Place], StripError> {
        engine.send("overview").map { state in state.places.filter { tiled[$0.id] != nil } }
    }

    func perform(_ commands: String...) -> Result<Void, StripError> {
        run(commands)
    }

    /// Whether another window shares this frame's column.
    private func stacked(_ frame: CGRect) -> Bool {
        shown.values.filter { $0.minX == frame.minX }.count > 1
    }

    /// Where window `id`'s column's middle is, from the strip's left edge.
    func middle(of id: Int) -> CGFloat? {
        let first = columnSpans().first?.minX
        return placed[id].flatMap { own in first.map { own.minX - $0 + own.width / 2 } }
    }

    /// Float the focused window: out of the strip, back where it was first
    /// seen, raised. A focused window already floating is tiled again,
    /// right of the focus.
    func toggleFloat() -> Result<Void, StripError> {
        guard let element = focused() else { return .success(()) }
        if let index = floating.firstIndex(where: { CFEqual($0, element) }) {
            floating.remove(at: index)
            return refresh()
        }
        guard let id = id(of: element), let window = tiled[id] else { return .success(()) }
        floating.append(element)
        let close = lift(id)
        AXWindows.raise(element, pid: window.pid)
        return run([close])
    }

    /// Never tile these apps' windows: those tiled now go back where they
    /// were first seen. An app taken off the list is tiled at the next
    /// refresh.
    func floatApps(_ apps: Set<String>) -> Result<Void, StripError> {
        floatingApps = apps
        let lifted = tiled.filter { floatsApp($0.value.pid) }.keys.sorted()
        return run(lifted.map(lift))
    }

    private func floats(_ candidate: Candidate) -> Bool {
        floating.contains { CFEqual($0, candidate.element) } || floatsApp(candidate.pid)
    }

    private func floatsApp(_ pid: pid_t) -> Bool {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier.map(floatingApps.contains) == true
    }

    /// Take a window out of the strip, back to where it was first seen;
    /// the command that closes it in the model.
    private func lift(_ id: Int) -> String {
        if let window = tiled.removeValue(forKey: id) {
            motion?.drop(window.element) // a glide stops moving it
            AXWindows.place(window.element, at: window.original)
        }
        placed[id] = nil
        snapped[id] = nil
        parked.remove(id)
        return "close \(id)"
    }

    /// The frames of the windows on workspaces shown.
    private var shown: [Int: CGRect] {
        placed.filter { !parked.contains($0.key) }
    }

    /// Each column's left edge and width on screen, left to right.
    func columnSpans() -> [(minX: CGFloat, width: CGFloat)] {
        shown.values.reduce(into: [CGFloat: CGFloat]()) { $0[$1.minX] = $1.width }
            .sorted { $0.key < $1.key }.map { (minX: $0.key, width: $0.value) }
    }

    /// Move window `id`'s column one place toward `x`, a distance from the
    /// strip's left edge, once `x` passes the neighbour's middle. Measured
    /// from the strip's edge, so the camera following the column does not
    /// carry it further.
    func reorder(_ id: Int, toward x: CGFloat) -> Result<Void, StripError> {
        let spans = columnSpans()
        guard let first = spans.first?.minX, let own = spans.firstIndex(where: { $0.minX == placed[id]?.minX }) else {
            return .success(())
        }
        let middle = { (span: (minX: CGFloat, width: CGFloat)) in span.minX - first + span.width / 2 }
        if own + 1 < spans.count, x > middle(spans[own + 1]) { return run(["focus \(id)", "move-right"]) }
        if own > 0, x < middle(spans[own - 1]) { return run(["focus \(id)", "move-left"]) }
        return .success(())
    }

    /// Put every window still tiled back where it was first seen.
    func restoreAll() -> Int {
        motion?.stop()
        motion = nil
        tiled.values.forEach { AXWindows.place($0.element, at: $0.original) }
        placed.removeAll()
        parked.removeAll()
        return tiled.count
    }

    func id(of element: AXUIElement) -> Int? {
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
        var moves: [Motion.Move] = []
        // The model only frames IDs this tiler opened and has not closed.
        for (id, rect) in state.frames where placed[id] != rect {
            if let window = tiled[id] {
                let from = parked.remove(id) == nil ? motion?.shown(window.element) ?? placed[id] : nil
                if animate, let from, displays.contains(where: { from.intersects($0) || rect.intersects($0) }) {
                    moves.append(Motion.Move(element: window.element, from: from, target: rect))
                } else {
                    AXWindows.place(window.element, at: rect)
                }
                placed[id] = rect
            }
        }
        park(state.hidden)
        if state.focus != focus, let id = state.focus, let window = tiled[id] {
            AXWindows.raise(window.element, pid: window.pid)
        }
        focus = state.focus
        glide(moves)
        let tabs = state.tabs.compactMap { tab in
            state.frames.first { $0.id == tab.id }.map { TabBar(frame: $0.rect, count: tab.count, index: tab.index) }
        }
        layout = TileLayout(windows: state.frames.map(\.rect),
                            focus: state.frames.firstIndex { $0.id == state.focus }, tabs: tabs)
        onLayout?(layout)
    }

    /// Put each hidden window in a corner of its display.
    private func park(_ hidden: [(id: Int, display: Int)]) {
        // A hidden window was shown first (a window opens on a shown
        // workspace), so its size is the one placed.
        let hide = hidden.filter { !parked.contains($0.id) && $0.display < displays.count }.compactMap { entry in
            tiled[entry.id].flatMap { window in placed[entry.id].map { (entry.id, window, $0.size, entry.display) } }
        }
        for (id, window, size, display) in hide {
            motion?.drop(window.element)
            let origin = Self.corner(for: size, on: displays[display], among: displays)
            AXWindows.move(window.element, to: origin)
            placed[id] = CGRect(origin: origin, size: size)
            parked.insert(id)
        }
    }

    /// Where a window of `size` hides on `display`: its bottom-right
    /// corner one point on screen, or bottom-left when that would show on
    /// another display.
    static func corner(for size: CGSize, on display: CGRect, among displays: [CGRect]) -> CGPoint {
        let right = CGPoint(x: display.maxX - 1, y: display.maxY - 1)
        let left = CGPoint(x: display.minX - size.width + 1, y: display.maxY - 1)
        let others = displays.filter { $0 != display }
        let clear = { (origin: CGPoint) in !others.contains { CGRect(origin: origin, size: size).intersects($0) } }
        return clear(right) || !clear(left) ? right : left
    }

    /// Carry on any glide still running for windows not moved again.
    private func glide(_ moves: [Motion.Move]) {
        guard !moves.isEmpty else { return }
        let carried = motion?.moves.filter { old in !moves.contains { CFEqual($0.element, old.element) } } ?? []
        motion?.stop()
        motion = Motion(carried + moves, budget: budget)
    }
}

/// A glide: each window's position eased from where it is shown to where
/// it goes, its new size set at the first step (an app relays itself out
/// once, not every frame).
@MainActor
final class Motion {
    struct Move {
        let element: AXUIElement
        let from: CGRect
        let target: CGRect
    }

    static let duration: TimeInterval = 0.16
    static let steps = 10
    private(set) var moves: [Move]
    private let budget: TimeInterval
    private(set) var step = 0
    private var timer: Timer?

    init(_ moves: [Move], budget: TimeInterval) {
        self.moves = moves
        self.budget = budget
        advance()
        guard step < Self.steps else { return }
        let interval = Self.duration / Double(Self.steps)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
    }

    var isRunning: Bool { timer != nil }

    /// Where `element` is shown now, if this glide moves it.
    func shown(_ element: AXUIElement) -> CGRect? {
        moves.first { CFEqual($0.element, element) }.map { frame(of: $0, at: step) }
    }

    /// Stop moving `element`; the rest glide on.
    func drop(_ element: AXUIElement) {
        moves.removeAll { CFEqual($0.element, element) }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Ease out: fast first, settling at the end.
    static func eased(_ progress: Double) -> Double {
        1 - pow(1 - min(max(progress, 0), 1), 3)
    }

    private func frame(of move: Move, at step: Int) -> CGRect {
        let eased = Self.eased(Double(step) / Double(Self.steps))
        let x = move.from.minX + (move.target.minX - move.from.minX) * eased
        let y = move.from.minY + (move.target.minY - move.from.minY) * eased
        return CGRect(x: x, y: y, width: move.target.width, height: move.target.height)
    }

    private func advance() {
        let started = Date()
        step += 1
        for move in moves {
            let rect = frame(of: move, at: step)
            if step == 1 {
                AXWindows.place(move.element, at: rect)
            } else {
                AXWindows.move(move.element, to: rect.origin)
            }
        }
        if Date().timeIntervalSince(started) > budget {
            step = Self.steps
            moves.forEach { AXWindows.place($0.element, at: $0.target) }
        }
        if step >= Self.steps { stop() }
    }
}
