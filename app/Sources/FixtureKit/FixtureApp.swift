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
        case .redraw:
            state.redraw()
            render()
            return String(state.generation)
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
        }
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

    override func setFrame(_ frame: NSRect, display flag: Bool) {
        guard lateBy > 0 else { return super.setFrame(frame, display: flag) }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(lateBy)) {
            super.setFrame(frame, display: flag)
        }
    }

    override func responds(to selector: Selector?) -> Bool {
        let refused = rejectsWrites && selector.map { Self.setters.contains(NSStringFromSelector($0)) } == true
        return !refused && super.responds(to: selector)
    }
}
