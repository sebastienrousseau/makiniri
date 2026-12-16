// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip: columns, focus and camera.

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
}

/// niri's default width presets, cycled by `cycle_width`.
const PRESETS: [f64; 3] = [1.0 / 3.0, 0.5, 2.0 / 3.0];

#[derive(Clone, Copy, Debug)]
struct Column {
    window: WindowId,
    width: Width,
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

    /// The focused window, if any.
    #[must_use]
    pub fn focused(&self) -> Option<WindowId> {
        self.columns.get(self.focus).map(|c| c.window)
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
                window,
                width: Width::Proportion(0.5),
            },
        );
        self.focus = at;
        self.reveal_focus();
    }

    /// Close `window`. A column left of the focus shifts the camera with
    /// it, so the focused column stays where it was on screen (invariant 2).
    pub fn close(&mut self, window: WindowId) {
        let Some(at) = self.index_of(window) else { return };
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
        let Width::Proportion(now) = column.width;
        let next = PRESETS.iter().copied().find(|p| *p > now + 1e-9).unwrap_or(PRESETS[0]);
        column.width = Width::Proportion(next);
        self.reveal_focus();
    }

    /// Every window's frame on screen, in column order.
    #[must_use]
    pub fn frames(&self) -> Vec<(WindowId, Rect)> {
        let mut x = self.gap;
        self.columns
            .iter()
            .map(|column| {
                let w = self.column_width(column);
                let rect = Rect {
                    x: self.viewport.x + x - self.view_x,
                    y: self.viewport.y + self.gap,
                    w,
                    h: self.viewport.h - 2.0 * self.gap,
                };
                x += w + self.gap;
                (column.window, rect)
            })
            .collect()
    }

    fn index_of(&self, window: WindowId) -> Option<usize> {
        self.columns.iter().position(|c| c.window == window)
    }

    fn column_width(&self, column: &Column) -> f64 {
        let Width::Proportion(p) = column.width;
        ((self.viewport.w - self.gap) * p - self.gap).max(1.0)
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

#[cfg(test)]
mod tests {
    use super::*;

    const SCREEN: Rect = Rect {
        x: 0.0,
        y: 0.0,
        w: 1200.0,
        h: 800.0,
    };

    fn strip(n: u32) -> Strip {
        let mut s = Strip::new(SCREEN, 12.0);
        for id in 1..=n {
            s.open(WindowId(id));
        }
        s
    }

    fn frame(s: &Strip, id: u32) -> Rect {
        s.frames()
            .into_iter()
            .find(|(w, _)| *w == WindowId(id))
            .map(|(_, r)| r)
            .unwrap()
    }

    #[test]
    fn opening_a_window_never_resizes_another() {
        let mut s = strip(2);
        let before = frame(&s, 1).w;
        s.open(WindowId(3));
        assert_eq!(frame(&s, 1).w, before);
        assert_eq!(s.focused(), Some(WindowId(3)));
    }

    #[test]
    fn closing_a_column_left_of_focus_keeps_the_focused_column_still() {
        // Third-width columns, so the focused one sits mid-screen and the
        // camera does not need to move to keep it in view.
        let mut s = Strip::new(SCREEN, 12.0);
        for id in 1..=4 {
            s.open(WindowId(id));
            s.cycle_width();
            s.cycle_width();
        }
        s.focus_left();
        s.focus_left();
        s.focus_right();
        let before = frame(&s, 3).x;
        assert!(before > 100.0, "focused column is mid-screen: {before}");
        s.close(WindowId(1));
        assert_eq!(frame(&s, 3).x, before);
        assert_eq!(s.focused(), Some(WindowId(3)));
    }

    #[test]
    fn focus_scrolls_the_least_distance_to_show_the_column() {
        let mut s = strip(4);
        let f = frame(&s, 4);
        assert!(f.x >= 0.0 && f.x + f.w <= SCREEN.w, "focused column on screen: {f:?}");
        assert!(
            (f.x + f.w + 12.0 - SCREEN.w).abs() < 1e-9,
            "flush right, no extra scroll"
        );
        s.focus_left();
        assert!(
            (frame(&s, 4).x - f.x).abs() < 1e-9,
            "column 3 already visible: camera stays"
        );
    }

    #[test]
    fn moving_a_column_carries_focus_and_keeps_widths() {
        let mut s = strip(3);
        s.move_left();
        let order: Vec<u32> = s.frames().iter().map(|(w, _)| w.0).collect();
        assert_eq!(order, [1, 3, 2]);
        assert_eq!(s.focused(), Some(WindowId(3)));
    }

    #[test]
    fn width_presets_cycle_and_wrap() {
        let mut s = strip(1);
        let half = frame(&s, 1).w;
        s.cycle_width();
        assert!(frame(&s, 1).w > half);
        s.cycle_width();
        assert!(frame(&s, 1).w < half);
    }

    #[test]
    fn closing_the_last_focused_column_focuses_its_left_neighbour() {
        let mut s = strip(3);
        s.close(WindowId(3));
        assert_eq!(s.focused(), Some(WindowId(2)));
        s.close(WindowId(1));
        s.close(WindowId(2));
        assert_eq!(s.focused(), None);
        assert_eq!(s.frames(), Vec::new());
    }

    #[test]
    fn frames_are_finite_and_never_overlap() {
        let mut s = strip(5);
        for step in 0..40u32 {
            match step % 5 {
                0 => s.focus_left(),
                1 => s.cycle_width(),
                2 => s.move_right(),
                3 => s.focus_right(),
                _ => s.move_left(),
            }
            let frames = s.frames();
            for pair in frames.windows(2) {
                let (a, b) = (pair[0].1, pair[1].1);
                assert!(a.x.is_finite() && a.w > 0.0);
                assert!((b.x - (a.x + a.w + 12.0)).abs() < 1e-9, "gap kept at step {step}");
            }
        }
    }
}
