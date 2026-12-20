// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Tiling as Makiniri runs it, from the menu or the command line (D17):
// the scrolling strip over real windows on every display, driven by the
// apps' Accessibility notifications, with a slow poll as a backstop
// (P1.4). Stopping, quitting, Control-C and a model failure all put
// every window back where it was found.

import AppKit

/// A running tiler: shortcuts and the poll end here.
@MainActor
final class TileSession {
    let tiler: Tiler
    private let ended: (Stopped) -> Void
    /// What was put back before tiling began, from a session that ended
    /// without restoring.
    var recovered = Recovery.Outcome()
    /// niri's focus-follows-mouse and warp-mouse-to-focus.
    lazy var pointer = Pointer(tiler: tiler)
    /// `Makiniri msg` replies by request id (ControlRequest.swift).
    var replies = Replies()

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
        case .floatFocus: tiler.switchFloatingFocus()
        case .scratchpad: tiler.toggleScratchpad()
        default:
            action.command.map { _ = tiler.perform($0) }
            pointer.focusMoved()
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

    /// End tiling, leaving every window where it is but the hidden ones,
    /// which come back on screen (plan P1.14, "Release all").
    func release() {
        let shown = tiler.releaseAll()
        print("Makiniri: released the windows; brought \(shown) hidden ones on screen")
        ended(Stopped(restored: shown, reason: nil, released: true))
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
    var options: TileOptions
    private let stopped: (Stopped) -> Void
    private(set) var session: TileSession?
    private var poll: Timer?
    /// How often the backstop poll runs: notifications do the work.
    static let backstop: TimeInterval = 2
    private var scroll: Any?
    /// `Makiniri msg`'s socket, while tiling.
    private(set) var control: Control?
    private var moves: Any?
    private(set) var mouse: MouseTap?
    private(set) var drags: Dragging?
    private var watchers: [NSObjectProtocol] = []
    private var screenWatch: NSObjectProtocol?
    /// How long the displays stay put before the layout follows them.
    static let settle: TimeInterval = 0.5
    private(set) var settling: Timer?
    private(set) lazy var windows = WindowWatch { [weak self] in self?.tick() }
    private var gesture = ScrollGesture()
    let ring = FocusRing()
    /// While another Desktop slides in (see `desktopChanged`).
    var landing: Timer?
    /// One of Makiniri's own windows (Settings, the welcome) is in front.
    var ownWindowInFront: () -> Bool = { NSApplication.shared.isActive }
    let tabBars = TabIndicator()
    let overview = OverviewPanel()
    /// Presentation mode (P1.17): no app name drawn on screen.
    public var presenting: Bool {
        get { overview.iconsOnly }
        set { overview.iconsOnly = newValue }
    }
    let keys = KeyOverlay()
    private var guided = false

    /// Told every new layout while tiling, and an empty one when it stops.
    public var onLayout: ((TileLayout) -> Void)?
    /// With `--latency`: times each moved window until it shows at its
    /// frame (P0.2); `shownPlaced` is the frames it was last told.
    var onScreen: OnScreen?
    private var shownPlaced: [Int: CGRect] = [:]

    /// Apps whose windows are never tiled, by bundle ID.
    public var floatingApps: Set<String> = [] {
        didSet { _ = session?.tiler.floatApps(floatingApps) }
    }

    /// Each app's width rule, by bundle ID (`AppWidths`): for windows
    /// that join the strip from now on.
    public var appWidths: [String: Double] = [:] {
        didSet { session?.tiler.widths = appWidths }
    }

    /// niri's layout behaviour options; a change applies at once.
    public var behaviour = Behaviour() {
        didSet { session?.adopt(behaviour) }
    }

    /// Set `app`'s width rule, or clear it with nil; its windows held now
    /// take the new width at once.
    public func setWidth(_ share: Double?, for app: String) {
        appWidths[app] = share
        if let share { _ = session?.tiler.resize(app: app, share: share) }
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
    /// Said once, as the menu next opens: an app whose window could no
    /// longer be moved, and so left the layout (P1.10).
    private(set) var notice: String?

    /// The notice, once: it is cleared as it is read.
    public func takeNotice() -> String? {
        defer { notice = nil }
        return notice
    }

    /// `strip` is the model's executable; `stopped` runs once every window
    /// is back, however tiling ended, with how many went back.
    public init(strip: URL, options: TileOptions = TileOptions(), stopped: @escaping (Stopped) -> Void) {
        self.strip = strip
        self.options = options
        self.stopped = stopped
    }

    public var isTiling: Bool { session != nil }
    public var windowCount: Int { session?.tiler.tiled.count ?? 0 }
    /// The processes this layout may tile.
    var targets: [pid_t] { TileApp.targets(options) }
    /// Windows put back at the last start, left moved by a Makiniri that
    /// ended without restoring them.
    public private(set) var recoveredCount = 0
    /// Records recovery could not match to one window, for the person to
    /// choose (plan P1.14).
    public internal(set) var choices: [RecoveryChoice] = []

    /// Start tiling. Returns why it could not, or nil once windows moved.
    public func start(trusted: Bool) -> String? {
        let ended: (Stopped) -> Void = { [weak self] how in self?.end(how) }
        FrontApp.watch()
        switch TileApp.prepare(options, areas: Screens.keyed, strip: strip, trusted: trusted, floating: floatingApps,
                               widths: appWidths, ended: ended) {
        case .failure(let refusal):
            return refusal.description
        case .success(let session):
            self.session = session
            session.adopt(behaviour)
            recoveredCount = session.recovered.restored
            choices = session.recovered.choices
            listen(session)
            poll = Timer.scheduledTimer(withTimeInterval: Self.backstop, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            follow()
            session.onKeys = keys.toggle
            session.onOverview = { [weak self] in self?.toggleOverview() }
            overview.onPick = { [weak session] id in _ = session?.tiler.perform("focus \(id)") }
            if !guided {
                keys.show(for: 4)
                guided = true
            }
            let path = options.control ?? Control.path(state: options.state,
                                                         environment: ProcessInfo.processInfo.environment)
            control = Control(path: path) { line in session.answer(line) } // stopped before the session goes
            session.tiler.onLayout = laidOut
            laidOut(session.tiler.layout)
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
        let desktop = NSWorkspace.activeSpaceDidChangeNotification
        watchers.append(center.addObserver(forName: desktop, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.desktopChanged() }
        })
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            watchers.append(NotificationCenter.default.addObserver(forName: name, object: nil,
                                                                   queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.showRing() }
            })
        }
        let screens = NSApplication.didChangeScreenParametersNotification
        screenWatch = NotificationCenter.default.addObserver(forName: screens, object: nil,
                                                             queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysChanged() }
        }
    }

    /// Displays came or went. macOS sends this several times while a
    /// display wakes or a lid closes, so the layout follows once they have
    /// stayed put for `settle` seconds.
    func displaysChanged() {
        guard session != nil else { return }
        settling?.invalidate()
        settling = Timer.scheduledTimer(withTimeInterval: Self.settle, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.rearrange() }
        }
    }

    /// Follow the displays there are now (plan P1.16, F19): each keeps
    /// its workspaces, and a display gone lends its workspaces to the
    /// first until it returns. If the model refuses, every window goes
    /// back and tiling starts again; tiling stops, and says why, only if
    /// it cannot.
    func rearrange(_ keyed: [DisplayArea] = Screens.keyed) {
        settling = nil
        guard let session, case .failure = session.tiler.rearrange(keyed) else { return }
        let restored = session.tiler.restoreAll()
        teardown()
        if let refusal = start(trusted: true) {
            stopped(Stopped(restored: restored, reason: refusal))
        }
    }

    /// Refresh the strip, then watch whichever apps are running now.
    func tick() {
        session?.tick()
        if let tiler = session?.tiler, !tiler.stuck.isEmpty {
            let names = tiler.stuck.map { AppName.of($0, app: RealWindows.app(of: $0)) }.sorted()
            notice = "Management paused for \(names.joined(separator: ", "))"
            tiler.stuck = []
        }
        if isTiling { follow() }
    }

    /// Take the shortcuts, the drag and the swipe; what is already held
    /// by another process is said in `warning`.
    private func listen(_ session: TileSession) {
        warning = PreviewApp.warning(taken: Hotkeys.register(session.handle))
        let drags = Dragging(tiler: session.tiler)
        let mouse = MouseTap(handler: drags.handle)
        warning += MouseTap.warning(active: mouse.isActive)
        (self.drags, self.mouse) = (drags, mouse)
        scroll = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: scrolled)
        moves = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: pointed)
    }

    /// Give the shortcuts, the drag and the swipe back to the apps.
    private func deafen() {
        [scroll, moves].compactMap(\.self).forEach(NSEvent.removeMonitor)
        (scroll, moves) = (nil, nil)
        mouse?.stop()
        (mouse, drags) = (nil, nil)
        Hotkeys.unregister()
    }

    /// Watch the apps whose windows may be tiled.
    private func follow() {
        windows.watch(Set(TileApp.targets(options)))
    }

    /// Show the overview of every workspace, or close it.
    func toggleOverview() {
        guard !overview.isShown, let tiler = session?.tiler, case .success(let places) = tiler.places() else {
            return overview.hide()
        }
        overview.show(places.map { place in
            let app = tiler.tiled[place.id].flatMap { NSRunningApplication(processIdentifier: $0.pid) }
            return OverviewItem(place: place, app: app?.localizedName, icon: app?.icon)
        }, focused: tiler.focus)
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
        let outcome = TileApp.rescue(options)
        choices += outcome.choices
        return outcome.restored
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

    /// The pointer moved, in any app: focus follows it when asked.
    private(set) lazy var pointed: (NSEvent) -> Void = { [unowned self] _ in session?.pointer.moved() }

    private func laidOut(_ layout: TileLayout) {
        if let onScreen, let tiler = session?.tiler {
            let moved = OnScreen.moved(tiler.placed, from: shownPlaced, pids: tiler.tiled.mapValues(\.pid),
                                       within: tiler.displays)
            onScreen.expect(moved.targets, moving: moved.apps)
            shownPlaced = tiler.placed
        }
        showRing(layout.focusedFrame)
        tabBars.show(layout.tabs, primaryHeight: Screens.primaryHeight)
        onLayout?(layout)
        control?.publish(TileSession.event(layout, focused: session?.tiler.focus,
                                           revision: session?.tiler.written))
    }

    private func end(_ how: Stopped) {
        teardown()
        options.only = [] // a trial ends with its session
        stopped(how)
    }

    private func teardown() {
        control?.stop()
        control = nil
        poll?.invalidate()
        poll = nil
        settling?.invalidate()
        settling = nil
        deafen()
        windows.stopAll()
        watchers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        watchers = []
        screenWatch.map(NotificationCenter.default.removeObserver)
        screenWatch = nil
        session = nil
        keys.hide()
        overview.hide()
        laidOut(TileLayout())
    }
}

/// Getting back to work while tiling (plan P1.14): release and undo.
extension TilingController {
    /// Stop tiling and leave every window where it is; hidden ones come
    /// back on screen.
    public func releaseAll() {
        session?.release()
    }

    /// Take back the last change to the layout.
    public func undo() {
        session?.handle(.undo)
    }
}

/// The recovery chooser: which window a record was, when several could be.
extension TilingController {
    /// Ring the window, as the person points at it.
    public func highlight(_ choice: Int, window: Int) {
        let frame = choices[choice].windows[window]
        ring.show(around: AXWindows.frame(of: frame), primaryHeight: Screens.primaryHeight)
    }

    /// The window was this record's: it goes back where it was before
    /// tiling, now or when tiling stops.
    public func choose(_ choice: Int, window: Int) {
        let picked = choices.remove(at: choice)
        let element = picked.windows[window]
        if let tiler = session?.tiler {
            if case .failure(let error) = tiler.adopt(element, original: picked.original) {
                warning = error.description
            }
        } else {
            AXWindows.place(element, at: picked.original)
        }
        unring()
    }

    /// Leave the record's windows where they are.
    public func dismiss(_ choice: Int) {
        choices.remove(at: choice)
        unring()
    }

    /// The ring back around the focused window, or gone.
    public func unring() {
        let focused = session?.tiler.layout.focusedFrame
        ring.show(around: focused, primaryHeight: Screens.primaryHeight)
    }
}

/// An app's name, as people see it.
enum AppName {
    /// The app's name as the Dock gives it, or `app` (its bundle ID)
    /// once it has quit.
    static func of(_ pid: pid_t, app: String) -> String {
        NSRunningApplication(processIdentifier: pid)?.localizedName ?? app
    }
}
