// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The layout written flat, for `undo`, and read back.

use super::{Display, Layout};
use crate::strip::flat::Flat;
use crate::{Centre, Presets, WindowId};

/// A layout written flat for `undo`: the focus, each display's shown
/// workspace, workspace count and key, then every strip in order.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Outline {
    focus: usize,
    displays: Vec<(usize, usize, u64)>,
    strips: Flat,
}

impl Layout {
    /// Write this layout flat into `out`, reusing its buffers.
    pub fn outline_into(&self, out: &mut Outline) {
        out.focus = self.focus;
        out.displays.clear();
        out.displays
            .extend(self.displays.iter().map(|d| (d.active, d.workspaces.len(), d.key)));
        out.strips.clear();
        self.strips().for_each(|strip| out.strips.push(strip));
    }

    /// The layout `outline` wrote.
    #[must_use]
    pub fn from_outline(outline: &Outline) -> Self {
        let mut strips = outline.strips.strips().into_iter();
        let displays = outline
            .displays
            .iter()
            .map(|&(active, count, key)| Display {
                workspaces: strips.by_ref().take(count).collect(),
                active,
                previous: None,
                key,
                named: 0,
            })
            .collect();
        Self {
            displays,
            focus: outline.focus,
            aside: Vec::new(),
            centre: Centre::default(),
            presets: Presets::default(),
            heights: Presets::heights(),
            names: Vec::new(),
            before: None,
        }
    }

    /// Take the shape of `earlier` back, keeping the windows there are
    /// now: one closed since is left out, one opened since goes to the
    /// focused display as it would on opening.
    pub fn restore(&mut self, earlier: Self) {
        let now: Vec<WindowId> = self.ids().collect();
        let then: Vec<WindowId> = earlier.ids().collect();
        let aside = std::mem::take(&mut self.aside);
        let (centre, presets, heights) = (self.centre, self.presets, self.heights);
        let (names, before) = (std::mem::take(&mut self.names), self.before);
        *self = earlier;
        self.aside = aside;
        self.heights = heights;
        (self.centre, self.presets, self.names, self.before) = (centre, presets, names, before);
        then.iter()
            .filter(|id| !now.contains(id))
            .for_each(|id| self.close(*id));
        for id in now.into_iter().filter(|id| !then.contains(id)) {
            let display = self.focus;
            self.displays[display].shown_mut().open(id);
        }
        self.tidy();
    }
}
