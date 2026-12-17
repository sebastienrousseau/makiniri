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
    /// A width in points: one the person dragged, or the one an app
    /// insists on.
    Fixed(f64),
}

/// The largest coordinate, size or gap a checked viewport may have.
pub(crate) const MAX_POINTS: f64 = 1_000_000.0;

/// Tolerance for comparing positions, in points.
const EPSILON: f64 = 1e-6;

fn finite_positive(r: &Rect) -> bool {
    [r.x, r.y, r.w, r.h].iter().all(|v| v.is_finite()) && r.w > 0.0 && r.h > 0.0
}

/// The width presets cycled by `cycle_width`: niri's thirds and half,
/// with quarters.
const PRESETS: [f64; 5] = [0.25, 1.0 / 3.0, 0.5, 2.0 / 3.0, 0.75];

#[derive(Clone, Copy, Debug)]
struct Column {
    window: WindowId,
    width: Width,
    /// Full width, as niri's maximize-column; `width` is kept to return to.
    full: bool,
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
        self.check_focus_visible(frames[self.focus].1)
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
                full: false,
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

    /// Focus `window`'s column, as when the user clicks it; an unknown
    /// window changes nothing.
    pub fn focus(&mut self, window: WindowId) {
        if let Some(at) = self.index_of(window) {
            self.focus = at;
            self.reveal_focus();
        }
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

    /// Every window's frame on screen, in column order.
    #[must_use]
    pub fn frames(&self) -> Vec<(WindowId, Rect)> {
        self.frames_iter().collect()
    }

    /// The same frames as [`Strip::frames`], without collecting them.
    pub fn frames_iter(&self) -> impl ExactSizeIterator<Item = (WindowId, Rect)> + '_ {
        let mut x = self.gap;
        self.columns.iter().map(move |column| {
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
    }

    fn index_of(&self, window: WindowId) -> Option<usize> {
        self.columns.iter().position(|c| c.window == window)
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
            s.set_width(WindowId(id), Width::Proportion(1.0 / 3.0));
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
        let share = |s: &Strip| (frame(s, 1).w + 12.0) / (SCREEN.w - 12.0);
        let mut seen = vec![share(&s)];
        for _ in 0..5 {
            s.cycle_width();
            seen.push(share(&s));
        }
        let expected = [0.5, 2.0 / 3.0, 0.75, 0.25, 1.0 / 3.0, 0.5];
        assert!(seen.iter().zip(expected).all(|(a, b)| (a - b).abs() < 1e-9), "{seen:?}");
    }

    #[test]
    fn a_fixed_width_is_kept_clamped_and_cycled_from() {
        let mut s = strip(3);
        s.set_width(WindowId(2), Width::Fixed(300.0));
        assert!((frame(&s, 2).w - 300.0).abs() < 1e-9);
        assert!(
            (frame(&s, 3).x - (frame(&s, 2).x + 312.0)).abs() < 1e-9,
            "the neighbour moves"
        );
        s.set_width(WindowId(3), Width::Fixed(9_000.0));
        assert!(
            (frame(&s, 3).w - (SCREEN.w - 24.0)).abs() < 1e-9,
            "clamped to the viewport"
        );
        s.set_width(WindowId(3), Width::Fixed(400.0));
        s.cycle_width();
        assert!(
            (frame(&s, 3).w - ((SCREEN.w - 12.0) * 0.5 - 12.0)).abs() < 1e-9,
            "next preset up"
        );
        let before = s.frames();
        s.set_width(WindowId(9), Width::Fixed(100.0));
        assert_eq!(s.frames(), before);
    }

    #[test]
    fn full_width_fills_the_viewport_and_gives_the_width_back() {
        let mut s = strip(3);
        let half = frame(&s, 3).w;
        s.toggle_full_width();
        let full = frame(&s, 3);
        assert!((full.w - (SCREEN.w - 24.0)).abs() < 1e-9, "fills: {full:?}");
        assert!((full.x - 12.0).abs() < 1e-9, "in view: {full:?}");
        s.toggle_full_width();
        assert!((frame(&s, 3).w - half).abs() < 1e-9);
        s.toggle_full_width();
        s.cycle_width();
        assert!(
            frame(&s, 3).w > half && frame(&s, 3).w < SCREEN.w - 24.0,
            "cycling leaves full width"
        );
        Strip::new(SCREEN, 12.0).toggle_full_width();
    }

    #[test]
    fn focusing_a_window_by_id_reveals_it_and_ignores_unknown_ids() {
        let mut s = strip(4);
        s.focus(WindowId(1));
        assert_eq!(s.focused(), Some(WindowId(1)));
        assert!(frame(&s, 1).x >= SCREEN.x);
        s.focus(WindowId(9));
        assert_eq!(s.focused(), Some(WindowId(1)));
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
    fn check_names_each_broken_invariant() {
        let mut s = strip(2);
        assert_eq!(s.check(), Ok(()));
        s.focus = 5;
        assert_eq!(s.check(), Err("focus 5 past 2 columns".into()));
        s.focus = 1;
        s.view_x = 5000.0;
        assert!(s.check().unwrap_err().contains("off screen"));
        let mut empty = Strip::new(SCREEN, 12.0);
        assert_eq!(empty.check(), Ok(()));
        empty.focus = 1;
        assert_eq!(empty.check(), Err("focus 1 on an empty strip".into()));
    }

    #[test]
    fn check_catches_the_frames_an_unchecked_viewport_makes() {
        let nan = Rect { x: f64::NAN, ..SCREEN };
        let mut s = Strip::new(nan, 12.0);
        s.open(WindowId(1));
        assert!(s.check().unwrap_err().contains("window 1 has frame"));
        assert!(Strip::checked(nan, 12.0).is_err());
        assert_eq!(
            Strip::checked(Rect { w: 2e6, ..SCREEN }, 12.0).err(),
            Some(format!("viewport values must be within {MAX_POINTS} points"))
        );
        let s = Strip::checked(SCREEN, 12.0).unwrap();
        assert!(s.is_empty());
        assert_eq!(s.len(), 0);
    }

    #[test]
    fn edges_and_repeats_change_nothing() {
        let mut s = strip(2);
        let before = s.frames();
        s.open(WindowId(1));
        s.close(WindowId(9));
        s.move_right();
        s.focus_right();
        assert_eq!(s.frames(), before);
        s.focus_left();
        s.move_left();
        s.move_left();
        assert_eq!(s.focused(), Some(WindowId(1)));
        let mut empty = Strip::new(SCREEN, 12.0);
        empty.cycle_width();
        assert!(empty.is_empty());
    }

    #[test]
    fn a_column_wider_than_the_viewport_is_centred() {
        let tiny = Rect { w: 10.0, ..SCREEN };
        let mut s = Strip::new(tiny, 12.0);
        s.open(WindowId(1));
        let f = frame(&s, 1);
        assert!((f.x + f.w / 2.0 - tiny.w / 2.0).abs() < 1e-9, "centred: {f:?}");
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
