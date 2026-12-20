// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The glide that carries tiled windows to their new frames.

import AppKit
import ApplicationServices

/// A glide: each window's position eased from where it is shown to where
/// it goes, its new size set at the first step (an app relays itself out
/// once, not every frame).
@MainActor
final class Motion {
    struct Move {
        let element: AXUIElement
        let from: CGRect
        let target: CGRect
    }

    static let duration: TimeInterval = 0.16
    static let steps = 10
    /// How long this glide takes: `duration`, times niri's slowdown.
    let length: TimeInterval
    private(set) var moves: [Move]
    private let budget: TimeInterval
    private(set) var step = 0
    private var timer: Timer?

    init(_ moves: [Move], budget: TimeInterval, length: TimeInterval = Motion.duration) {
        self.moves = moves
        self.budget = budget
        self.length = length
        advance()
        guard step < Self.steps else { return }
        let interval = length / Double(Self.steps)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
    }

    var isRunning: Bool { timer != nil }

    /// Where `element` is shown now, if this glide moves it.
    func shown(_ element: AXUIElement) -> CGRect? {
        moves.first { CFEqual($0.element, element) }.map { frame(of: $0, at: step) }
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

    private func frame(of move: Move, at step: Int) -> CGRect {
        let eased = Self.eased(Double(step) / Double(Self.steps))
        let x = move.from.minX + (move.target.minX - move.from.minX) * eased
        let y = move.from.minY + (move.target.minY - move.from.minY) * eased
        return CGRect(x: x, y: y, width: move.target.width, height: move.target.height)
    }

    private func advance() {
        let started = Date()
        step += 1
        for move in moves {
            let rect = frame(of: move, at: step)
            if step == 1 {
                AXWindows.place(move.element, at: rect)
            } else {
                AXWindows.move(move.element, to: rect.origin)
            }
        }
        if Date().timeIntervalSince(started) > budget {
            step = Self.steps
            moves.forEach { AXWindows.place($0.element, at: $0.target) }
        }
        if step >= Self.steps { stop() }
    }
}
