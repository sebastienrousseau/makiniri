// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Windows on another macOS Desktop. macOS lists only the windows of the
//! Desktop shown, so a window on another one drops out of the listing
//! while it still exists. It is set aside, with the column it had and
//! where that column was, and put back there when it shows again: each
//! Desktop's windows keep their order and widths, and a window away is
//! neither framed nor moved.

use super::Layout;
use crate::WindowId;
use crate::strip::{Column, near};

/// A window set aside, its column, where the column was, and the order
/// of the strip's windows when it left.
#[derive(Clone, Debug)]
pub(crate) struct Aside {
    window: WindowId,
    column: Column,
    display: usize,
    workspace: usize,
    at: usize,
    order: Vec<WindowId>,
    /// Where its column stood on screen, when it had the focus.
    stood: Option<f64>,
}

impl Layout {
    /// Set `window` aside, as on another Desktop; a window the layout
    /// does not hold changes nothing.
    pub fn set_aside(&mut self, window: WindowId) {
        let found = self.displays.iter_mut().enumerate().find_map(|(d, display)| {
            display.workspaces.iter_mut().enumerate().find_map(|(w, strip)| {
                let order = strip.ids().collect::<Vec<_>>();
                strip
                    .set_aside(window)
                    .map(|(at, column, stood)| (d, w, at, column, stood, order))
            })
        });
        if let Some((display, workspace, at, column, stood, mut order)) = found {
            // The windows already set aside from this strip go in too, so
            // each knows where the others were.
            let same = |a: &&Aside| (a.display, a.workspace) == (display, workspace);
            for other in self.aside.iter().filter(same) {
                let place = near(other.window, &other.order, |w| order.iter().position(|o| *o == w));
                order.insert(place.unwrap_or(order.len()), other.window);
            }
            self.aside.push(Aside {
                window,
                column,
                display,
                workspace,
                at,
                order,
                stood,
            });
            self.tidy();
        }
    }

    /// Put `window` back where it was set aside, or as near as the
    /// layout now allows, whichever order the windows set aside come back
    /// in: the last display, or the last workspace, when it has fewer. The focus stays where it is. A window not set aside
    /// changes nothing.
    pub fn put_back(&mut self, window: WindowId) {
        let Some(found) = self.aside.iter().position(|a| a.window == window) else {
            return;
        };
        let aside = self.aside.remove(found);
        let last = self.displays.len() - 1;
        let display = &mut self.displays[aside.display.min(last)];
        let workspace = aside.workspace.min(display.workspaces.len() - 1);
        let strip = &mut display.workspaces[workspace];
        let at = strip.place_of(window, &aside.order, aside.at);
        strip.put_back(at, aside.column, aside.stood);
        self.tidy();
    }

    /// Whether `window` is set aside.
    #[must_use]
    pub fn is_aside(&self, window: WindowId) -> bool {
        self.aside.iter().any(|a| a.window == window)
    }

    /// Forget `window` if it is set aside, as when it closes away.
    pub(crate) fn drop_aside(&mut self, window: WindowId) {
        self.aside.retain(|a| a.window != window);
    }

    /// After a display change, each window set aside keeps its display
    /// by key, `old` being the keys before; one whose display is gone
    /// goes to the first.
    pub(crate) fn remap_aside(&mut self, old: &[u64]) {
        let keys: Vec<u64> = self.keys().collect();
        for aside in &mut self.aside {
            let key = old.get(aside.display);
            aside.display = key.and_then(|k| keys.iter().position(|n| n == k)).unwrap_or(0);
        }
    }

    /// The windows set aside.
    pub(crate) fn aside_ids(&self) -> impl Iterator<Item = WindowId> + '_ {
        self.aside.iter().map(|a| a.window)
    }
}

#[cfg(test)]
#[path = "layout_aside_tests.rs"]
mod tests;
