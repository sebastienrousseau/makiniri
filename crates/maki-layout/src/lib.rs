// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Makiniri's layout model: niri's scrolling strip, written fresh (plan D6).
//!
//! **Data.** A [`Strip`] is one workspace on one display: an ordered list
//! of columns, each holding one window and a width, the index of the
//! focused column, and the camera position `view_x`, the strip coordinate
//! shown at the viewport's left edge. Columns are laid out left to right
//! from strip coordinate 0, separated by `gap`. Nothing else is stored:
//! frames are computed on demand, so the model cannot disagree with them.
//!
//! **Invariants** (niri's principles, plan P1.1):
//! 1. Opening a window never resizes another one.
//! 2. The focused column keeps its on-screen position when columns change
//!    around it; the camera moves only to bring the focused column into
//!    view, and then by the least distance.
//! 3. Every action applies at once (motion is the platform's concern).
//!
//! This is the first slice, brought forward from 0.0.4 as a preview: one
//! window per column, one strip, no stacking, floating or workspaces.

pub mod protocol;
mod strip;

pub use strip::{Rect, Strip, Width, WindowId};
