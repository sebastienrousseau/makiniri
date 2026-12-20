// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The reducer's input (plan P1.4): one protocol line, read into a type
//! before anything changes. [`crate::protocol::Session::step`] takes an
//! [`Input`] and is the one place the model's state changes; reading a
//! line changes nothing, so a line that cannot be read is refused whole.

use crate::actions::{self, Action, Run};
use crate::protocol::{id, number, viewport};
use crate::strip::MAX_POINTS;
use crate::{Rect, Strip, WindowId};

/// What the platform sends the model, one line each.
pub enum Input<'a> {
    /// `viewport X Y W H GAP`: start again with one display.
    Viewport(Strip),
    /// `displays KEY X Y W H GAP ...`: the whole arrangement of displays
    /// at once, each named by the platform's key for it (plan P1.16, F19).
    Displays(Vec<(u64, Strip)>),
    /// `tick NS`: the platform's clock, in nanoseconds.
    Tick(u64),
    /// `seen ID X Y W H [R]`: a frame read back, after revision R.
    Seen(WindowId, Rect, Option<u64>),
    /// `undo`: take back the last change to the layout's shape.
    Undo,
    /// Any other command in the registry, how it runs, and the words
    /// after its name.
    Act(&'static Action, Run, Vec<&'a str>),
}

impl<'a> Input<'a> {
    /// Read one line.
    ///
    /// # Errors
    ///
    /// A command the model does not have, or words it cannot take.
    pub fn parse(line: &'a str) -> Result<Self, String> {
        let mut words = line.split_whitespace();
        let command = words.next().unwrap_or_default();
        let args: Vec<&str> = words.collect();
        let action = actions::find(command).ok_or_else(|| format!("unknown command `{command}`"))?;
        if let Some(run) = action.run {
            return Ok(Self::Act(action, run, args));
        }
        match command {
            "viewport" => viewport(&args).map(Self::Viewport),
            "displays" => displays(&args).map(Self::Displays),
            "tick" => args
                .first()
                .and_then(|n| n.parse().ok())
                .map(Self::Tick)
                .ok_or_else(|| "tick takes nanoseconds".into()),
            "seen" => seen(&args),
            // The registry's last command the session runs itself.
            _ => Ok(Self::Undo),
        }
    }
}

/// `KEY X Y W H GAP` for each display, left to right.
fn displays(args: &[&str]) -> Result<Vec<(u64, Strip)>, String> {
    if args.is_empty() || args.len() % 6 != 0 {
        return Err("displays needs KEY X Y W H GAP for each display".into());
    }
    args.chunks(6)
        .map(|d| {
            let key = d[0].parse::<u64>().map_err(|_| "a display key is a whole number")?;
            Ok((key, viewport(&d[1..])?))
        })
        .collect()
}

/// `ID X Y W H [R]`: the frame anywhere a display can be, at least a
/// point wide and high.
fn seen(args: &[&str]) -> Result<Input<'static>, String> {
    let window = id(args)?;
    let at = |n: usize| number(args.get(n), -MAX_POINTS, MAX_POINTS);
    let size = |n: usize| number(args.get(n), 1.0, MAX_POINTS);
    let frame = Rect {
        x: at(1)?,
        y: at(2)?,
        w: size(3)?,
        h: size(4)?,
    };
    let stamp = args
        .get(5)
        .map(|r| r.parse::<u64>().map_err(|_| "no such revision"))
        .transpose()?;
    Ok(Input::Seen(window, frame, stamp))
}

#[cfg(test)]
#[path = "input_tests.rs"]
mod tests;
