// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! A display change as one step (plan P1.16, F19). The platform sends the
//! whole new arrangement at once, each display named by its key, and the
//! layout moves to it in one change, so nothing is ever planned for half
//! an arrangement. A display kept keeps its workspaces, which fill its new
//! area. The workspaces of a display gone move to the first display, each
//! remembering its home, and go back when a display with that key
//! returns. The focused window stays focused, and a window set aside
//! keeps its display by key.

use super::{Display, Layout, MAX_DISPLAYS};
use crate::Strip;

impl Layout {
    /// Take `displays`, left to right, each a key and an empty strip
    /// filling its area, in place of the displays there are.
    ///
    /// # Errors
    ///
    /// No display, more than [`MAX_DISPLAYS`], or a key named twice; the
    /// layout is then unchanged.
    pub fn rearrange(&mut self, displays: Vec<(u64, Strip)>) -> Result<(), String> {
        check(&displays)?;
        let focused = self.focused();
        let old: Vec<u64> = self.displays.iter().map(|d| d.key).collect();
        let focus_key = old[self.focus];
        let mut gone = std::mem::take(&mut self.displays);
        for (key, strip) in displays {
            let kept = gone.iter().position(|d| d.key == key).map(|at| gone.remove(at));
            let mut display = kept.unwrap_or_else(|| Display::new(strip.clone(), key));
            for workspace in &mut display.workspaces {
                workspace.reframe(strip.viewport(), strip.gap());
            }
            self.displays.push(display);
        }
        let keys: Vec<u64> = self.displays.iter().map(|d| d.key).collect();
        let mut moving: Vec<Strip> = gone.into_iter().flat_map(Display::leave).collect();
        for display in &mut self.displays {
            let own = display.key;
            moving.extend(display.release(|home| home != own && keys.contains(&home)));
        }
        for strip in moving {
            let to = strip.home().and_then(|h| keys.iter().position(|k| *k == h));
            self.displays[to.unwrap_or(0)].receive(strip);
        }
        self.remap_aside(&old);
        self.focus = keys.iter().position(|k| *k == focus_key).unwrap_or(0);
        self.tidy();
        if let Some(window) = focused {
            self.focus(window);
        }
        Ok(())
    }

    /// The displays' keys, left to right.
    pub fn keys(&self) -> impl Iterator<Item = u64> + '_ {
        self.displays.iter().map(|d| d.key)
    }
}

impl Display {
    /// This display's workspaces with windows, as it goes: each keeps
    /// the home it had, or takes this display as its home.
    fn leave(self) -> impl Iterator<Item = Strip> {
        let key = self.key;
        self.workspaces.into_iter().filter(|s| !s.is_empty()).map(move |mut s| {
            s.set_home(Some(s.home().unwrap_or(key)));
            s
        })
    }

    /// Take out the workspaces with windows whose home `goes`; the one
    /// shown stays shown if it stays, and the empty one last stays.
    fn release(&mut self, goes: impl Fn(u64) -> bool) -> Vec<Strip> {
        let leaves = |s: &Strip| !s.is_empty() && s.home().is_some_and(&goes);
        let before = self.workspaces[..self.active].iter().filter(|s| leaves(s)).count();
        let (out, kept) = std::mem::take(&mut self.workspaces).into_iter().partition(leaves);
        self.workspaces = kept;
        self.active = (self.active - before).min(self.workspaces.len() - 1);
        self.previous = None;
        out
    }

    /// Take `strip` in, before the empty workspace last, filling this
    /// display's area; it is home if it belongs here, and shown if the
    /// workspace shown is empty. The last workspace is always empty, so
    /// one shown that is not empty is before it, and keeps its index.
    fn receive(&mut self, mut strip: Strip) {
        if strip.home() == Some(self.key) {
            strip.set_home(None);
        }
        let area = &self.workspaces[0];
        strip.reframe(area.viewport(), area.gap());
        let at = self.workspaces.len() - 1;
        let shown_empty = self.workspaces[self.active].is_empty();
        self.workspaces.insert(at, strip);
        self.previous = None;
        if shown_empty {
            self.active = at;
        }
    }
}

/// At least one display, at most [`MAX_DISPLAYS`], each key once.
fn check(displays: &[(u64, Strip)]) -> Result<(), String> {
    if displays.is_empty() {
        return Err("displays needs KEY X Y W H GAP for each display".into());
    }
    if displays.len() > MAX_DISPLAYS {
        return Err(format!("at most {MAX_DISPLAYS} displays"));
    }
    for (at, (key, _)) in displays.iter().enumerate() {
        if displays[..at].iter().any(|(k, _)| k == key) {
            return Err(format!("display key {key} twice"));
        }
    }
    Ok(())
}

#[cfg(test)]
#[path = "layout_displays_tests.rs"]
mod tests;
