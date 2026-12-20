// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// When the focus ring is drawn: not while a Desktop slides in, then at
// once as the sign that this Desktop is tiled too; never over
// Makiniri's own windows.

import AppKit

extension TilingController {
    /// About how long macOS takes to slide another Desktop in.
    static let landingTime: TimeInterval = 0.4

    /// Ring `frame` (by default the focused window's), unless a Desktop
    /// is still sliding in or one of Makiniri's own windows is in front.
    func showRing(_ frame: CGRect? = nil) {
        let focused = frame ?? session?.tiler.layout.focusedFrame
        let hidden = landing != nil || ownWindowInFront()
        ring.show(around: hidden ? nil : focused, primaryHeight: Screens.primaryHeight)
    }

    /// macOS shows another Desktop: the windows of the one left are set
    /// aside at once, and the new one's are tiled. The ring left with the
    /// old Desktop (it belongs to the Desktop it was drawn on); it is
    /// drawn on this one once it has landed.
    func desktopChanged() {
        ring.window.orderOut(nil)
        session?.tiler.desktopChanged = true
        tick()
        landing?.invalidate()
        landing = Timer.scheduledTimer(withTimeInterval: Self.landingTime, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.landed() }
        }
    }

    /// The person changed a shortcut: while tiling, the chords are taken
    /// again at once (when not, there are none to take). Returns the
    /// actions another app holds the chord of.
    public func shortcutsChanged() -> [StripAction] {
        Hotkeys.reload()
    }

    /// Let the chords go while the person types a new one.
    public func pauseShortcuts() {
        Hotkeys.pause()
    }

    /// The Desktop has landed: look at its windows again, and ring the
    /// focused one.
    func landed() {
        landing = nil
        tick()
        showRing()
    }
}
