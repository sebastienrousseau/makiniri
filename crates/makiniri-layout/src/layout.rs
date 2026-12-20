// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Displays and their workspaces, as niri has them.
//!
//! **Data.** A [`Layout`] is the displays, left to right, and which one has
//! the focus. A display is its key (the platform's name for it, kept
//! across display changes), its area and gap, its workspaces top to bottom
//! (one [`Strip`] each) and which workspace it shows. Every display's list
//! ends in an empty workspace, and no other workspace is empty unless it
//! is the one shown: `tidy` restores both after every change. A window is
//! in exactly one strip.

use crate::{Rect, Strip, WindowId};
use aside::Aside;
pub use centre::Options;
pub use outline::Outline;

/// The most displays a layout holds.
pub const MAX_DISPLAYS: usize = 16;

#[derive(Clone, Debug)]
struct Display {
    workspaces: Vec<Strip>,
    /// The workspace shown.
    active: usize,
    /// The workspace shown before it, for niri's focus-workspace-previous;
    /// none once that workspace is gone.
    previous: Option<usize>,
    /// The platform's name for the display, kept across display changes.
    key: u64,
    /// How many workspaces at the top are named (niri's named
    /// workspaces): kept even while empty.
    named: usize,
}

impl Display {
    fn new(strip: Strip, key: u64) -> Self {
        Self {
            workspaces: vec![strip],
            active: 0,
            previous: None,
            key,
            named: 0,
        }
    }

    fn shown(&self) -> &Strip {
        &self.workspaces[self.active]
    }

    fn shown_mut(&mut self) -> &mut Strip {
        &mut self.workspaces[self.active]
    }

    /// Show workspace `to`, remembering the one shown before.
    fn show(&mut self, to: usize) {
        if to != self.active {
            self.previous = Some(self.active);
            self.active = to;
        }
    }

    /// An empty workspace last, and no other empty one but the shown one
    /// and the named ones.
    fn tidy(&mut self) {
        let mut at = 0;
        let last = self.workspaces.len() - 1;
        let named = self.named;
        self.workspaces.retain(|strip| {
            let keep = !strip.is_empty() || at == self.active || at == last || at < named;
            if !keep {
                self.active -= usize::from(at < self.active);
                self.previous = self.previous.and_then(|p| match at.cmp(&p) {
                    std::cmp::Ordering::Less => Some(p - 1),
                    std::cmp::Ordering::Equal => None,
                    std::cmp::Ordering::Greater => Some(p),
                });
            }
            at += 1;
            keep
        });
        while self.workspaces.len() <= named || self.workspaces.last().is_some_and(|s| !s.is_empty()) {
            let empty = self.workspaces[0].empty_like();
            self.workspaces.push(empty);
        }
    }
}

/// The windows shown, each with its frame, and the windows on workspaces
/// not shown, each with its display.
pub type Frames = (Vec<(WindowId, Rect)>, Vec<(WindowId, usize)>);

/// Every display, its workspaces, and the focus.
#[derive(Clone, Debug)]
pub struct Layout {
    displays: Vec<Display>,
    focus: usize,
    /// Windows on another macOS Desktop, out of every strip.
    aside: Vec<Aside>,
    /// niri's options for the whole layout.
    options: Options,
    /// niri's named workspaces: the first display's top workspaces, in
    /// order.
    names: Vec<String>,
    /// The window focused before the one focused now, for niri's
    /// focus-window-previous.
    before: Option<WindowId>,
}

impl Layout {
    /// One display, key 0, with one empty workspace.
    #[must_use]
    pub fn new(strip: Strip) -> Self {
        Self {
            displays: vec![Display::new(strip, 0)],
            focus: 0,
            aside: Vec::new(),
            options: Options::default(),
            names: Vec::new(),
            before: None,
        }
    }

    /// Add a display right of the others, keyed one past the largest key.
    ///
    /// # Errors
    ///
    /// When the layout already has `MAX_DISPLAYS`.
    pub fn add_display(&mut self, strip: Strip) -> Result<(), String> {
        if self.displays.len() >= MAX_DISPLAYS {
            return Err(format!("at most {MAX_DISPLAYS} displays"));
        }
        let key = self.displays.iter().map(|d| d.key + 1).max().unwrap_or(0);
        self.displays.push(Display::new(strip, key));
        self.tidy();
        Ok(())
    }

    /// How many windows the layout holds.
    #[must_use]
    pub fn windows(&self) -> usize {
        self.strips().map(Strip::windows).sum::<usize>() + self.aside.len()
    }

    /// How many displays, and how many workspaces display `at` has.
    #[must_use]
    pub fn shape(&self, at: usize) -> (usize, usize) {
        (
            self.displays.len(),
            self.displays.get(at).map_or(0, |d| d.workspaces.len()),
        )
    }

    /// The strip the focus is on.
    #[must_use]
    pub fn current(&self) -> &Strip {
        self.displays[self.focus].shown()
    }

    /// The focused display's shown workspace, from 0, and how many it
    /// has: the empty one kept at the end counts only while it is shown.
    #[must_use]
    pub fn workspace_place(&self) -> (usize, usize) {
        let display = &self.displays[self.focus];
        let count = display.workspaces.len();
        (display.active, count - usize::from(display.active + 1 < count))
    }

    /// The strip the focus is on, to change.
    pub fn current_mut(&mut self) -> &mut Strip {
        self.displays[self.focus].shown_mut()
    }

    /// The focused window, if any.
    #[must_use]
    pub fn focused(&self) -> Option<WindowId> {
        self.current().focused()
    }

    /// Open `window` on display `display`'s shown workspace; a window the
    /// layout already holds, on any display or workspace, stays where it is.
    ///
    /// # Errors
    ///
    /// When there is no such display.
    pub fn open(&mut self, window: WindowId, display: usize) -> Result<(), String> {
        if self.strips().any(|s| s.contains(window)) {
            return Ok(());
        }
        if self.is_aside(window) {
            self.put_back(window);
            return Ok(());
        }
        let tabbed = self.options.tabbed;
        let target = self.displays.get_mut(display).ok_or("no such display")?;
        let strip = target.shown_mut();
        strip.open(window); // a column of its own, focused
        if tabbed {
            strip.toggle_tabbed();
        }
        target.tidy();
        Ok(())
    }

    /// Close `window`, wherever it is.
    pub fn close(&mut self, window: WindowId) {
        self.drop_aside(window);
        if let Some(strip) = self.strip_of(window) {
            strip.close(window);
        }
        self.tidy();
    }

    /// Focus `window`: its display, its workspace, its column and row.
    pub fn focus(&mut self, window: WindowId) {
        let found = self.displays.iter().enumerate().find_map(|(d, display)| {
            display
                .workspaces
                .iter()
                .position(|s| s.contains(window))
                .map(|w| (d, w))
        });
        if let Some((d, w)) = found {
            self.focus = d;
            self.displays[d].show(w);
            self.displays[d].shown_mut().focus(window);
            self.tidy();
        }
    }

    /// Every window the layout holds, on any display or workspace.
    pub fn ids(&self) -> impl Iterator<Item = WindowId> + '_ {
        self.strips().flat_map(Strip::ids)
    }

    /// Bring `window` to the focused display's shown workspace, as a new
    /// column right of the focus, and focus it (plan P1.14, "Bring here").
    /// A window already there is only focused.
    pub fn bring(&mut self, window: WindowId) {
        if !self.current().contains(window) && self.ids().any(|id| id == window) {
            self.close(window);
            self.displays[self.focus].shown_mut().open(window);
        }
        self.focus(window);
    }

    /// `fill ID`: window ID's column takes its whole screen, edge to edge.
    pub fn fill(&mut self, window: WindowId) {
        if let Some(strip) = self.strip_of(window) {
            strip.fill_edges(window);
        }
        self.tidy();
    }

    /// Whether `frame`, read back from `window`, covers its screen.
    pub fn fills(&mut self, window: WindowId, frame: Rect) -> bool {
        self.strip_of(window).is_some_and(|strip| strip.fills(frame))
    }

    /// `move-onto ID OTHER`: window ID's column goes where window OTHER's
    /// column is, both on one workspace.
    pub fn move_onto(&mut self, window: WindowId, other: WindowId) {
        if let Some(strip) = self.strip_of(window) {
            strip.move_onto(window, other);
        }
        self.tidy();
    }

    /// The strip holding `window`, to change.
    pub fn strip_of(&mut self, window: WindowId) -> Option<&mut Strip> {
        self.displays
            .iter_mut()
            .flat_map(|d| d.workspaces.iter_mut())
            .find(|s| s.contains(window))
    }

    /// Focus the next column, or past the strip's end the display beside.
    pub fn focus_column(&mut self, left: bool) {
        let beside = self.beside(left);
        match beside {
            Some(next) if self.current().at_end(left) => self.focus = next,
            _ if left => self.current_mut().focus_left(),
            _ => self.current_mut().focus_right(),
        }
    }

    /// Show the workspace above (`up`) or below on the focused display.
    pub fn switch_workspace(&mut self, up: bool) {
        let display = &mut self.displays[self.focus];
        display.show(Self::step(display.active, up, display.workspaces.len()));
        display.tidy();
    }

    /// niri's focus-workspace-previous: show the workspace shown before
    /// this one on the focused display, if it is still there.
    pub fn focus_workspace_previous(&mut self) {
        let display = &mut self.displays[self.focus];
        if let Some(to) = display.previous {
            display.show(to);
        }
        display.tidy();
    }

    /// niri's move-workspace-up and down: move the shown workspace one
    /// place up or down the focused display's list, and keep showing it.
    pub fn move_workspace(&mut self, up: bool) {
        let display = &mut self.displays[self.focus];
        let from = display.active;
        let to = Self::step(from, up, display.workspaces.len());
        display.workspaces.swap(from, to);
        display.active = to;
        display.previous = display.previous.map(|p| if p == to { from } else { p });
        display.tidy();
    }

    /// Move the focused column to the workspace above or below, and follow.
    pub fn move_to_workspace(&mut self, up: bool) {
        let display = &mut self.displays[self.focus];
        let to = Self::step(display.active, up, display.workspaces.len());
        if to == display.active {
            return;
        }
        if let Some(column) = display.shown_mut().take_focused() {
            display.workspaces[to].put(column);
            display.show(to);
        }
        display.tidy();
    }

    /// niri's move-column-to-workspace N: move the focused column to
    /// workspace `number` (from 1) on this display, and follow.
    pub fn move_to_workspace_number(&mut self, number: usize) {
        let display = &mut self.displays[self.focus];
        let to = number.clamp(1, display.workspaces.len()) - 1;
        if to == display.active {
            return;
        }
        if let Some(column) = display.shown_mut().take_focused() {
            display.workspaces[to].put(column);
            display.show(to);
        }
        display.tidy();
    }

    /// Focus the display left or right of this one.
    pub fn focus_display(&mut self, left: bool) {
        self.focus = self.beside(left).unwrap_or(self.focus);
    }

    /// Move the focused column to the display beside, and follow; a stack
    /// too tall for that display, every row at least a point, stays.
    pub fn move_to_display(&mut self, left: bool) {
        let Some(to) = self.beside(left) else { return };
        if !self.displays[to].shown().holds_focused(self.current()) {
            return;
        }
        if let Some(column) = self.current_mut().take_focused() {
            self.displays[to].shown_mut().put(column);
            self.focus = to;
        }
        self.tidy();
    }

    /// The shown windows' frames, and the hidden windows with their display.
    #[must_use]
    pub fn frames(&self) -> Frames {
        let mut shown = Vec::new();
        self.each_shown(|window, rect| shown.push((window, rect)));
        (shown, self.hidden().collect())
    }

    /// Call `each` with each window shown and its frame, display by
    /// display; nothing is allocated.
    pub fn each_shown(&self, mut each: impl FnMut(WindowId, Rect)) {
        for display in &self.displays {
            display.shown().each_frame(&mut each);
        }
    }

    /// Call `each` with each window shown, its display's index, and its
    /// frame, or `None` where it is parked (see [`Strip::each_placed`]).
    pub fn each_placed(&self, mut each: impl FnMut(usize, WindowId, Option<Rect>)) {
        for (at, display) in self.displays.iter().enumerate() {
            display.shown().each_placed(|window, rect| each(at, window, rect));
        }
    }

    /// Each window on a workspace not shown, or in a tabbed column out of
    /// sight, with its display's index.
    pub fn hidden(&self) -> impl Iterator<Item = (WindowId, usize)> + '_ {
        self.displays.iter().enumerate().flat_map(|(at, d)| {
            let away = d
                .workspaces
                .iter()
                .enumerate()
                .filter(move |(w, _)| *w != d.active)
                .flat_map(move |(_, s)| s.ids().map(move |id| (id, at)));
            away.chain(d.shown().tabbed_away().map(move |id| (id, at)))
        })
    }

    /// Every window as display, workspace and column (each from 0), for
    /// niri's overview: what it shows and what a click on it focuses.
    pub fn places(&self) -> impl Iterator<Item = [usize; 4]> + '_ {
        self.displays.iter().enumerate().flat_map(|(d, display)| {
            display
                .workspaces
                .iter()
                .enumerate()
                .flat_map(move |(w, strip)| strip.places().map(move |(c, id)| [d, w, c, id.0 as usize]))
        })
    }

    /// Each tabbed column shown, as [`Strip::tab_bars`] gives it.
    pub fn tabs(&self) -> impl Iterator<Item = (WindowId, usize, usize)> + '_ {
        self.displays.iter().flat_map(|d| d.shown().tab_bars())
    }

    /// Check every strip, the workspace rules, and that no window is in
    /// two places.
    ///
    /// # Errors
    ///
    /// The first rule that does not hold.
    pub fn check(&self) -> Result<(), String> {
        if self.focus >= self.displays.len() {
            return Err(format!("focus on display {} of {}", self.focus, self.displays.len()));
        }
        for (at, d) in self.displays.iter().enumerate() {
            if d.active >= d.workspaces.len() {
                return Err(format!(
                    "display {at} shows workspace {} of {}",
                    d.active,
                    d.workspaces.len()
                ));
            }
            if d.workspaces.last().is_some_and(|s| !s.is_empty()) {
                return Err(format!("display {at} has no empty workspace last"));
            }
            let last = d.workspaces.len() - 1;
            let kept = (0..last).find(|w| *w != d.active && d.workspaces[*w].is_empty());
            if let Some(w) = kept {
                return Err(format!("display {at} keeps empty workspace {w}"));
            }
            d.workspaces.iter().try_for_each(Strip::check)?;
        }
        let held = self.strips().flat_map(Strip::ids).chain(self.aside_ids());
        let mut ids: Vec<u32> = held.map(|id| id.0).collect();
        ids.sort_unstable();
        match ids.windows(2).find(|p| p[0] == p[1]) {
            Some(p) => Err(format!("window {} is in two places", p[0])),
            None => Ok(()),
        }
    }

    fn strips(&self) -> impl Iterator<Item = &Strip> {
        self.displays.iter().flat_map(|d| d.workspaces.iter())
    }

    fn tidy(&mut self) {
        let named = self.names.len();
        for (index, display) in self.displays.iter_mut().enumerate() {
            display.named = if index == 0 { named } else { 0 };
            display.tidy();
        }
        let centre = self.options.centre;
        self.displays
            .iter_mut()
            .flat_map(|d| d.workspaces.iter_mut())
            .for_each(|s| s.keep_centre(centre));
    }

    fn beside(&self, left: bool) -> Option<usize> {
        if left {
            self.focus.checked_sub(1)
        } else {
            Some(self.focus + 1).filter(|n| *n < self.displays.len())
        }
    }

    fn step(at: usize, up: bool, len: usize) -> usize {
        if up {
            at.saturating_sub(1)
        } else {
            (at + 1).min(len - 1)
        }
    }
}

#[path = "layout_aside.rs"]
mod aside;

#[path = "layout_displays.rs"]
mod displays;

#[path = "layout_outline.rs"]
mod outline;

#[path = "layout_centre.rs"]
mod centre;

#[path = "layout_names.rs"]
mod names;

#[path = "layout_recent.rs"]
mod recent;

#[cfg(test)]
#[path = "layout_tests.rs"]
mod tests;
