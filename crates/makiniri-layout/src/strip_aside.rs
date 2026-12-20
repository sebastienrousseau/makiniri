// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! A window set aside while it is on another macOS Desktop, and put back
//! where it was when it shows again.

use super::{Column, Strip, WindowId};

/// Where `window` goes among places `find` knows: right of the nearest
/// window before it in `order` that has one, else left of the nearest
/// after it; `None` when no window of `order` has a place.
pub(crate) fn near(window: WindowId, order: &[WindowId], find: impl Fn(WindowId) -> Option<usize>) -> Option<usize> {
    let me = order.iter().position(|w| *w == window).unwrap_or_default();
    let (before, after) = order.split_at(me);
    before
        .iter()
        .rev()
        .find_map(|w| find(*w))
        .map(|c| c + 1)
        .or_else(|| after.iter().find_map(|w| find(*w)))
}

impl Strip {
    /// Take `window` out with the column it had: its whole column when
    /// alone in it, or a column of its own as wide, when stacked. Returns
    /// the column's index, to put it back there, and, for the focused
    /// column, where it stood on screen; `None` for a window this strip
    /// does not hold.
    pub(crate) fn set_aside(&mut self, window: WindowId) -> Option<(usize, Column, Option<f64>)> {
        let (at, _) = self.locate(window)?;
        let stood = self
            .span(at)
            .filter(|_| at == self.focus)
            .map(|(left, _)| left - self.view_x);
        let column = &self.columns[at];
        let single = Column {
            extent: column.extent,
            ..Column::single(window, column.width)
        };
        self.close(window);
        Some((at, single, stood))
    }

    /// Where a window set aside goes back: right of the column holding
    /// the nearest window before it in `order` (this strip's windows when
    /// it left) that is still here, else left of the nearest one after
    /// it, else `at`. So windows set aside together come back in their
    /// order, whichever returns first.
    pub(crate) fn place_of(&self, window: WindowId, order: &[WindowId], at: usize) -> usize {
        near(window, order, |w| self.locate(w).map(|(column, _)| column)).unwrap_or(at)
    }

    /// Put `column` back at index `at`, or last when the strip is shorter
    /// now. The focus stays on the window it was on, and a column put in
    /// left of it shifts the camera with it, so the focused column keeps
    /// its place on screen (invariant 2).
    /// A column that had the focus when set aside, `stood` where it stood
    /// on screen, takes the focus again and stands there, whichever order
    /// its Desktop's windows come back in (macOS lists them in any
    /// order): those coming back after it shift the camera with them, so
    /// the Desktop comes back as it was left. It stays whole on screen:
    /// on a display narrower than the one it left, it moves in just
    /// enough.
    pub(crate) fn put_back(&mut self, at: usize, column: Column, stood: Option<f64>) {
        let at = at.min(self.columns.len());
        let width = self.column_width(&column) + self.gap;
        let shifts = !self.columns.is_empty() && at <= self.focus;
        self.columns.insert(at, column);
        if shifts {
            self.focus += 1;
            self.view_x += width;
        }
        if let Some(stood) = stood {
            self.focus = at;
            let (left, right) = self.span(at).unwrap_or_default(); // `at` was just filled
            if right - left <= self.viewport.w {
                self.view_x = (left - stood).clamp(right - self.viewport.w, left);
                return;
            }
        }
        self.reveal_focus();
    }
}
