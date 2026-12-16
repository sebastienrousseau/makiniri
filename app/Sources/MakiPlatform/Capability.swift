// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The capability model (plan P1.10, F16, F50). Access is tracked per app,
// never as one process-wide yes or no: macOS 27.3 lets a person allow
// control of chosen apps only. Unknown is a state, not a failure.

import ApplicationServices

/// What Makiniri may do with one app's windows, as last observed.
public enum Access: String, Sendable, CaseIterable {
    /// Windows can be read.
    case allowed
    /// The system refused access (permission missing or limited).
    case denied
    /// The app answered too slowly or ambiguously to tell.
    case unknown
    /// The app exposes no accessible windows (not an AX app).
    case unavailable
}

/// One app's observed capability, with the raw evidence behind it.
public struct AppCapability: Sendable, Equatable {
    public let pid: pid_t
    public let name: String
    public let bundleID: String?
    public let access: Access
    public let windows: Int
    /// The raw `AXError` value, kept so a baseline records what the
    /// system said, not only how Makiniri read it.
    public let axError: Int32

    public init(pid: pid_t, name: String, bundleID: String?, access: Access, windows: Int, axError: Int32) {
        self.pid = pid
        self.name = name
        self.bundleID = bundleID
        self.access = access
        self.windows = windows
        self.axError = axError
    }
}

public enum Capabilities {
    /// How one read's result maps to access. An empty window list
    /// (`noValue`) is still access; a timeout is unknown, never denied.
    public static func access(for error: AXError) -> Access {
        switch error {
        case .success, .noValue:
            return .allowed
        case .apiDisabled:
            return .denied
        case .notImplemented, .attributeUnsupported:
            return .unavailable
        default:
            return .unknown
        }
    }
}
