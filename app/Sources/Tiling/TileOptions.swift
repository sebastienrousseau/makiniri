// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What tiling is asked to do, and why it did not start or stopped.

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
    /// Where to write a trace of the commands sent to the layout model,
    /// to replay (P1.11): window numbers and sizes, never titles.
    public var record: URL?
    /// Print, at the end of `--tile`, how long each app took to answer
    /// frame writes.
    public var latency = false
    /// A trial's apps, by bundle ID (P1.10): only their windows are tiled.
    /// Empty means every app.
    public var only: [String] = []
    /// The IPC socket (`Makiniri msg`); nil for MAKINIRI_SOCKET, else
    /// `control.sock` in `state`.
    public var control: String?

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
    /// Released rather than put back: windows stay where tiling left
    /// them, and `restored` counts the hidden ones brought on screen.
    public var released = false
}
