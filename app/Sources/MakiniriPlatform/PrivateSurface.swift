// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The private API inventory (plan P0.4, F32). 0.0.1 calls no private
// symbol: it only looks up whether each one is present, which runs none
// of its code. Building with -DMAKINIRI_NO_PRIVATE_SYMBOLS removes even the
// lookup; CI builds that way so every feature has a public baseline.

import Darwin

/// The state of one private surface on this machine and build.
public enum SurfaceState: Equatable, Sendable {
    case absent
    case unverified
    case verified(build: String)
    case permissionLimited
    case failed(reason: String)
    case userDisabled
    /// Built without private symbols: never looked up.
    case compiledOut

    public var label: String {
        switch self {
        case .absent: "absent"
        case .unverified: "present, unverified"
        case .verified(let build): "verified on \(build)"
        case .permissionLimited: "permission-limited"
        case .failed(let reason): "failed: \(reason)"
        case .userDisabled: "disabled by the user"
        case .compiledOut: "compiled out"
        }
    }
}

/// A private symbol Makiniri may use later, and the public baseline that
/// works without it.
public struct PrivateSurface: Sendable {
    public let symbol: String
    public let purpose: String
    public let baseline: String
}

public enum PrivateSurfaces {
    public static let all: [PrivateSurface] = [
        PrivateSurface(symbol: "_AXUIElementGetWindow", purpose: "AX element to window id",
                       baseline: "process-scoped AX identity"),
        PrivateSurface(symbol: "SLSMainConnectionID", purpose: "window server queries",
                       baseline: "bounded AX observation with dirty flags"),
        PrivateSurface(symbol: "SLSCopyManagedDisplaySpaces", purpose: "Space reads",
                       baseline: "manage only what is identified on the active desktop"),
        PrivateSurface(symbol: "SLSDisableUpdate", purpose: "update suppression",
                       baseline: "none needed: removed from startup and the baseline"),
    ]

    /// Each surface's state, observed without calling it.
    public static func inventory() -> [(PrivateSurface, SurfaceState)] {
        all.map { ($0, state(of: $0.symbol)) }
    }

    static func state(of symbol: String) -> SurfaceState {
        #if MAKINIRI_NO_PRIVATE_SYMBOLS
            return .compiledOut
        #else
            let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
            return dlsym(defaultHandle, symbol) == nil ? .absent : .unverified
        #endif
    }
}
