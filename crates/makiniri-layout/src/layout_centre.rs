// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! niri's layout options for the whole layout, its centring and its
//! width presets: every workspace on every display follows them, and a
//! workspace made later does too.

use super::Layout;
use crate::{Centre, Focused, Presets};

impl Layout {
    /// The centring options in force.
    #[must_use]
    pub fn centre(&self) -> Centre {
        self.centre
    }

    /// Follow `centre` from now on, and place every workspace's view by
    /// it at once.
    pub fn set_centre(&mut self, centre: Centre) {
        self.centre = centre;
        self.displays
            .iter_mut()
            .flat_map(|d| d.workspaces.iter_mut())
            .for_each(|s| s.recentre(centre));
    }

    /// niri's `center-focused-column never|always|on-overflow`.
    ///
    /// # Errors
    ///
    /// Any other word.
    pub fn centre_focused(&mut self, word: &str) -> Result<(), String> {
        let focused = match word {
            "never" => Focused::Never,
            "always" => Focused::Always,
            "on-overflow" => Focused::OnOverflow,
            _ => return Err("center-focused-column takes never, always or on-overflow".into()),
        };
        self.set_centre(Centre { focused, ..self.centre });
        Ok(())
    }

    /// niri's `always-center-single-column`, `on` or `off`.
    ///
    /// # Errors
    ///
    /// Any other word.
    pub fn centre_single(&mut self, word: &str) -> Result<(), String> {
        let single = match word {
            "on" => true,
            "off" => false,
            _ => return Err("always-center-single-column takes on or off".into()),
        };
        self.set_centre(Centre { single, ..self.centre });
        Ok(())
    }

    /// The width presets in force.
    #[must_use]
    pub fn presets(&self) -> Presets {
        self.presets
    }

    /// Step through `presets` from now on.
    pub fn set_presets(&mut self, presets: Presets) {
        self.presets = presets;
    }

    /// `preset-widths SHARE…`, or niri's own with no shares.
    ///
    /// # Errors
    /// Shares that are not 1 to 12 numbers from 0.05 to 1.
    pub fn preset_widths(&mut self, words: &[&str]) -> Result<(), String> {
        if words.is_empty() {
            self.presets = Presets::default();
            return Ok(());
        }
        let shares: Option<Vec<f64>> = words.iter().map(|w| w.parse().ok()).collect();
        let presets = shares.as_deref().and_then(Presets::new);
        self.presets = presets.ok_or("preset-widths takes 1 to 12 shares, each from 0.05 to 1")?;
        Ok(())
    }

    /// The focused column's next width preset (`forward`) or the one
    /// before.
    pub fn cycle_width(&mut self, forward: bool) {
        let presets = &self.presets;
        let strip = self.displays[self.focus].shown_mut();
        if forward {
            strip.cycle_width(presets);
        } else {
            strip.cycle_width_back(presets);
        }
    }
}
