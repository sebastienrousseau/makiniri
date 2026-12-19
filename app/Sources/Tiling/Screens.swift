// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The displays as tiling sees them: usable areas in AX coordinates, left
// to right, each with the system's number for it.

import AppKit

/// One display: the system's number for it and its usable area.
public struct DisplayArea: Equatable, Sendable {
    public var key: UInt64
    public var area: CGRect

    public init(key: UInt64, area: CGRect) {
        self.key = key
        self.area = area
    }
}

/// The displays in AX coordinates (top-left origin, F55).
@MainActor
enum Screens {
    /// The main display's usable area.
    static var area: CGRect {
        viewport(visible: NSScreen.main?.visibleFrame, primary: NSScreen.screens.first?.frame)
    }

    /// Every display's usable area, left to right: where windows are tiled.
    static var areas: [CGRect] {
        keyed.map(\.area)
    }

    /// Every display's usable area with the system's number for it, left
    /// to right: the number names a display across display changes (plan
    /// P1.16).
    static var keyed: [DisplayArea] {
        let primary = NSScreen.screens.first?.frame
        let all = NSScreen.screens.enumerated().map { index, screen in
            DisplayArea(key: key(screen.deviceDescription, index: index),
                        area: viewport(visible: screen.visibleFrame, primary: primary))
        }
        return ordered(all)
    }

    /// A display's number from its device description. One with none is
    /// named by its place in the list, past every number a display can
    /// have (they are 32 bits), so it never takes another's.
    static func key(_ description: [NSDeviceDescriptionKey: Any], index: Int) -> UInt64 {
        let number = description[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return number.map(\.uint64Value) ?? (1 << 32) + UInt64(index)
    }

    /// Displays left to right, then top to bottom.
    static func ordered(_ displays: [DisplayArea]) -> [DisplayArea] {
        displays.sorted { ($0.area.minX, $0.area.minY) < ($1.area.minX, $1.area.minY) }
    }

    /// The primary display's height: AX and Cocoa coordinates flip on it.
    static var primaryHeight: CGFloat {
        CGDisplayBounds(CGMainDisplayID()).height
    }

    /// Every display's whole frame.
    static var all: [CGRect] {
        let primary = NSScreen.screens.first?.frame
        return NSScreen.screens.map { viewport(visible: $0.frame, primary: primary) }
    }
}
