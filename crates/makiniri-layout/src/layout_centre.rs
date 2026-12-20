// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! niri's layout options for the whole layout, its centring and its
//! width and height presets: every workspace on every display follows them, and a
//! workspace made later does too.

use super::Layout;
use crate::{Centre, Focused, Presets};

/// niri's options for the whole layout: every workspace on every
/// display follows them, and undo and a new viewport keep them.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Options {
    /// `center-focused-column` and `always-center-single-column`.
    pub centre: Centre,
    /// The widths `cycle-width` steps through.
    pub presets: Presets,
    /// The heights `cycle-height` steps through.
    pub heights: Presets,
    /// `default-column-display tabbed`: a column a new window opens in
    /// starts tabbed.
    pub tabbed: bool,
    /// `workspace-auto-back-and-forth`: asking for the workspace shown
    /// goes back to the one before.
    pub back_and_forth: bool,
}

impl Default for Options {
    /// niri's own.
    fn default() -> Self {
        Self {
            centre: Centre::default(),
            presets: Presets::default(),
            heights: Presets::heights(),
            tabbed: false,
            back_and_forth: false,
        }
    }
}

impl Layout {
    /// Every option in force.
    #[must_use]
    pub fn options(&self) -> Options {
        self.options
    }

    /// Follow `options` from now on, placing every workspace's view by
    /// its centring at once.
    pub fn set_options(&mut self, options: Options) {
        self.options = options;
        self.set_centre(options.centre);
    }

    /// The centring options in force.
    #[must_use]
    pub fn centre(&self) -> Centre {
        self.options.centre
    }

    /// Follow `centre` from now on, and place every workspace's view by
    /// it at once.
    pub fn set_centre(&mut self, centre: Centre) {
        self.options.centre = centre;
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
        self.set_centre(Centre {
            focused,
            ..self.options.centre
        });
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
        self.set_centre(Centre {
            single,
            ..self.options.centre
        });
        Ok(())
    }

    /// The width presets in force.
    #[must_use]
    pub fn presets(&self) -> Presets {
        self.options.presets
    }

    /// `preset-widths SHARE…`, or niri's own with no shares.
    ///
    /// # Errors
    /// Shares that are not 1 to 12 numbers from 0.05 to 1.
    pub fn preset_widths(&mut self, words: &[&str]) -> Result<(), String> {
        self.options.presets =
            parse(words, Presets::default()).ok_or("preset-widths takes 1 to 12 shares, each from 0.05 to 1")?;
        Ok(())
    }

    /// The heights `cycle-height` steps through.
    #[must_use]
    pub fn heights(&self) -> Presets {
        self.options.heights
    }

    /// `preset-heights SHARE…`, or niri's own with no shares.
    ///
    /// # Errors
    /// Shares that are not 1 to 12 numbers from 0.05 to 1.
    pub fn preset_heights(&mut self, words: &[&str]) -> Result<(), String> {
        self.options.heights =
            parse(words, Presets::heights()).ok_or("preset-heights takes 1 to 12 shares, each from 0.05 to 1")?;
        Ok(())
    }

    /// niri's `default-column-display normal|tabbed`.
    ///
    /// # Errors
    /// Any other word.
    pub fn default_column_display(&mut self, word: &str) -> Result<(), String> {
        self.options.tabbed = match word {
            "normal" => false,
            "tabbed" => true,
            _ => return Err("default-column-display takes normal or tabbed".into()),
        };
        Ok(())
    }

    /// niri's `workspace-auto-back-and-forth on|off`.
    ///
    /// # Errors
    /// Any other word.
    pub fn workspace_back_and_forth(&mut self, word: &str) -> Result<(), String> {
        self.options.back_and_forth = match word {
            "on" => true,
            "off" => false,
            _ => return Err("workspace-auto-back-and-forth takes on or off".into()),
        };
        Ok(())
    }

    /// The focused window's next height preset.
    pub fn cycle_height(&mut self) {
        let heights = self.options.heights;
        self.current_mut().cycle_height(&heights);
    }

    /// The focused column's next width preset (`forward`) or the one
    /// before.
    pub fn cycle_width(&mut self, forward: bool) {
        let presets = &self.options.presets;
        let strip = self.displays[self.focus].shown_mut();
        if forward {
            strip.cycle_width(presets);
        } else {
            strip.cycle_width_back(presets);
        }
    }
}

/// `words` as presets; `none` with no words; None for anything else.
fn parse(words: &[&str], none: Presets) -> Option<Presets> {
    if words.is_empty() {
        return Some(none);
    }
    let shares: Option<Vec<f64>> = words.iter().map(|w| w.parse().ok()).collect();
    shares.as_deref().and_then(Presets::new)
}
