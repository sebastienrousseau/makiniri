// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A fixture app: one window showing its name and generation, controlled
// over its socket. It holds no user data, so tests may move it freely.

import AppKit
import Darwin

@MainActor
public final class FixtureApp: NSObject, NSApplicationDelegate {
    private var state: FixtureState
    private let window: FixtureWindow
    private var extra: [FixtureWindow] = []
    /// The sheet shown on the window, if any (P0.7).
    private var sheet: NSWindow?
    private let label = NSTextField(labelWithString: "")

    /// Run the fixture until it is told to quit or its window closes.
    public static func run(_ name: FixtureName) {
        let app = NSApplication.shared
        let fixture = FixtureApp(name: name)
        app.delegate = fixture
        app.setActivationPolicy(.regular)
        app.run()
    }

    init(name: FixtureName) {
        state = FixtureState(name: name)
        let offset = 120.0 + 140.0 * Double(FixtureName.allCases.prefix { $0 != name }.count)
        window = FixtureWindow(
            contentRect: NSRect(x: offset, y: 240, width: 400, height: 260),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Makiniri Fixture \(name.rawValue)"
        // Keep the window object after a close: AppKit otherwise frees a
        // window made in code when it closes, and a `frame` request
        // arriving before the app quits would touch it (SIGSEGV).
        window.isReleasedWhenClosed = false
        label.font = .systemFont(ofSize: 18)
        window.contentView = label
        render()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        guard let fd = LineSocket.listen(at: state.name.socketPath) else {
            FileHandle.standardError.write(Data("fixture \(state.name.rawValue): control socket unavailable\n".utf8))
            exit(3)
        }
        window.makeKeyAndOrderFront(nil)
        serve(fd)
    }

    /// A fixture without a window is useless to a test: closing it quits.
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func handle(_ command: FixtureCommand) -> String {
        switch command {
        case .ping: return "pong \(state.name.rawValue)"
        case .pid: return String(getpid())
        case .generation: return String(state.generation)
        case .show(let show):
            return display(show)
        case .frame, .key: return command == .frame ? frameText() : keyText()
        case .quit:
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return "bye"
        case .window, .close:
            return windows(open: command == .window)
        case .front:
            window.orderFrontRegardless()
            return "front"
        case .stall(let milliseconds):
            DispatchQueue.main.async { usleep(UInt32(milliseconds) * 1000) }
            return "stalling \(milliseconds)"
        case .limit(let limit):
            return constrain(limit)
        }
    }

    /// Open one more window, or close the oldest extra one; how many
    /// windows there are then.
    func windows(open: Bool) -> String {
        if open {
            let more = FixtureWindow(contentRect: window.frame.offsetBy(dx: 40, dy: -40),
                                     styleMask: window.styleMask, backing: .buffered, defer: false)
            more.title = "\(window.title) \(extra.count + 2)"
            more.isReleasedWhenClosed = false
            more.rejectsWrites = window.rejectsWrites
            more.lateBy = window.lateBy
            more.step = window.step
            more.refusesKey = window.refusesKey
            more.makeKeyAndOrderFront(nil)
            extra.append(more)
        } else if !extra.isEmpty {
            extra.removeFirst().close()
        }
        return String(extra.count + 1)
    }

    /// Width limits and rejected writes (P0.7).
    func constrain(_ limit: FixtureLimit) -> String {
        switch limit {
        case .minWidth(let points):
            window.minSize = NSSize(width: Double(points), height: window.minSize.height)
            return "minwidth \(points)"
        case .maxWidth(let points):
            window.maxSize = NSSize(width: Double(points), height: window.maxSize.height)
            return "maxwidth \(points)"
        case .reject(let rejecting):
            ([window] + extra).forEach { $0.rejectsWrites = rejecting }
            return "reject \(rejecting ? "on" : "off")"
        case .late(let milliseconds):
            ([window] + extra).forEach { $0.lateBy = milliseconds }
            return "late \(milliseconds)"
        case .step(let points):
            ([window] + extra).forEach { $0.step = points }
            return "step \(points)"
        case .noKey(let refusing):
            ([window] + extra).forEach { $0.refusesKey = refusing }
            // The window last key stays the app's key window, even while
            // the app is inactive, and activation brings it back: ordering
            // it out gives that up.
            for refuser in ([window] + extra) where refusing {
                refuser.orderOut(nil)
                refuser.orderFront(nil)
            }
            return "nokey \(refusing ? "on" : "off")"
        }
    }

    /// What the window shows (P0.7): a redraw now or later, a sheet, and
    /// whether other apps may capture it.
    func display(_ show: FixtureShow) -> String {
        switch show {
        case .redraw(let milliseconds):
            guard milliseconds > 0 else { return redrawn() }
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(milliseconds)) { _ = self.redrawn() }
            return "redrawing \(milliseconds)"
        case .sheet(let showing):
            if showing, sheet == nil {
                let shown = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 120),
                                     styleMask: [.titled], backing: .buffered, defer: false)
                window.beginSheet(shown)
                sheet = shown
            } else if !showing, let shown = sheet {
                window.endSheet(shown)
                sheet = nil
            }
            return "sheet \(showing ? "on" : "off")"
        case .confidential(let hidden):
            ([window] + extra).forEach { $0.sharingType = hidden ? .none : .readOnly }
            return "confidential \(hidden ? "on" : "off")"
        }
    }

    /// Redraw with a new generation; the generation.
    private func redrawn() -> String {
        state.redraw()
        render()
        return String(state.generation)
    }

    /// The reply to one request; an unreadable one is an unknown command.
    func reply(to line: String?) -> String {
        line.flatMap(FixtureCommand.parse).map(handle) ?? "error unknown command"
    }

    /// Where a keystroke to this app would go, as the app itself sees it.
    private func keyText() -> String {
        guard NSApp.isActive, let frame = NSApp.keyWindow?.frame else { return "inactive" }
        return "key \(Int(frame.minX)) \(Int(frame.minY)) \(Int(frame.width)) \(Int(frame.height))"
    }

    private func frameText() -> String {
        let frame = window.frame
        return "\(Int(frame.minX)) \(Int(frame.minY)) \(Int(frame.width)) \(Int(frame.height))"
    }

    private func render() {
        label.stringValue = state.label
    }

    /// One client at a time, each answered on the main thread. A failed
    /// accept reads nothing and gets the unknown-command reply, which
    /// goes nowhere; the loop carries on.
    private func serve(_ fd: Int32) {
        Thread.detachNewThread { [self] in
            while true {
                let client = accept(fd, nil, nil)
                LineSocket.bound(client)
                let line = LineSocket.readLine(client)
                let reply = DispatchQueue.main.sync { MainActor.assumeIsolated { self.reply(to: line) } }
                LineSocket.write(client, reply + "\n")
                close(client)
            }
        }
    }
}

/// A fixture window that can refuse Accessibility moves and resizes, so
/// a test sees the typed refusal a real app's window can give (P0.7).
/// AppKit asks the window whether it answers the legacy position and
/// size setters before writing them; while rejecting, it does not, and
/// the write fails with AXError -25200. Nothing private is called.
final class FixtureWindow: NSWindow {
    /// Set on the main thread by a socket request; read by AppKit, which
    /// answers Accessibility requests on the main thread too.
    nonisolated(unsafe) var rejectsWrites = false

    nonisolated static let setters: Set<String> = [
        "accessibilitySetPositionAttribute:", "accessibilityIsPositionAttributeSettable",
        "accessibilitySetSizeAttribute:", "accessibilityIsSizeAttributeSettable"
    ]

    /// Milliseconds before a new frame is taken (P0.7 late geometry).
    nonisolated(unsafe) var lateBy = 0
    /// The step sizes are taken in, rounding down; 0 for any (P0.7).
    nonisolated(unsafe) var step = 0
    /// Whether the window refuses to become key (P0.7 focus refusal).
    nonisolated(unsafe) var refusesKey = false

    override var canBecomeKey: Bool {
        !refusesKey && super.canBecomeKey
    }

    override func setFrame(_ frame: NSRect, display flag: Bool) {
        let taken = Self.stepped(frame, by: step)
        guard lateBy > 0 else { return super.setFrame(taken, display: flag) }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(lateBy)) {
            super.setFrame(taken, display: flag)
        }
    }

    /// `frame` with its size rounded down to whole steps, its top edge
    /// kept where it was asked to be (AppKit's origin is bottom-left).
    nonisolated static func stepped(_ frame: NSRect, by step: Int) -> NSRect {
        guard step > 0 else { return frame }
        let unit = CGFloat(step)
        let size = NSSize(width: max(unit, (frame.width / unit).rounded(.down) * unit),
                          height: max(unit, (frame.height / unit).rounded(.down) * unit))
        return NSRect(x: frame.minX, y: frame.maxY - size.height, width: size.width, height: size.height)
    }

    override func responds(to selector: Selector?) -> Bool {
        let refused = rejectsWrites && selector.map { Self.setters.contains(NSStringFromSelector($0)) } == true
        return !refused && super.responds(to: selector)
    }
}
