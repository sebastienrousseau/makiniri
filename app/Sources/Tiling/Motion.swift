// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The glide that carries tiled windows to their new frames.

import AppKit
import ApplicationServices

/// A glide: each window's position eased from where it is shown to where
/// it goes, its new size set at the first write, and only when it changes
/// (an app may relay itself out on any resize, even to the same size: so
/// once at most, never every frame, and never on a scroll or a swap).
/// Where a window is drawn follows the monotonic clock, not a count of
/// ticks: a late or early tick, or a display's refresh rate, changes how
/// often it is moved, never where it is put.
@MainActor
final class Motion {
    struct Move {
        let element: AXUIElement
        let from: CGRect
        let target: CGRect
    }

    /// How a glide puts a window: at a frame (its first write), then at a
    /// point. The tiler's executor in the app (`Tiler.glideWriter`); a
    /// recorder in tests.
    struct Writer {
        var place: (AXUIElement, CGRect) -> Void
        var move: (AXUIElement, CGPoint) -> Void
    }

    static let duration: TimeInterval = 0.16
    /// How long this glide takes: `duration`, times niri's slowdown.
    let length: TimeInterval
    private(set) var moves: [Move]
    private let budget: TimeInterval
    private let clock: () -> UInt64
    private let writer: Writer
    private let began: UInt64
    /// How far through its length the glide is, from 0 to 1.
    private(set) var progress = 0.0
    private var written = false
    private var timer: Timer?

    /// - Parameters:
    ///   - rate: ticks a second, the display's refresh rate; nil when the
    ///     caller ticks it (tests).
    ///   - clock: monotonic nanoseconds.
    init(_ moves: [Move], budget: TimeInterval, length: TimeInterval = Motion.duration,
         rate: Double? = Motion.refreshRate(), clock: @escaping () -> UInt64 = Motion.now,
         writer: Writer) {
        self.moves = moves
        self.budget = budget
        self.length = length
        self.clock = clock
        self.writer = writer
        began = clock()
        tick()
        guard progress < 1, let rate else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1 / rate, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    var isRunning: Bool { timer != nil }

    /// Monotonic nanoseconds, as the rest of the session counts them.
    nonisolated static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

    /// The fastest refresh among the displays, and never under 60.
    static func refreshRate() -> Double {
        Double(NSScreen.screens.reduce(60) { max($0, $1.maximumFramesPerSecond) })
    }

    /// Where `element` is shown now, if this glide moves it.
    func shown(_ element: AXUIElement) -> CGRect? {
        moves.first { CFEqual($0.element, element) }.map { Self.frame(of: $0, at: progress) }
    }

    /// Stop moving `element`; the rest glide on.
    func drop(_ element: AXUIElement) {
        moves.removeAll { CFEqual($0.element, element) }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Ease out: fast first, settling at the end.
    static func eased(_ progress: Double) -> Double {
        1 - pow(1 - min(max(progress, 0), 1), 3)
    }

    /// Where `move` is drawn `progress` of the way through: on the curve,
    /// at its new size.
    static func frame(of move: Move, at progress: Double) -> CGRect {
        let eased = eased(progress)
        let x = move.from.minX + (move.target.minX - move.from.minX) * eased
        let y = move.from.minY + (move.target.minY - move.from.minY) * eased
        return CGRect(x: x, y: y, width: move.target.width, height: move.target.height)
    }

    /// Move every window to where the curve has it now; past the end, or
    /// slower than `budget`, put them all at their targets and stop.
    func tick() {
        let now = clock()
        progress = length > 0 ? min(Double(now &- began) / 1e9 / length, 1) : 1
        for move in moves {
            let rect = Self.frame(of: move, at: progress)
            if written || move.from.size == move.target.size {
                writer.move(move.element, rect.origin)
            } else {
                writer.place(move.element, rect)
            }
        }
        written = true
        if Double(clock() &- now) / 1e9 > budget { // every size is set by now
            moves.forEach { writer.move($0.element, $0.target.origin) }
            progress = 1
        }
        if progress >= 1 { stop() }
    }
}
