// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The macOS setting "Displays have separate Spaces", read and explained
// (plan P1.10): it decides whether each display keeps its own strip.

import AppKit

public enum Spaces {
    /// Whether each display has its own Spaces, as macOS says now.
    @MainActor public static var separate: Bool { NSScreen.screensHaveSeparateSpaces }

    /// The menu line for the setting, and what it means for the strip.
    public static func note(separate: Bool) -> (title: String, help: String) {
        if separate {
            return ("Displays Have Separate Spaces: On",
                    "Each display keeps its own strip, as each output does in niri.")
        }
        return ("Displays Have Separate Spaces: Off",
                "macOS treats every display as one Space, so a column scrolled past a display's edge "
                    + "can show on the next display. Turn it on in System Settings, Desktop & Dock, then log out.")
    }
}
