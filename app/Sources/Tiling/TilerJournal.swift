// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The tiler's side of the recovery journal (plan P1.14): every window it
// holds is written down before any of them moves.

import CoreGraphics

extension Tiler {
    /// Write down, before anything moves, where each window held was and
    /// where it may be now. No record, no move.
    func record(_ going: [Int: CGRect]) -> Result<Void, StripError> {
        guard let journal else { return .success(()) }
        let entries = tiled.sorted { $0.key < $1.key }.map { id, window in
            Journal.Entry(pid: window.pid, started: window.started, app: window.app, original: window.original,
                          places: [placed[id], going[id]].compactMap { $0 })
        }
        do {
            try journal.record(Journal(windows: entries))
            return .success(())
        } catch {
            return .failure(.journal(error.localizedDescription))
        }
    }
}
