// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Which real windows the tiler manages. Only standard windows that can be
// moved and resized: dialogs, sheets, panels, minimised and full-screen
// windows are left where they are. Reads roles and flags, never titles.

import AppKit
import ApplicationServices

/// What decides whether a window is tiled, read once per pass.
struct WindowTraits: Equatable {
    var role: String?
    var subrole: String?
    var minimized: Bool
    var fullScreen: Bool
    var movable: Bool
    var resizable: Bool
    /// False when the app did not answer one of the reads in time: the
    /// traits then say nothing about the window (P1.11).
    var answered = true

    /// A standard window on screen: the kind the layout would hold.
    var shown: Bool {
        role == kAXWindowRole && subrole == kAXStandardWindowSubrole && !minimized && !fullScreen
    }

    var tileable: Bool {
        shown && movable && resizable
    }
}

/// A running app, as the tiler chooses among them.
struct RunningApp {
    let pid: pid_t
    let bundleID: String?
    let regular: Bool
}

/// A window the tiler may manage, with its frame when it was found, and
/// when its process started (`RealWindows.started`).
struct Candidate {
    let pid: pid_t
    let started: UInt64
    let element: AXUIElement
    let frame: CGRect
}

enum RealWindows {
    /// The tileable windows of these processes whose centre lies in `area`
    /// (AX coordinates), in process order, then front to back.
    static func candidates(pids: [pid_t], within area: CGRect) -> [Candidate] {
        pids.flatMap { pid -> [Candidate] in
            let since = started(pid)
            return AXWindows.windows(of: pid).compactMap { element in
                guard traits(of: element).tileable, let frame = AXWindows.frame(of: element),
                      area.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
                return Candidate(pid: pid, started: since, element: element, frame: frame)
            }
        }
    }

    /// When process `pid` started, in microseconds since 1970: with the
    /// pid, it names one process, where a pid alone may name a later one
    /// given the same number. 0 when it cannot be read (gone, or another
    /// user's), and then the pid alone is compared.
    static func started(_ pid: pid_t) -> UInt64 {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return 0 }
        return info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
    }

    static func traits(of element: AXUIElement) -> WindowTraits {
        var answered = true
        let read = { (attribute: String) -> CFTypeRef? in
            var value: CFTypeRef?
            let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
            answered = answered && error != .cannotComplete
            return value
        }
        let settable = { (attribute: String) -> Bool in
            var settable = DarwinBoolean(false)
            let error = AXUIElementIsAttributeSettable(element, attribute as CFString, &settable)
            answered = answered && error != .cannotComplete
            return settable.boolValue
        }
        var traits = WindowTraits(
            role: read(kAXRoleAttribute) as? String,
            subrole: read(kAXSubroleAttribute) as? String,
            minimized: read(kAXMinimizedAttribute) as? Bool == true,
            fullScreen: read("AXFullScreen") as? Bool == true,
            movable: settable(kAXPositionAttribute),
            resizable: settable(kAXSizeAttribute)
        )
        traits.answered = answered
        return traits
    }

    /// A process's bundle ID, or "-": how journals and listings name an
    /// app, never by a window title (F33).
    static func app(of pid: pid_t) -> String {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "-"
    }

    /// The regular apps to tile: every app with a Dock icon, except this
    /// process and the bundle identifiers excluded.
    static func pids(of apps: [RunningApp], excluding: [String]) -> [pid_t] {
        apps.filter { $0.regular && $0.pid != getpid() && !excluding.contains($0.bundleID ?? "") }.map(\.pid)
    }

    /// The processes among `pids` whose app is one of `only`; all of them
    /// when `only` is empty.
    static func keep(_ pids: [pid_t], of apps: [RunningApp], only: [String]) -> [pid_t] {
        guard !only.isEmpty else { return pids }
        let chosen = Set(apps.filter { only.contains($0.bundleID ?? "") }.map(\.pid))
        return pids.filter(chosen.contains)
    }

    static func runningApps() -> [RunningApp] {
        NSWorkspace.shared.runningApplications.map {
            RunningApp(
                pid: $0.processIdentifier, bundleID: $0.bundleIdentifier, regular: $0.activationPolicy == .regular
            )
        }
    }

}
