// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// `Makiniri msg REQUEST`, as `niri msg`: one request to the running
// Makiniri's socket, each reply line printed. `event-stream` prints a
// line at every layout change until Makiniri stops tiling.

import Darwin
import FixtureKit
import Foundation

enum ControlClient {
    static let usage = """
        usage: Makiniri msg REQUEST
          action NAME [ARGS]  run an action, as a key would (`Makiniri --help`
                              lists the keys; niri's names for the app's own:
                              toggle-window-floating, toggle-overview,
                              switch-focus-between-floating-and-tiling,
                              show-hotkey-overlay, quit)
          windows             every tiled window: window ID APP DISPLAY
                              WORKSPACE COLUMN FOCUSED (counted from 1)
          focused-window      the focused window, the same way
          workspaces          workspace SHOWN COUNT, on the focused display
          event-stream        a line at every layout change: layout FOCUSED
                              WORKSPACE WORKSPACES COLUMN COLUMNS

        """

    /// Send `words` as one request to the socket at `path`, giving each
    /// reply line to `output`. 0, or 1 when Makiniri is not answering or
    /// says no.
    static func send(_ words: [String], to path: String, output: (String) -> Void) -> Int32 {
        guard !words.isEmpty else {
            output(usage)
            return 2
        }
        guard let fd = LineSocket.connect(to: path) else {
            output("error Makiniri is not tiling (no socket at \(path))")
            return 1
        }
        defer { close(fd) }
        let request = words.joined(separator: " ")
        if request == "event-stream" { wait(fd) }
        LineSocket.write(fd, request + "\n")
        var status: Int32 = 0
        read(fd) { line in
            if line.hasPrefix("error") { status = 1 }
            output(line)
        }
        return status
    }

    /// No bound on reads: an event stream may be quiet for hours.
    private static func wait(_ fd: Int32) {
        var forever = timeval()
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &forever, socklen_t(MemoryLayout<timeval>.size))
    }

    /// Each line until `end` or the connection closes.
    private static func read(_ fd: Int32, _ line: (String) -> Void) {
        var pending = [UInt8]()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = Darwin.read(fd, &buffer, buffer.count), count > 0 {
            pending += buffer[0..<count]
            while let end = pending.firstIndex(of: UInt8(ascii: "\n")) {
                let text = String(bytes: pending[..<end], encoding: .utf8)
                pending.removeSubrange(...end)
                if text == "end" { return }
                text.map(line) // Makiniri writes UTF-8; anything else is not its reply
            }
        }
    }
}
