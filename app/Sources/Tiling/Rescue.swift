// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Rescue: bring back every window that is more than half off screen. It
// needs no record of what the tiler did, so it works after a crash, a
// forced quit or a power cut (plan P1.14 builds the full journal).

import CoreGraphics

enum Rescue {
    /// How much of `frame` lies on the screens, from 0 to 1. Screens do
    /// not overlap, so their shares add up.
    static func visibleFraction(of frame: CGRect, on screens: [CGRect]) -> Double {
        let area = frame.width * frame.height
        guard area > 0 else { return 0 }
        let seen = screens.reduce(0.0) { sum, screen in
            let part = frame.intersection(screen)
            return sum + part.width * part.height
        }
        return min(1, seen / area)
    }

    /// Where a lost window goes: its own size, at most the area's, centred.
    static func rescued(_ frame: CGRect, into area: CGRect) -> CGRect {
        let width = min(frame.width, area.width)
        let height = min(frame.height, area.height)
        return CGRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
    }

    /// Move every window more than half off screen into `area`. Returns
    /// how many moved.
    static func run(_ windows: [Candidate], screens: [CGRect], into area: CGRect) -> Int {
        let lost = windows.filter { visibleFraction(of: $0.frame, on: screens) < 0.5 }
        lost.forEach { AXWindows.place($0.element, at: rescued($0.frame, into: area)) }
        return lost.count
    }
}
