// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Where each app stands with the layout (plan P1.10, F16): managed,
// floated by the person, or outside it, with the reason. macOS 27.3 can
// allow control of chosen apps only, so a refusal is told per app, and a
// slow answer is never taken for a refusal. Read once when the person
// opens the menu, never on a timer, so a refusing app is not asked over
// and over. Names apps and counts windows, never titles (F33).

import AppKit
import ApplicationServices
import MakiniriPlatform

/// One app's standing with the layout, from one read.
public enum Coverage: Equatable, Sendable {
    /// Its windows are in the layout.
    case managed(windows: Int)
    /// The person chose to float it (Always Float).
    case floating
    /// It has windows, and none can be both moved and resized.
    case immovable
    /// macOS does not let Makiniri control it.
    case denied
    /// It did not answer in time: not a refusal.
    case notAnswering

    /// The standing one read gives; nil when there is nothing to say (no
    /// window shown, or an app with no accessible windows at all).
    static func of(access: Access, shown: Int, tileable: Int, floating: Bool) -> Coverage? {
        switch access {
        case .denied: return .denied
        case .unknown: return .notAnswering
        case .unavailable: return nil
        case .allowed:
            guard shown > 0 else { return nil }
            if floating { return .floating }
            return tileable > 0 ? .managed(windows: tileable) : .immovable
        }
    }
}

/// An app's standing, as the menu says it.
public struct AppCoverage: Equatable, Sendable {
    public let name: String
    public let coverage: Coverage

    public var line: String {
        switch coverage {
        case .managed(let count): return "\(name) is managed (\(count) window\(count == 1 ? "" : "s"))"
        case .floating: return "\(name) floats, as you chose"
        case .immovable: return "\(name) is outside this layout: its windows cannot be moved"
        case .denied: return "\(name) is outside this layout: macOS does not let Makiniri control it"
        case .notAnswering: return "\(name) is not answering; Makiniri will look again next time"
        }
    }
}

extension TilingController {
    /// Each app's standing with the layout, read now, in name order;
    /// none when not tiling.
    public func coverage() -> [AppCoverage] {
        guard isTiling else { return [] }
        return targets.compactMap { pid in
            let (error, windows) = Self.windows(of: pid)
            let traits = windows.map(RealWindows.traits(of:)).filter(\.shown)
            let app = RealWindows.app(of: pid)
            return Coverage.of(access: Capabilities.access(for: error), shown: traits.count,
                               tileable: traits.filter(\.tileable).count, floating: floatingApps.contains(app))
                .map { AppCoverage(name: FoundWindow.name(of: pid, app: app), coverage: $0) }
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// An app's windows, with what the read said.
    private static func windows(of pid: pid_t) -> (AXError, [AXUIElement]) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, AXWindows.timeout)
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        return (error, value as? [AXUIElement] ?? [])
    }
}
