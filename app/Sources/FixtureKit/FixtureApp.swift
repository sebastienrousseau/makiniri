// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A fixture app: one window showing its name and generation, controlled
// over its socket. It holds no user data, so tests may move it freely.

import AppKit
import Darwin

@MainActor
public final class FixtureApp: NSObject, NSApplicationDelegate {
    private var state: FixtureState
    private var window: NSWindow?
    private let label = NSTextField(labelWithString: "")

    public static func run(_ name: FixtureName) -> Never {
        let app = NSApplication.shared
        let fixture = FixtureApp(name: name)
        app.delegate = fixture
        app.setActivationPolicy(.regular)
        app.run()
        exit(0)
    }

    init(name: FixtureName) {
        state = FixtureState(name: name)
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let offset = 120.0 + 140.0 * Double(FixtureName.allCases.firstIndex(of: state.name) ?? 0)
        let window = NSWindow(
            contentRect: NSRect(x: offset, y: 240, width: 400, height: 260),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Makiniri Fixture \(state.name.rawValue)"
        // Keep the window object after a close: AppKit otherwise frees a
        // window made in code when it closes, while `self.window` still
        // points at it, and the next `frame` request crashes (SIGSEGV).
        window.isReleasedWhenClosed = false
        label.font = .systemFont(ofSize: 18)
        window.contentView = label
        window.makeKeyAndOrderFront(nil)
        self.window = window
        render()
        serve()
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
        case .frame: return frameText()
        case .quit:
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return "bye"
        }
    }

    private func frameText() -> String {
        guard let window, window.isVisible else { return "closed" }
        let frame = window.frame
        return "\(Int(frame.minX)) \(Int(frame.minY)) \(Int(frame.width)) \(Int(frame.height))"
    }

    private func render() {
        label.stringValue = state.label
    }

    private func serve() {
        guard let fd = LineSocket.listen(at: state.name.socketPath) else {
            label.stringValue = "control socket unavailable"
            return
        }
        Thread.detachNewThread { [weak self] in
            while true {
                let client = accept(fd, nil, nil)
                guard client >= 0 else { continue }
                let line = LineSocket.readLine(client) ?? ""
                let reply = DispatchQueue.main.sync {
                    MainActor.assumeIsolated { self?.reply(to: line) ?? "gone" }
                }
                LineSocket.write(client, reply + "\n")
                close(client)
            }
        }
    }

    private func reply(to line: String) -> String {
        FixtureCommand.parse(line).map(handle) ?? "error unknown command"
    }
}
