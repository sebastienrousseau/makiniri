// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! What a layout of several strips needs from one: whether a window is
//! in it, whether the focus is at an end, and moving a whole column (its
//! windows, width and row heights) from one strip to another.

use super::{Column, Rect, Strip, WindowId};

impl Strip {
    /// The area the strip fills.
    #[must_use]
    pub fn viewport(&self) -> Rect {
        self.viewport
    }

    /// The gap around columns.
    #[must_use]
    pub fn gap(&self) -> f64 {
        self.gap
    }

    /// Whether `window` is in this strip.
    #[must_use]
    pub fn contains(&self, window: WindowId) -> bool {
        self.locate(window).is_some()
    }

    /// Every window, column by column, top to bottom.
    pub fn ids(&self) -> impl Iterator<Item = WindowId> + '_ {
        self.columns.iter().flat_map(|c| c.windows.iter().copied())
    }

    /// Whether the focus is on the first column (`left`) or the last; an
    /// empty strip is at both ends.
    #[must_use]
    pub fn at_end(&self, left: bool) -> bool {
        if left {
            self.focus == 0
        } else {
            self.focus + 1 >= self.columns.len()
        }
    }

    /// Whether this strip can hold `other`'s focused column with every row
    /// at least a point tall; true when `other` has no column.
    pub(crate) fn holds_focused(&self, other: &Strip) -> bool {
        other
            .columns
            .get(other.focus)
            .is_none_or(|c| self.row_height(c.windows.len()) >= 1.0)
    }

    /// Take the focused column out; the focus moves to the column that
    /// takes its place, or the one left of it at the end.
    pub(crate) fn take_focused(&mut self) -> Option<Column> {
        if self.columns.is_empty() {
            return None;
        }
        let column = self.columns.remove(self.focus);
        self.focus = self.focus.min(self.columns.len().saturating_sub(1));
        self.reveal_focus();
        Some(column)
    }

    /// Put a column in right of the focus, as `open` does, and focus it.
    pub(crate) fn put(&mut self, column: Column) {
        let at = if self.columns.is_empty() { 0 } else { self.focus + 1 };
        self.columns.insert(at, column);
        self.focus = at;
        self.reveal_focus();
    }
}
