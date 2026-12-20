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
// `Motion.duration`; a tick slower than `budget` ends the glide at once.
// `floating` holds the windows the person lifted out of the strip, and
// `floatingApps` the bundle IDs whose windows are never tiled; a floating
// window goes back to the frame it had when first seen. `displays` are the
// usable areas, left to right, display 0 first; a window on a workspace
// not shown, or in a column more than a screen beyond its display's edge,
// is parked in a corner of its display (`parked`), one point on screen,
// as tilers that keep SIP on do. The model names a window hidden once,
// when it is parked; it stays parked until a frame brings it back.

import AppKit
import ApplicationServices

@MainActor
final class Tiler {
    /// A window and where it goes.
    struct Placement {
        let id: Int
        let window: Tiled
        let rect: CGRect
        /// The display a parked window's corner is on; nil for a frame.
        var display: Int?
    }

    struct Tiled {
        /// The model's id for the window, never reused in a session.
        let id: Int
        let pid: pid_t
        /// When its process started: a window of a later process given
        /// the same pid is another window.
        let started: UInt64
        /// The app's bundle ID, for the recovery journal.
        let app: String
        let element: AXUIElement
        var original: CGRect
    }

    private let engine: StripEngine
    /// Lists the windows to tile; replaced when a trial takes in every
    /// app (P1.10).
    var discover: () -> [Candidate]
    private(set) var displays: [CGRect] = []
    /// The displays as last laid out, with their keys.
    private(set) var areas: [DisplayArea] = []
    /// Between columns and round the screen's edge, in points.
    var gap = Behaviour.defaultGaps
    /// Set while the displays change: windows go to their places at once.
    private var still = false
    private(set) var parked: [Int: Int] = [:]
    /// Listings in a row that missed each tiled window not seen gone.
    private var misses: [Int: Int] = [:]
    /// Windows on another Desktop, set aside in the model (see `missing`).
    private(set) var away: Set<Int> = []
    /// Set when macOS shows another Desktop; the next refresh sets aside
    /// at once every window it no longer lists.
    var desktopChanged = false
    /// Each app's width rule, by bundle ID: the share of the screen its
    /// windows join the strip at (`AppWidths`).
    var widths: [String: Double] = [:]
    /// The share an app with no width rule joins at; nil for the model's.
    var defaultShare: Double?
    /// Apps with a window let go while still on screen: control lost.
    var stuck: Set<pid_t> = []
    let focused: () -> AXUIElement?
    private(set) var tiled: [Int: Tiled] = [:]
    private(set) var placed: [Int: CGRect] = [:]
    private(set) var focus: Int?
    private var nextID = 0
    /// The plan revision whose frames were last written: each frame read
    /// back carries it.
    private(set) var written: UInt64 = 0
    /// Per window, the revision its last answered write carried out (F18)
    /// and whether one it did not answer in time is owed; the window being
    /// raised, until answered. Kept by `raise` and `delivered`.
    var landed: [Int: UInt64] = [:]
    var owed: Set<Int> = [], raising: AXUIElement?
    var scratch: ScratchWindow? // the scratchpad's window (Scratchpad.swift)
    var slowdown: Double? = 1 // niri's animations: the glide's slowdown, nil when off
    private let animate: Bool
    /// Whether the person asked macOS to reduce motion: then windows go
    /// straight to their place, no glide. Read at every move, so turning
    /// it on or off while tiling takes effect at once.
    var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Brings an app forward once its window is raised; tests record it.
    var activate: (pid_t) -> Void = { AXWindows.activate($0) }
    private let budget: TimeInterval
    private(set) var motion: Motion?
    private(set) var layout = TileLayout()
    private(set) var floating: [AXUIElement] = []
    private(set) var floatingApps: Set<String> = []
    /// The config's `open-floating` apps, kept apart from the menu's.
    private(set) var ruledApps: Set<String> = []
    /// Apps that float without being asked (`floatingByDefault`).
    var defaultFloats = Tiler.floatingByDefault
    /// What runs as an app's new window opens (`Behaviour.opening`).
    var opening: [String: [String]] = [:]
    /// Where every move is written down first (P1.14); nil in tests that
    /// need no recovery.
    let journal: JournalClaim?

    /// Told every new layout, after its frames are written or started.
    var onLayout: ((TileLayout) -> Void)?

    /// The layout's writes and raises, off the main thread (P1.4, F30):
    /// a busy app holds only its own windows, never the keys.
    private(set) lazy var executor = AXExecutor { [weak self] outcome in self?.delivered(outcome) }

    /// `discover` lists the tileable windows wherever they are; `focused`
    /// names the window with keyboard focus.
    init(engine: StripEngine, discover: @escaping () -> [Candidate],
         focused: @escaping () -> AXUIElement? = AXWindows.focusedWindow,
         animate: Bool = false, budget: TimeInterval = 0.05, journal: JournalClaim? = nil) {
        self.engine = engine
        self.journal = journal
        self.discover = discover
        self.focused = focused
        self.animate = animate
        self.budget = budget
    }

    /// Close what has gone, open what is new (right of the focus, as niri
    /// does), and follow a focus change the user made. A new window is
    /// tiled only when its centre is on the viewport's display; once tiled,
    /// it stays tiled wherever the strip scrolls it.
    func refresh() -> Result<Void, StripError> {
        let now = discover()
        floating.removeAll { element in !now.contains { CFEqual($0.element, element) } }
        rewriteOwed()
        let seen = observe(now)
        var commands = seen.isEmpty ? [] : ["tick \(DispatchTime.now().uptimeNanoseconds)"] + seen
        // New or returning windows listed as tiled ones drop out: another Desktop, even
        // before macOS says so. The ones dropped are set aside now, not after `patience`.
        desktopChanged = desktopChanged || now.contains(where: arrives)
        // A Desktop's windows all leave before the next one's come back,
        // as macOS switched: one coming back first would find the others
        // still there, and the focus they left with would be lost.
        var backs: [String] = []
        for (id, window) in tiled.sorted(by: { $0.key < $1.key }) {
            let listed = now.first { CFEqual($0.element, window.element) }
            guard let listed, listed.started == window.started else {
                if let command = missing(id, window, replaced: listed != nil) { commands.append(command) }
                continue
            }
            misses[id] = nil
            if away.remove(id) != nil { backs.append("back \(id)") }
        }
        commands += backs
        desktopChanged = false
        for candidate in now where id(of: candidate.element) == nil && !floats(candidate) {
            guard let screen = display(at: CGPoint(x: candidate.frame.midX, y: candidate.frame.midY)) else { continue }
            let app = RealWindows.app(of: candidate.pid)
            tiled[nextID] = Tiled(id: nextID, pid: candidate.pid, started: candidate.started, app: app,
                                  element: candidate.element, original: candidate.frame)
            let width = Self.wide(candidate.frame, displays[screen], gap: gap) ? 1 : rule(for: app)
            commands.append("open \(nextID) \(screen)" + (width.map { " \($0)" } ?? ""))
            if Self.fills(candidate.frame, displays[screen]) { commands.append("fill \(nextID)") }
            commands += app == Self.unnamed ? [] : opening[app] ?? []
            nextID += 1
        }
        // The window macOS says is in use: at start, after a click, and a
        // new window (which macOS focuses as it opens); not while a raise
        // is on its way, when macOS still names the window before it.
        if raising == nil, let id = focused().flatMap(id(of:)), id != focus {
            commands.append("focus \(id)")
        }
        return run(commands)
    }

    /// Each window's frame read back where it is not the one written,
    /// for the model to judge (P1.4, plan D2): a size not yet taken is
    /// waited on, a width or a stacked height the person or app chose is
    /// kept, and any other stray is put back once (`snap`). None while a
    /// glide runs: its frames are on their way.
    private func observe(_ now: [Candidate]) -> [String] {
        guard motion?.isRunning != true else { return [] }
        return now.compactMap { candidate in
            let frame = candidate.frame
            guard let id = id(of: candidate.element), parked[id] == nil, let target = placed[id],
                  frame.width >= 1, frame.height >= 1,
                  !Self.near(frame, target) || abs(frame.width - target.width) > 2 else { return nil }
            return "seen \(id) \(frame.minX) \(frame.minY) \(frame.width) \(frame.height) \(landed[id] ?? 0)"
        }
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
        raise(window)
        return run([close])
    }

    /// Never tile these apps' windows: those tiled now go back where they
    /// were first seen. An app taken off the list is tiled at the next
    /// refresh.
    func floatApps(_ apps: Set<String>, ruled: Bool = false) -> Result<Void, StripError> {
        if ruled { ruledApps = apps } else { floatingApps = apps }
        let lifted = tiled.filter { floatsApp($0.value.pid) }.keys.sorted()
        return run(lifted.map(lift))
    }

    /// Take a window out of the strip, back to where it was first seen;
    /// the command that closes it in the model.
    private func lift(_ id: Int) -> String {
        if let window = tiled.removeValue(forKey: id) {
            motion?.drop(window.element) // a glide stops moving it
            executor.cancel(window.element)
            AXWindows.place(window.element, at: window.original)
        }
        placed[id] = nil
        parked[id] = nil
        landed[id] = nil
        owed.remove(id)
        return "close \(id)"
    }

    /// The frames of the windows on workspaces shown.
    private var shown: [Int: CGRect] {
        placed.filter { parked[$0.key] == nil }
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
        executor.cancelAll()
        _ = executor.settle(within: 1) // a place is at most a few AX calls of 0.25 s
        tiled.values.forEach { AXWindows.place($0.element, at: $0.original) }
        putScratchBack()
        placed.removeAll()
        parked.removeAll()
        journal?.finish()
        return tiled.count
    }

    /// Stop owning the windows, leaving each where it is, except those
    /// parked out of sight, which go back where they were before tiling;
    /// the journal is cleared. How many came back on screen.
    func releaseAll() -> Int {
        motion?.stop()
        motion = nil
        executor.cancelAll()
        _ = executor.settle(within: 1)
        putScratchBack()
        let hidden = parked.keys.compactMap { tiled[$0] }
        hidden.forEach { AXWindows.place($0.element, at: $0.original) }
        placed.removeAll()
        parked.removeAll()
        journal?.finish()
        return hidden.count
    }

    /// The person said where `element` was before tiling (the recovery
    /// chooser): Stop Tiling puts it there. A window not tiled goes there
    /// now.
    func adopt(_ element: AXUIElement, original: CGRect) -> Result<Void, StripError> {
        guard let id = id(of: element) else {
            AXWindows.place(element, at: original)
            return .success(())
        }
        tiled[id]?.original = original
        return record([:])
    }

    /// Send `commands`, then write the last layout and put back the
    /// strays any reply named.
    func run(_ commands: [String]) -> Result<Void, StripError> {
        var state: StripState?
        var strays: [Int] = []
        for command in commands {
            switch engine.send(command) {
            case .success(let next):
                state = next
                strays += next.snaps
            case .failure(let error): return .failure(error)
            }
        }
        return (state.map(apply) ?? .success(())).map {
            for id in strays where parked[id] == nil {
                if let window = tiled[id], let target = placed[id] { write(window, .place(target), revision: written) }
            }
        }
    }

    private func apply(_ state: StripState) -> Result<Void, StripError> {
        // The model only frames IDs this tiler opened and has not closed.
        let moved = state.frames.compactMap { frame in
            tiled[frame.id].map { Placement(id: frame.id, window: $0, rect: frame.rect) }
        }.filter { placed[$0.id] != $0.rect }
        let hides = hiding(state.hidden)
        let going = (moved + hides).reduce(into: [Int: CGRect]()) { $0[$1.id] = $1.rect }
        if case .failure(let error) = record(going) { return .failure(error) }
        var moves: [Motion.Move] = []
        let revision = state.revision ?? written
        for move in moved {
            let element = move.window.element
            let from = parked.removeValue(forKey: move.id) == nil ? motion?.shown(element) ?? placed[move.id] : nil
            if animate, slowdown != nil, !still, !reduceMotion(), let from,
               displays.contains(where: { from.intersects($0) || move.rect.intersects($0) }) {
                moves.append(Motion.Move(element: element, from: from, target: move.rect))
                landed[move.id] = revision // no read-back while it glides
            } else {
                motion?.drop(element) // a glide still running would carry it off again
                write(move.window, Self.work(to: move.rect, from: from), revision: revision)
            }
            placed[move.id] = move.rect
        }
        park(hides, revision: revision)
        if state.focus != focus, let id = state.focus, let window = tiled[id] {
            raise(window)
        }
        focus = state.focus
        written = state.revision ?? written
        glide(moves)
        let tabs = state.tabs.compactMap { tab in
            state.frames.first { $0.id == tab.id }.map { TabBar(frame: $0.rect, count: tab.count, index: tab.index) }
        }
        let app = state.focus.flatMap { tiled[$0] }.flatMap { NSRunningApplication(processIdentifier: $0.pid) }
        layout = TileLayout(windows: state.frames.map(\.rect),
                            focus: state.frames.firstIndex { $0.id == state.focus }, tabs: tabs,
                            focusedApp: app?.localizedName, column: state.column, workspace: state.workspace)
        onLayout?(layout)
        return .success(())
    }

    /// Carry on any glide still running for windows not moved again.
    private func glide(_ moves: [Motion.Move]) {
        guard !moves.isEmpty, let slowdown else { return } // a move glides only with a slowdown
        moves.forEach { executor.cancel($0.element) }
        let carried = motion?.moves.filter { old in !moves.contains { CFEqual($0.element, old.element) } } ?? []
        motion?.stop()
        motion = Motion(carried + moves, budget: budget, length: Motion.duration * slowdown, writer: glideWriter())
    }
}

// The displays: where tiling happens, and what follows when they change.
extension Tiler {
    func start(viewport: CGRect, gap: Double = 12) -> Result<Void, StripError> {
        start(displays: [viewport], gap: gap)
    }

    /// Tile on these displays, left to right, numbered in order.
    func start(displays: [CGRect], gap: Double = 12) -> Result<Void, StripError> {
        start(keyed: displays.enumerated().map { DisplayArea(key: UInt64($0.offset), area: $0.element) }, gap: gap)
    }

    /// Tile on these displays, left to right, each named by its key.
    func start(keyed: [DisplayArea], gap: Double = 12) -> Result<Void, StripError> {
        self.gap = gap
        return rearrange(keyed)
    }

    /// The displays changed (plan P1.16, F19): the model keeps each
    /// display's workspaces by its key, in one step. A glide still running
    /// is dropped, as its targets belong to the arrangement gone; hidden
    /// windows are parked again on their displays, and every window goes
    /// to its new place at once.
    func rearrange(_ keyed: [DisplayArea]) -> Result<Void, StripError> {
        motion?.stop()
        motion = nil
        parked.removeAll()
        displays = keyed.map(\.area)
        areas = keyed
        still = true
        defer { still = false }
        let each = keyed.map { "\($0.key) \($0.area.minX) \($0.area.minY) \($0.area.width) \($0.area.height) \(gap)" }
        return run(["displays " + each.joined(separator: " ")]).flatMap { refresh() }
    }

    /// The display holding `point`, by index.
    func display(at point: CGPoint) -> Int? {
        displays.firstIndex { $0.contains(point) }
    }

    /// The first display's area: where the mouse's edge zone is measured
    /// when the pointer is on no display.
    var area: CGRect { displays.first ?? .zero }

    /// The display holding `point`, or the first.
    func screen(at point: CGPoint) -> CGRect {
        display(at: point).map { displays[$0] } ?? area
    }
}

// Parking and the journal: what happens to every window before and as
// the layout moves it.
extension Tiler {
    /// What to do with a window held but not in this listing. One seen
    /// gone, or `replaced` (listed for a later process given its pid), is
    /// let go. One still there is on another Desktop, as macOS
    /// lists only the windows of the Desktop shown: it is set aside, at
    /// once when the Desktop has just changed, else after `patience`
    /// listings, and put back when it shows again.
    private func missing(_ id: Int, _ window: Tiled, replaced: Bool) -> String? {
        if replaced || Self.gone(window.element, pid: window.pid) {
            if Self.stuck(window.element) { stuck.insert(window.pid) }
            tiled[id] = nil
            placed[id] = nil
            misses[id] = nil
            parked[id] = nil
            away.remove(id)
            return "close \(id)"
        }
        guard !away.contains(id) else { return nil }
        let missed = misses[id, default: 0] + 1
        misses[id] = missed
        guard desktopChanged || missed >= Self.patience else { return nil }
        misses[id] = nil
        away.insert(id)
        return "away \(id)"
    }

    /// Where each hidden window goes: a corner of its display. A hidden
    /// window was shown first (a window opens on a shown workspace), so
    /// its size is the one placed.
    private func hiding(_ hidden: [(id: Int, display: Int)]) -> [Placement] {
        hidden.filter { parked[$0.id] != $0.display && $0.display < displays.count }.compactMap { entry in
            tiled[entry.id].flatMap { window in
                placed[entry.id].map { shown in
                    let origin = Self.corner(for: shown.size, on: displays[entry.display], among: displays)
                    return Placement(id: entry.id, window: window, rect: CGRect(origin: origin, size: shown.size),
                                     display: entry.display)
                }
            }
        }
    }

    /// Put each hidden window in its corner, and remember on which display.
    private func park(_ hides: [Placement], revision: UInt64) {
        for hide in hides {
            motion?.drop(hide.window.element)
            write(hide.window, .move(hide.rect.origin), revision: revision)
            placed[hide.id] = hide.rect
            parked[hide.id] = hide.display
        }
    }
}

extension Tiler {
    func id(of element: AXUIElement) -> Int? {
        tiled.first { CFEqual($0.value.element, element) }?.key
    }

    /// Every tiled window's place on every workspace, for the overview.
    func places() -> Result<[Place], StripError> {
        engine.send("overview").map { state in state.places.filter { tiled[$0.id] != nil } }
    }

    func perform(_ commands: String...) -> Result<Void, StripError> {
        run(commands)
    }

    /// Where window `id`'s column's middle is, from the strip's left edge.
    func middle(of id: Int) -> CGFloat? {
        let first = columnSpans().first?.minX
        return placed[id].flatMap { own in first.map { own.minX - $0 + own.width / 2 } }
    }
}
