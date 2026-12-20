// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! niri's actions that reach past the strip's end or back in time:
//! focus-window-previous, which goes back to the window focused before
//! (the session notes each change of focus an action makes), and
//! move-column-left-or-to-monitor-left, which moves the column on to
//! the display beside once it is at the end.

use super::Layout;
use crate::WindowId;

impl Layout {
    /// An action moved the focus off `was`: remember it, for
    /// `focus-previous`.
    pub fn note_focus(&mut self, was: Option<WindowId>) {
        if was.is_some() && was != self.focused() {
            self.before = was;
        }
    }

    /// niri's focus-window-previous: focus the window focused before
    /// this one, wherever it is now; nothing once it has closed.
    pub fn focus_previous(&mut self) {
        if let Some(window) = self.before {
            self.focus(window); // a window closed since is not found: nothing
        }
    }

    /// niri's move-column-left-or-to-monitor-left: move the column, or at
    /// the strip's end, to the display beside.
    pub fn move_or_to_display(&mut self, left: bool) {
        match self.current().at_end(left) {
            true => self.move_to_display(left),
            false if left => self.current_mut().move_left(),
            false => self.current_mut().move_right(),
        }
    }
}
