// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! niri's column actions beyond focus and move: centre the focused
//! column, go to either end of the strip, and step a column's width.

use super::{EPSILON, Extent, Strip, Width, WindowId};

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
        let now = share_of(column.width, gap, room + gap);
        column.width = Width::Proportion((now + delta).clamp(MIN_SHARE, 1.0));
        column.extent = Extent::Own;
        self.reveal_focus();
    }

    /// niri's switch-preset-column-width-back: the preset before the
    /// focused column's width, round from the first to the last.
    pub fn cycle_width_back(&mut self, presets: &Presets) {
        let Some(column) = self.columns.get_mut(self.focus) else {
            return;
        };
        let now = share_of(column.width, self.gap, self.viewport.w);
        column.width = Width::Proportion(presets.after(now, false));
        column.extent = Extent::Own;
        self.reveal_focus();
    }

    /// niri's expand-column-to-available-width: the focused column takes
    /// the room the other columns wholly on screen leave, and they all
    /// show. The focused column is always among them (`check`).
    pub fn expand_to_available_width(&mut self) {
        let Some((start, end)) = self.visible() else {
            return;
        };
        let points = self.column_width(&self.columns[self.focus]) + self.viewport.w - (end - start);
        let share = (points + self.gap) / (self.viewport.w - self.gap);
        let column = &mut self.columns[self.focus];
        column.width = Width::Proportion(share.min(1.0));
        column.extent = Extent::Own;
        self.view_x = start;
    }

    /// niri's center-visible-columns: the columns wholly on screen, as a
    /// group, in the middle of the viewport.
    pub fn center_visible_columns(&mut self) {
        if let Some((start, end)) = self.visible() {
            self.view_x = (start + end - self.viewport.w) / 2.0;
        }
    }

    /// niri's move-window-up and down: the focused window changes place
    /// with the one above or below it in its column, keeping its height.
    pub fn move_window(&mut self, up: bool) {
        let Some(column) = self.columns.get_mut(self.focus) else {
            return;
        };
        let to = if up {
            column.active.checked_sub(1)
        } else {
            Some(column.active + 1).filter(|row| *row < column.windows.len())
        };
        if let Some(to) = to {
            column.windows.swap(column.active, to);
            column.weights.swap(column.active, to);
            column.active = to;
        }
    }

    /// Where the columns wholly on screen start and end, gaps included,
    /// in strip coordinates. They are always side by side.
    fn visible(&self) -> Option<(f64, f64)> {
        let (low, high) = (self.view_x - EPSILON, self.view_x + self.viewport.w + EPSILON);
        let mut start = 0.0;
        let mut found = None;
        for column in &self.columns {
            let end = start + self.column_width(column) + 2.0 * self.gap;
            if start >= low && end <= high {
                found = Some((found.map_or(start, |(from, _)| from), end));
            }
            start = end - self.gap;
        }
        found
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
    /// next of `presets`, as a share of its column's height; the other
    /// rows share the rest. A window alone in its column changes nothing.
    pub fn cycle_height(&mut self, presets: &Presets) {
        let Some(column) = self.columns.get(self.focus) else {
            return;
        };
        let rows = column.windows.len();
        let now = column.weights[column.active] / column.weights.iter().sum::<f64>();
        let room = self.row_height(1) - self.gap * super::count(rows - 1);
        // A preset the other rows' least height kept from being met
        // exactly (a whole column leaves each other row a point) counts
        // as met, so the next press moves on from it.
        let met = presets.shares().iter().copied().find(|p| (p - now).abs() * room < 2.0);
        let next = presets.after(met.unwrap_or(now), true);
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

/// `width` as a share of a viewport `viewport` wide, gaps included: a
/// dragged width too.
pub(super) fn share_of(width: Width, gap: f64, viewport: f64) -> f64 {
    match width {
        Width::Proportion(share) => share,
        Width::Fixed(points) => (points + gap) / (viewport - gap),
    }
}

/// The widths `cycle-width` steps through, as shares of the screen,
/// narrowest first: niri's `preset-column-widths`; or the heights
/// `cycle-height` steps through, as shares of the column, niri's
/// `preset-window-heights`. Fixed-size, so a layout carrying them stays
/// cheap to copy.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Presets {
    shares: [f64; Presets::MAX],
    count: usize,
}

impl Default for Presets {
    /// niri's thirds and half, with quarters.
    fn default() -> Self {
        Self::new(&[0.25, 1.0 / 3.0, 0.5, 2.0 / 3.0, 0.75]).unwrap_or(Self {
            shares: [0.5; Self::MAX],
            count: 1,
        })
    }
}

impl Presets {
    /// The most presets kept.
    pub const MAX: usize = 12;

    /// niri's default window heights: thirds and half.
    #[must_use]
    pub fn heights() -> Self {
        Self::new(&[1.0 / 3.0, 0.5, 2.0 / 3.0]).unwrap_or_default()
    }

    /// `shares`, narrowest first, each once; None unless there are 1 to
    /// [`Presets::MAX`], each from 0.05 to 1.
    #[must_use]
    pub fn new(shares: &[f64]) -> Option<Self> {
        let valid = (1..=Self::MAX).contains(&shares.len()) && shares.iter().all(|s| (MIN_SHARE..=1.0).contains(s));
        if !valid {
            return None;
        }
        let mut sorted = shares.to_vec();
        sorted.sort_by(f64::total_cmp);
        sorted.dedup_by(|a, b| (*a - *b).abs() < 1e-9);
        let mut presets = Self {
            shares: [0.0; Self::MAX],
            count: sorted.len(),
        };
        presets.shares[..sorted.len()].copy_from_slice(&sorted);
        Some(presets)
    }

    /// The shares, narrowest first.
    #[must_use]
    pub fn shares(&self) -> &[f64] {
        &self.shares[..self.count]
    }

    /// The preset after `now` (`forward`) or before it, round from one
    /// end to the other.
    #[must_use]
    pub fn after(&self, now: f64, forward: bool) -> f64 {
        let all = self.shares();
        if forward {
            all.iter().copied().find(|p| *p > now + 1e-9).unwrap_or(all[0])
        } else {
            all.iter()
                .rev()
                .copied()
                .find(|p| *p < now - 1e-9)
                .unwrap_or(all[all.len() - 1])
        }
    }
}
