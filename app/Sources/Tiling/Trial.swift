// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The trial of the first five minutes (plan P1.10): tile the windows of
// a few chosen apps and leave every other window where it is, then take
// in every app without starting again, or stop and have all of them put
// back.

import AppKit

extension TilingController {
    /// In a trial: tiling only the chosen apps' windows.
    public var isTrial: Bool { isTiling && !options.only.isEmpty }

    /// Tile only the windows of `apps` (bundle IDs). Why it could not, or
    /// nil once their windows moved.
    public func tryLayout(with apps: [String], trusted: Bool) -> String? {
        guard !isTiling, !apps.isEmpty else { return "Choose an app to try the layout with" }
        options.only = apps
        let refusal = start(trusted: trusted)
        if refusal != nil { options.only = [] }
        return refusal
    }

    /// End the trial by taking in every app's windows; those already
    /// tiled stay in the layout.
    public func tileEveryApp() {
        guard isTrial, let session else { return }
        options.only = []
        session.tiler.discover = TileApp.discovery(options)
        tick()
    }
}
