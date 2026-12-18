// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! niri's column actions beyond focus and move: centre the focused
//! column, go to either end of the strip, and step a column's width.

use super::{Strip, Width, WindowId};

/// The narrowest share a width step leaves a column, as `share` allows.
const MIN_SHARE: f64 = 0.05;

/// niri's default preset window heights, as shares of the column.
const HEIGHTS: [f64; 3] = [1.0 / 3.0, 0.5, 2.0 / 3.0];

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

    /// niri's switch-preset-window-height: give the focused window the
    /// next preset share of its column's height; the other rows share
    /// the rest. A window alone in its column changes nothing.
    pub fn cycle_height(&mut self) {
        let Some(column) = self.columns.get(self.focus) else {
            return;
        };
        let rows = column.windows.len();
        let now = column.weights[column.active] / column.weights.iter().sum::<f64>();
        let next = HEIGHTS.iter().copied().find(|h| *h > now + 1e-9).unwrap_or(HEIGHTS[0]);
        let room = self.row_height(1) - self.gap * super::count(rows - 1);
        let window = column.windows[column.active];
        self.set_height(window, next * room);
    }

    /// niri's reset-window-height: every row in the focused column the
    /// same height again.
    pub fn reset_heights(&mut self) {
        if let Some(column) = self.columns.get_mut(self.focus) {
            column.weights = vec![1.0; column.windows.len()];
        }
    }

    /// Each tabbed column of more than one window, as its window shown,
    /// how many tabs it has and the shown one's place, from 0.
    pub fn tab_bars(&self) -> impl Iterator<Item = (WindowId, usize, usize)> + '_ {
        let tabbed = self.columns.iter().filter(|c| c.tabbed && c.windows.len() > 1);
        tabbed.map(|c| (c.windows[c.active], c.windows.len(), c.active))
    }

    /// Every window with its column's place from 0, column by column,
    /// top to bottom: what the overview draws.
    pub fn places(&self) -> impl Iterator<Item = (usize, WindowId)> + '_ {
        let columns = self.columns.iter().enumerate();
        columns.flat_map(|(at, c)| c.windows.iter().map(move |w| (at, *w)))
    }

    fn take_at_focus(&mut self) -> Option<super::Column> {
        (!self.columns.is_empty()).then(|| self.columns.remove(self.focus))
    }
}
