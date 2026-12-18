// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! niri's column actions beyond focus and move: centre the focused
//! column, go to either end of the strip, and step a column's width.

use super::{Strip, Width, WindowId};

/// The narrowest share a width step leaves a column, as `share` allows.
const MIN_SHARE: f64 = 0.05;

impl Strip {
    /// niri's center-column: move the camera so the focused column sits
    /// in the middle of the viewport, even when that shows space before
    /// the first column.
    pub fn center_column(&mut self) {
        let Some(column) = self.columns.get(self.focus) else {
            return;
        };
        let start: f64 = self.columns[..self.focus]
            .iter()
            .map(|c| self.column_width(c) + self.gap)
            .sum();
        let middle = start + self.gap + self.column_width(column) / 2.0;
        self.view_x = middle - self.viewport.w / 2.0;
    }

    /// Focus the first column.
    pub fn focus_first(&mut self) {
        self.focus = 0;
        self.reveal_focus();
    }

    /// Focus the last column.
    pub fn focus_last(&mut self) {
        self.focus = self.columns.len().saturating_sub(1);
        self.reveal_focus();
    }

    /// Move the focused column to the start of the strip; focus follows.
    pub fn move_first(&mut self) {
        if let Some(column) = self.take_at_focus() {
            self.columns.insert(0, column);
            self.focus = 0;
        }
        self.reveal_focus();
    }

    /// Move the focused column to the end of the strip; focus follows.
    pub fn move_last(&mut self) {
        if let Some(column) = self.take_at_focus() {
            self.columns.push(column);
            self.focus = self.columns.len() - 1;
        }
        self.reveal_focus();
    }

    /// niri's set-column-width "+10%": add `delta` (a share of the
    /// viewport, negative to narrow) to the focused column's width, kept
    /// between a twentieth and the whole viewport. A dragged width steps
    /// from where it is; a full-width column leaves full width.
    pub fn grow_width(&mut self, delta: f64) {
        let (gap, room) = (self.gap, self.viewport.w - self.gap);
        let Some(column) = self.columns.get_mut(self.focus) else {
            return;
        };
        let now = match column.width {
            Width::Proportion(share) => share,
            Width::Fixed(points) => (points + gap) / room,
        };
        column.width = Width::Proportion((now + delta).clamp(MIN_SHARE, 1.0));
        column.full = false;
        self.reveal_focus();
    }

    /// niri's toggle-column-tabbed-display: the focused column shows
    /// only its active window, full height, and the others wait out of
    /// sight; again, every row shows.
    pub fn toggle_tabbed(&mut self) {
        if let Some(column) = self.columns.get_mut(self.focus) {
            column.tabbed = !column.tabbed;
        }
    }

    /// The windows a tabbed column keeps out of sight.
    pub fn tabbed_away(&self) -> impl Iterator<Item = WindowId> + '_ {
        self.columns.iter().filter(|c| c.tabbed).flat_map(|c| {
            let rows = c.windows.iter().enumerate();
            rows.filter(move |(row, _)| *row != c.active).map(|(_, w)| *w)
        })
    }

    fn take_at_focus(&mut self) -> Option<super::Column> {
        (!self.columns.is_empty()).then(|| self.columns.remove(self.focus))
    }
}
