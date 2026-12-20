// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Where the camera goes when the focus moves: the least distance that
//! shows the focused column, unless niri's `center-focused-column` or
//! `always-center-single-column` says to centre it.

use super::Strip;

/// niri's `center-focused-column`.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Focused {
    /// Move the view the least distance (niri's default).
    #[default]
    Never,
    /// Keep the focused column in the middle.
    Always,
    /// Centre a column that cannot show beside the one focused before.
    OnOverflow,
}

/// niri's centring options, which every workspace of a layout shares.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Centre {
    /// `center-focused-column`.
    pub focused: Focused,
    /// `always-center-single-column`.
    pub single: bool,
}

impl Strip {
    /// Take on `centre` and place the view by it now.
    pub(crate) fn recentre(&mut self, centre: Centre) {
        self.centre = centre;
        self.reveal_focus();
    }

    /// Take on `centre` for the next move, leaving the view where it is.
    pub(crate) fn keep_centre(&mut self, centre: Centre) {
        self.centre = centre;
    }

    /// An empty strip on the same display, centred the same way.
    pub(crate) fn empty_like(&self) -> Self {
        let mut strip = Self::new(self.viewport, self.gap);
        strip.centre = self.centre;
        strip
    }

    /// Move the camera the least distance that shows the focused column,
    /// with its gaps; centre it when it is wider than the viewport, or
    /// when the centring options say to.
    pub(super) fn reveal_focus(&mut self) {
        let previous = std::mem::replace(&mut self.shown, self.focus);
        let Some((left, right)) = self.span(self.focus) else {
            self.view_x = 0.0;
            return;
        };
        if right - left > self.viewport.w || self.centres(left, right, previous) {
            self.view_x = left + (right - left - self.viewport.w) / 2.0;
        } else if left < self.view_x {
            self.view_x = left;
        } else if right > self.view_x + self.viewport.w {
            self.view_x = right - self.viewport.w;
        }
    }

    /// Column `at`'s left and right edges on the strip, gaps included.
    pub(super) fn span(&self, at: usize) -> Option<(f64, f64)> {
        let column = self.columns.get(at)?;
        let start: f64 = self.columns[..at].iter().map(|c| self.column_width(c) + self.gap).sum();
        Some((start, start + self.column_width(column) + 2.0 * self.gap))
    }

    fn centres(&self, left: f64, right: f64, previous: usize) -> bool {
        let single = self.centre.single && self.columns.len() == 1;
        single
            || match self.centre.focused {
                Focused::Never => false,
                Focused::Always => true,
                Focused::OnOverflow => {
                    previous != self.focus
                        && self
                            .span(previous)
                            .is_some_and(|(l, r)| right.max(r) - left.min(l) > self.viewport.w)
                }
            }
    }
}
