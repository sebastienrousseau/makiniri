// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip: columns, focus and camera. A column holds one or more
//! windows stacked top to bottom, sharing its height equally, as niri's
//! columns do.

/// A window, identified by the platform. Opaque to the model.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct WindowId(pub u32);

/// A rectangle in logical points, top-left origin (the AX convention, F55).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Rect {
    /// Left edge.
    pub x: f64,
    /// Top edge.
    pub y: f64,
    /// Width.
    pub w: f64,
    /// Height.
    pub h: f64,
}

/// A column's width, as niri sizes it: a share of the viewport.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Width {
    /// A share of the viewport width, gaps included.
    Proportion(f64),
    /// A width in points: one the person dragged, or the one an app
    /// insists on.
    Fixed(f64),
}

/// The largest coordinate, size or gap a checked viewport may have.
pub(crate) const MAX_POINTS: f64 = 1_000_000.0;

/// Tolerance for comparing positions, in points.
const EPSILON: f64 = 1e-6;

/// A row or column count as a float; at most `MAX_WINDOWS`, so exact.
fn count(n: usize) -> f64 {
    f64::from(u32::try_from(n).unwrap_or(u32::MAX))
}

fn finite_positive(r: &Rect) -> bool {
    [r.x, r.y, r.w, r.h].iter().all(|v| v.is_finite()) && r.w > 0.0 && r.h > 0.0
}

/// The width presets cycled by `cycle_width`: niri's thirds and half,
/// with quarters.
const PRESETS: [f64; 5] = [0.25, 1.0 / 3.0, 0.5, 2.0 / 3.0, 0.75];

#[derive(Clone, Debug)]
pub(crate) struct Column {
    /// Top to bottom; never empty.
    windows: Vec<WindowId>,
    /// The window focused when this column is.
    active: usize,
    width: Width,
    /// Full width, as niri's maximize-column; `width` is kept to return to.
    full: bool,
    /// Each window's share of the column's height, in `windows` order:
    /// equal until a row is resized, and equal again when a window joins.
    weights: Vec<f64>,
}

/// One workspace on one display.
#[derive(Clone, Debug)]
pub struct Strip {
    viewport: Rect,
    gap: f64,
    columns: Vec<Column>,
    focus: usize,
    view_x: f64,
}

impl Strip {
    /// An empty strip filling `viewport`, with `gap` points around columns.
    #[must_use]
    pub fn new(viewport: Rect, gap: f64) -> Self {
        Self {
            viewport,
            gap,
            columns: Vec::new(),
            focus: 0,
            view_x: 0.0,
        }
    }

    /// A strip for a viewport that came from outside the process: every
    /// value finite and within a million points, the gap not negative,
    /// and room for a column between the gaps.
    ///
    /// # Errors
    ///
    /// Which of those the viewport breaks.
    pub fn checked(viewport: Rect, gap: f64) -> Result<Self, String> {
        let values = [viewport.x, viewport.y, viewport.w, viewport.h, gap];
        if !values.iter().all(|v| v.is_finite()) {
            return Err("viewport must be finite".into());
        }
        if values.iter().any(|v| v.abs() > MAX_POINTS) {
            return Err(format!("viewport values must be within {MAX_POINTS} points"));
        }
        if gap < 0.0 {
            return Err("gap must be at least 0".into());
        }
        if viewport.w <= 2.0 * gap + 1.0 || viewport.h <= 2.0 * gap + 1.0 {
            return Err("viewport too small for its gaps".into());
        }
        Ok(Self::new(viewport, gap))
    }

    /// How many windows the strip holds, across its columns.
    #[must_use]
    pub fn windows(&self) -> usize {
        self.columns.iter().map(|c| c.windows.len()).sum()
    }

    /// How many columns the strip holds.
    #[must_use]
    pub fn len(&self) -> usize {
        self.columns.len()
    }

    /// Whether the strip has no columns.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.columns.is_empty()
    }

    /// Check the model's invariants: every frame finite and positive, the
    /// focus on a column, and the
    /// focused column fully on screen whenever it fits.
    ///
    /// # Errors
    ///
    /// The first invariant that does not hold.
    pub fn check(&self) -> Result<(), String> {
        if self.columns.is_empty() {
            return if self.focus == 0 {
                Ok(())
            } else {
                Err(format!("focus {} on an empty strip", self.focus))
            };
        }
        if self.focus >= self.columns.len() {
            return Err(format!("focus {} past {} columns", self.focus, self.columns.len()));
        }
        let frames = self.frames();
        if let Some((id, r)) = frames.iter().find(|(_, r)| !finite_positive(r)) {
            return Err(format!("window {} has frame {r:?}", id.0));
        }
        let focused = self.focused();
        let shown = frames.iter().find(|(id, _)| Some(*id) == focused);
        shown.map_or(Ok(()), |(_, r)| self.check_focus_visible(*r))
    }

    fn check_focus_visible(&self, f: Rect) -> Result<(), String> {
        let fits = f.w + 2.0 * self.gap <= self.viewport.w;
        let left = self.viewport.x + self.gap;
        let right = self.viewport.x + self.viewport.w - self.gap;
        if fits && (f.x < left - EPSILON || f.x + f.w > right + EPSILON) {
            return Err(format!("focused frame {f:?} is off screen"));
        }
        Ok(())
    }

    /// The focused window, if any.
    #[must_use]
    pub fn focused(&self) -> Option<WindowId> {
        self.columns.get(self.focus).map(|c| c.windows[c.active])
    }

    /// Open `window` in a new column right of the focused one, half wide,
    /// and focus it. No other column changes size (invariant 1).
    pub fn open(&mut self, window: WindowId) {
        if self.index_of(window).is_some() {
            return;
        }
        let at = if self.columns.is_empty() { 0 } else { self.focus + 1 };
        self.columns.insert(
            at,
            Column {
                windows: vec![window],
                active: 0,
                width: Width::Proportion(0.5),
                full: false,
                weights: vec![1.0],
            },
        );
        self.focus = at;
        self.reveal_focus();
    }

    /// Close `window`. A column left of the focus shifts the camera with
    /// it, so the focused column stays where it was on screen (invariant 2).
    /// A window that shares its column leaves it, and the windows below
    /// move up.
    pub fn close(&mut self, window: WindowId) {
        let Some((at, row)) = self.locate(window) else { return };
        let column = &mut self.columns[at];
        if column.windows.len() > 1 {
            column.windows.remove(row);
            column.weights.remove(row);
            if row < column.active || column.active == column.windows.len() {
                column.active -= 1;
            }
            return;
        }
        let removed = self.column_width(&self.columns[at]) + self.gap;
        self.columns.remove(at);
        if at < self.focus {
            self.focus -= 1;
            self.view_x -= removed;
        } else if at == self.focus && self.focus > 0 && self.focus == self.columns.len() {
            self.focus -= 1;
        }
        self.reveal_focus();
    }

    /// Focus `window` and its column, as when the user clicks it; an
    /// unknown window changes nothing.
    pub fn focus(&mut self, window: WindowId) {
        if let Some((at, row)) = self.locate(window) {
            self.focus = at;
            self.columns[at].active = row;
            self.reveal_focus();
        }
    }

    /// Focus the window above in the focused column, if there is one.
    pub fn focus_up(&mut self) {
        if let Some(column) = self.columns.get_mut(self.focus) {
            column.active = column.active.saturating_sub(1);
        }
    }

    /// Focus the window below in the focused column, if there is one.
    pub fn focus_down(&mut self) {
        if let Some(column) = self.columns.get_mut(self.focus) {
            column.active = (column.active + 1).min(column.windows.len() - 1);
        }
    }

    /// niri's consume-or-expel: a focused window that shares its column
    /// leaves it for a new column on that side; a window alone in its
    /// column joins the bottom of the neighbouring column on that side.
    /// Focus follows the window.
    pub fn consume_or_expel(&mut self, left: bool) {
        let Some(column) = self.columns.get_mut(self.focus) else {
            return;
        };
        if column.windows.len() > 1 {
            let window = column.windows.remove(column.active);
            column.weights.remove(column.active);
            column.active = column.active.min(column.windows.len() - 1);
            let width = column.width;
            let at = if left { self.focus } else { self.focus + 1 };
            self.columns.insert(
                at,
                Column {
                    windows: vec![window],
                    active: 0,
                    width,
                    full: false,
                    weights: vec![1.0],
                },
            );
            self.focus = at;
        } else {
            let Some(to) = (if left {
                self.focus.checked_sub(1)
            } else {
                Some(self.focus + 1)
            }) else {
                return;
            };
            if !self.columns.get(to).is_some_and(|c| self.fits_another(c)) {
                return;
            }
            let window = self.columns.remove(self.focus).windows[0];
            let to = if left { to } else { self.focus };
            let target = &mut self.columns[to];
            target.windows.push(window);
            target.weights = vec![1.0; target.windows.len()];
            target.active = target.windows.len() - 1;
            self.focus = to;
        }
        self.reveal_focus();
    }

    /// Focus the column to the left, if there is one.
    pub fn focus_left(&mut self) {
        self.focus = self.focus.saturating_sub(1);
        self.reveal_focus();
    }

    /// Focus the column to the right, if there is one.
    pub fn focus_right(&mut self) {
        if self.focus + 1 < self.columns.len() {
            self.focus += 1;
        }
        self.reveal_focus();
    }

    /// Swap the focused column with its left neighbour; focus follows it.
    pub fn move_left(&mut self) {
        if self.focus > 0 {
            self.columns.swap(self.focus, self.focus - 1);
            self.focus -= 1;
        }
        self.reveal_focus();
    }

    /// Swap the focused column with its right neighbour; focus follows it.
    pub fn move_right(&mut self) {
        if self.focus + 1 < self.columns.len() {
            self.columns.swap(self.focus, self.focus + 1);
            self.focus += 1;
        }
        self.reveal_focus();
    }

    /// Set the focused column to the next width preset (1/3, 1/2, 2/3).
    pub fn cycle_width(&mut self) {
        let Some(column) = self.columns.get_mut(self.focus) else {
            return;
        };
        let now = match column.width {
            Width::Proportion(share) => share,
            Width::Fixed(points) => (points + self.gap) / (self.viewport.w - self.gap),
        };
        let next = PRESETS.iter().copied().find(|p| *p > now + 1e-9).unwrap_or(PRESETS[0]);
        column.width = Width::Proportion(next);
        column.full = false;
        self.reveal_focus();
    }

    /// Give `window`'s column this width; an unknown window changes
    /// nothing.
    pub fn set_width(&mut self, window: WindowId, width: Width) {
        let Some(at) = self.index_of(window) else {
            return;
        };
        self.columns[at].width = width;
        self.columns[at].full = false;
        self.reveal_focus();
    }

    /// Make the focused column fill the viewport, or give it back its
    /// width.
    pub fn toggle_full_width(&mut self) {
        let Some(column) = self.columns.get_mut(self.focus) else {
            return;
        };
        column.full = !column.full;
        self.reveal_focus();
    }

    /// Every window's frame on screen, column by column, top to bottom.
    #[must_use]
    pub fn frames(&self) -> Vec<(WindowId, Rect)> {
        self.frames_iter().collect()
    }

    /// The same frames as [`Strip::frames`], without collecting them.
    pub fn frames_iter(&self) -> impl Iterator<Item = (WindowId, Rect)> + '_ {
        let mut x = self.gap;
        self.columns.iter().flat_map(move |column| {
            let w = self.column_width(column);
            let left = self.viewport.x + x - self.view_x;
            x += w + self.gap;
            let room = self.row_height(1) - self.gap * count(column.windows.len() - 1);
            let total: f64 = column.weights.iter().sum();
            let mut y = self.viewport.y + self.gap;
            column.windows.iter().zip(&column.weights).map(move |(window, weight)| {
                let h = room * weight / total;
                let rect = Rect { x: left, y, w, h };
                y += h + self.gap;
                (*window, rect)
            })
        })
    }

    /// Each window's height in a column of `rows` equal windows.
    fn row_height(&self, rows: usize) -> f64 {
        let rows = count(rows);
        (self.viewport.h - self.gap * (rows + 1.0)) / rows
    }

    /// Give `window` this height in its stack, clamped so every row stays
    /// at least a point tall; the other rows share what is left, keeping
    /// their sizes in proportion above that point. A window alone in its
    /// column, or unknown, changes nothing.
    pub fn set_height(&mut self, window: WindowId, points: f64) {
        let Some((at, row)) = self.locate(window) else { return };
        let rows = self.columns[at].windows.len();
        if rows < 2 {
            return;
        }
        let room = self.row_height(1) - self.gap * count(rows - 1);
        let column = &mut self.columns[at];
        let total: f64 = column.weights.iter().sum();
        let heights: Vec<f64> = column.weights.iter().map(|w| room * w / total).collect();
        let others = count(rows - 1);
        let height = points.clamp(1.0, room - others);
        // What the others have above a point each, before and after.
        let spare: f64 = heights
            .iter()
            .enumerate()
            .filter(|(i, _)| *i != row)
            .map(|(_, h)| h - 1.0)
            .sum();
        let left = room - height - others;
        for (i, weight) in column.weights.iter_mut().enumerate() {
            *weight = if i == row {
                height
            } else if spare > EPSILON {
                1.0 + (heights[i] - 1.0) * left / spare
            } else {
                1.0 + left / others
            };
        }
    }

    /// Whether `column` has room for one more window at least a point
    /// tall, so stacked frames never overlap.
    fn fits_another(&self, column: &Column) -> bool {
        self.row_height(column.windows.len() + 1) >= 1.0
    }

    fn index_of(&self, window: WindowId) -> Option<usize> {
        self.locate(window).map(|(at, _)| at)
    }

    /// The column and row holding `window`.
    fn locate(&self, window: WindowId) -> Option<(usize, usize)> {
        self.columns
            .iter()
            .enumerate()
            .find_map(|(at, c)| c.windows.iter().position(|w| *w == window).map(|row| (at, row)))
    }

    fn column_width(&self, column: &Column) -> f64 {
        let room = self.viewport.w - 2.0 * self.gap;
        match (column.full, column.width) {
            (true, _) => room.max(1.0),
            (false, Width::Proportion(p)) => ((self.viewport.w - self.gap) * p - self.gap).max(1.0),
            (false, Width::Fixed(points)) => points.clamp(1.0, room.max(1.0)),
        }
    }

    /// Move the camera the least distance that shows the focused column,
    /// with its gaps; centre it when it is wider than the viewport.
    fn reveal_focus(&mut self) {
        let Some(column) = self.columns.get(self.focus) else {
            self.view_x = 0.0;
            return;
        };
        let start: f64 = self.columns[..self.focus]
            .iter()
            .map(|c| self.column_width(c) + self.gap)
            .sum();
        let width = self.column_width(column);
        let (left, right) = (start, start + width + 2.0 * self.gap);
        if right - left > self.viewport.w {
            self.view_x = left + (right - left - self.viewport.w) / 2.0;
        } else if left < self.view_x {
            self.view_x = left;
        } else if right > self.view_x + self.viewport.w {
            self.view_x = right - self.viewport.w;
        }
    }
}

#[path = "strip_moves.rs"]
mod moves;

#[path = "strip_niri.rs"]
mod niri;

#[cfg(test)]
#[path = "strip_tests.rs"]
mod tests;

#[cfg(test)]
#[path = "strip_niri_tests.rs"]
mod niri_tests;
