// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Tiling as Makiniri runs it, from the menu or the command line (D17):
// the scrolling strip over real windows on the main display, polled twice
// a second. Stopping, quitting, Control-C and a model failure all put
// every window back where it was found.

import AppKit

/// Why tiling did not start, worded for the person who asked.
struct Refusal: Error, Equatable, CustomStringConvertible {
    let description: String
}

/// Which windows to look at, and what the command line asked for.
public struct TileOptions: Equatable, Sendable {
    public enum Mode: Sendable { case tile, list, rescue, help }
    public var mode: Mode
    public var pids: [pid_t]
    public var exclude: [String]
    /// Where the recovery journal and the tiling lock live (P1.14).
    public var state: URL

    /// No pids means every regular app's windows.
    public init(mode: Mode = .tile, pids: [pid_t] = [], exclude: [String] = [],
                state: URL = TileOptions.defaultState) {
        self.mode = mode
        self.pids = pids
        self.exclude = exclude
        self.state = state
    }

    /// `MAKINIRI_STATE`, or Makiniri's folder in Application Support.
    public static var defaultState: URL {
        JournalStore.directory(ProcessInfo.processInfo.environment)
    }
}

/// How tiling ended: how many windows went back, and why when it was not
/// the person's choice.
public struct Stopped: Equatable, Sendable {
    public let restored: Int
    /// nil when the person stopped tiling; the error otherwise.
    public let reason: String?
}

/// A running tiler: shortcuts and the poll end here.
@MainActor
final class TileSession {
    let tiler: Tiler
    private let ended: (Stopped) -> Void
    /// What was put back before tiling began, from a session that ended
    /// without restoring.
    var recovered = Recovery.Outcome()

    /// `ended` receives how many windows went back, and why.
    init(tiler: Tiler, ended: @escaping (Stopped) -> Void) {
        self.tiler = tiler
        self.ended = ended
    }

    /// Shows the key guide, when someone asks for it.
    var onKeys: () -> Void = {}
    /// Shows or hides the overview.
    var onOverview: () -> Void = {}

    /// A shortcut's action; a model refusal leaves the windows as they are.
    func handle(_ action: StripAction) {
        switch action {
        case .quit: quit()
        case .keys: onKeys()
        case .overview: onOverview()
        case .float: _ = tiler.toggleFloat()
        default: action.command.map { _ = tiler.perform($0) }
        }
    }

    /// One poll. A model that has gone cannot place windows any more, so
    /// every window goes back and tiling stops.
    func tick() {
        if case .failure(let error) = tiler.refresh() {
            print("Makiniri: \(error.description); putting windows back")
            finish(error.description)
        }
    }

    func quit() {
        finish(nil)
    }

    private func finish(_ reason: String?) {
        let restored = tiler.restoreAll()
        print("Makiniri: restored \(restored) windows")
        ended(Stopped(restored: restored, reason: reason))
    }
}

/// Start, stop and rescue, for the menu-bar app and the command line.
@MainActor
public final class TilingController {
    private let strip: URL
    private let options: TileOptions
    private let stopped: (Stopped) -> Void
    private(set) var session: TileSession?
    private var poll: Timer?
    private var scroll: Any?
    private(set) var mouse: MouseTap?
    private(set) var drags: Dragging?
    private var watchers: [NSObjectProtocol] = []
    private var screenWatch: NSObjectProtocol?
    private(set) lazy var windows = WindowWatch { [weak self] in self?.tick() }
    private var gesture = ScrollGesture()
    let ring = FocusRing()
    let tabBars = TabIndicator()
    let overview = OverviewPanel()
    let keys = KeyOverlay()
    private var guided = false

    /// Told every new layout while tiling, and an empty one when it stops.
    public var onLayout: ((TileLayout) -> Void)?

    /// Apps whose windows are never tiled, by bundle ID.
    public var floatingApps: Set<String> = [] {
        didSet { _ = session?.tiler.floatApps(floatingApps) }
    }

    /// The app in use, as a menu names it; never Makiniri.
    public var frontApp: (name: String, bundleID: String)? {
        Self.describe(FrontApp.pid.flatMap(NSRunningApplication.init(processIdentifier:)))
    }

    static func describe(_ app: NSRunningApplication?) -> (name: String, bundleID: String)? {
        guard let app, let bundleID = app.bundleIdentifier, let name = app.localizedName else { return nil }
        return (name, bundleID)
    }

    /// Shortcuts that another process already holds, as a line to show.
    public private(set) var warning = ""

    /// `strip` is the model's executable; `stopped` runs once every window
    /// is back, however tiling ended, with how many went back.
    public init(strip: URL, options: TileOptions = TileOptions(), stopped: @escaping (Stopped) -> Void) {
        self.strip = strip
        self.options = options
        self.stopped = stopped
    }

    public var isTiling: Bool { session != nil }
    public var windowCount: Int { session?.tiler.tiled.count ?? 0 }
    /// Windows put back at the last start, left moved by a Makiniri that
    /// ended without restoring them.
    public private(set) var recoveredCount = 0

    /// Start tiling. Returns why it could not, or nil once windows moved.
    public func start(trusted: Bool) -> String? {
        let ended: (Stopped) -> Void = { [weak self] how in self?.end(how) }
        FrontApp.watch()
        switch TileApp.prepare(options, areas: Screens.areas, strip: strip, trusted: trusted, floating: floatingApps,
                               ended: ended) {
        case .failure(let refusal):
            return refusal.description
        case .success(let session):
            self.session = session
            recoveredCount = session.recovered.restored
            warning = PreviewApp.warning(taken: Hotkeys.register(session.handle))
            let drags = Dragging(tiler: session.tiler)
            let mouse = MouseTap(handler: drags.handle)
            warning += MouseTap.warning(active: mouse.isActive)
            (self.drags, self.mouse) = (drags, mouse)
            poll = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            windows.watch(Set(TileApp.targets(options)))
            session.onKeys = keys.toggle
            session.onOverview = { [weak self] in self?.toggleOverview() }
            overview.onPick = { [weak session] id in _ = session?.tiler.perform("focus \(id)") }
            if !guided {
                keys.show(for: 4)
                guided = true
            }
            session.tiler.onLayout = laidOut
            laidOut(session.tiler.layout)
            scroll = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: scrolled)
            observe()
            return nil
        }
    }

    private func observe() {
        let center = NSWorkspace.shared.notificationCenter
        watchers = Self.appEvents.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        }
        let screens = NSApplication.didChangeScreenParametersNotification
        screenWatch = NotificationCenter.default.addObserver(forName: screens, object: nil,
                                                             queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysChanged() }
        }
    }

    /// Displays came or went: every window goes back, then tiling starts
    /// again on the displays there are now. Tiling stops, and says why,
    /// only if it cannot start again.
    func displaysChanged() {
        guard let session else { return }
        let restored = session.tiler.restoreAll()
        teardown()
        if let refusal = start(trusted: true) {
            stopped(Stopped(restored: restored, reason: refusal))
        }
    }

    /// Refresh the strip, then watch whichever apps are running now.
    func tick() {
        session?.tick()
        if isTiling { windows.watch(Set(TileApp.targets(options))) }
    }

    /// Show the overview of every workspace, or close it.
    func toggleOverview() {
        guard !overview.isShown, let tiler = session?.tiler, case .success(let places) = tiler.places() else {
            return overview.hide()
        }
        overview.show(places.map { place in
            let app = tiler.tiled[place.id].flatMap { NSRunningApplication(processIdentifier: $0.pid) }
            return OverviewItem(place: place, app: app?.localizedName, icon: app?.icon)
        })
    }

    /// Show the key guide for a few seconds.
    public func showKeys() {
        keys.show(for: 6)
    }

    /// Put every window back and stop.
    public func stop() {
        session?.quit()
    }

    /// Bring back every window more than half off screen; how many moved.
    public func rescue() -> Int {
        TileApp.rescue(options).restored
    }

    /// An app switch, launch or quit refreshes at once; the poll catches
    /// the rest (a new window in a running app).
    static let appEvents: [Notification.Name] = [NSWorkspace.didActivateApplicationNotification,
                                                 NSWorkspace.didLaunchApplicationNotification,
                                                 NSWorkspace.didTerminateApplicationNotification]

    /// A sideways swipe with Option-Command held scrolls the strip.
    private(set) lazy var scrolled: (NSEvent) -> Void = { [unowned self] event in
        if let action = gesture.feed(Scroll(event)) { session?.handle(action) }
    }

    private func laidOut(_ layout: TileLayout) {
        ring.show(around: layout.focusedFrame, primaryHeight: Screens.primaryHeight)
        tabBars.show(layout.tabs, primaryHeight: Screens.primaryHeight)
        onLayout?(layout)
    }

    private func end(_ how: Stopped) {
        teardown()
        stopped(how)
    }

    private func teardown() {
        poll?.invalidate()
        poll = nil
        scroll.map(NSEvent.removeMonitor)
        scroll = nil
        windows.stopAll()
        mouse?.stop()
        (mouse, drags) = (nil, nil)
        watchers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        watchers = []
        screenWatch.map(NotificationCenter.default.removeObserver)
        screenWatch = nil
        Hotkeys.unregister()
        session = nil
        keys.hide()
        overview.hide()
        laidOut(TileLayout())
    }
}

/// The displays in AX coordinates (top-left origin, F55).
@MainActor
enum Screens {
    /// The main display's usable area.
    static var area: CGRect {
        viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
    }

    /// Every display's usable area, left to right: where windows are tiled.
    static var areas: [CGRect] {
        let primary = NSScreen.screens.first?.frame
        return ordered(NSScreen.screens.map { viewport(visible: $0.visibleFrame, primary: primary) })
    }

    /// Displays left to right, then top to bottom.
    static func ordered(_ displays: [CGRect]) -> [CGRect] {
        displays.sorted { ($0.minX, $0.minY) < ($1.minX, $1.minY) }
    }

    /// The primary display's height: AX and Cocoa coordinates flip on it.
    static var primaryHeight: CGFloat {
        CGDisplayBounds(CGMainDisplayID()).height
    }

    /// Every display's whole frame.
    static var all: [CGRect] {
        let primary = NSScreen.screens.first?.frame
        return NSScreen.screens.map { viewport(visible: $0.frame, primary: primary) }
    }
}
