// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! niri's centring options for the whole layout: every workspace on
//! every display follows them, and a workspace made later does too.

use super::Layout;
use crate::{Centre, Focused};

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
}
