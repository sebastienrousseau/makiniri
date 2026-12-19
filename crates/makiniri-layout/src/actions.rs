// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The action registry (plan P1.4, Architecture bar 3): every command the
//! model takes, once. Each row names the command, the words it takes, what
//! it does, whether `undo` takes it back, niri's action it matches, and
//! the function that runs it. The protocol dispatches through this table,
//! `makiniri-strip --help` prints it, and `cargo xtask parity` writes
//! `docs/PARITY.md` from it, so none of them can list a command the model
//! does not have.
//!
//! niri's names are from its `resources/default-config.kdl` at release
//! v26.04 (read 2026-12-18).

pub use crate::actions_table::ACTIONS;
use crate::protocol::{id, number};
use crate::strip::MAX_POINTS;
use crate::{Layout, Width};
use std::fmt::Write as _;
use std::sync::OnceLock;

/// How an action runs.
#[derive(Clone, Copy)]
pub enum Run {
    /// Takes no words and cannot fail.
    Plain(fn(&mut Layout)),
    /// Takes words after its name, which may be wrong.
    Words(fn(&mut Layout, &[&str]) -> Result<(), String>),
}

impl Run {
    /// Run on `layout` with the words after the command's name.
    pub(crate) fn call(self, layout: &mut Layout, args: &[&str]) -> Result<(), String> {
        match self {
            Self::Plain(run) => {
                run(layout);
                Ok(())
            }
            Self::Words(run) => run(layout, args),
        }
    }
}

/// One command the model takes.
#[derive(Clone, Copy)]
pub struct Action {
    /// The command's first word.
    pub name: &'static str,
    /// The words it takes after its name, as `--help` shows them.
    pub usage: &'static str,
    /// What it does, in a few words.
    pub summary: &'static str,
    /// Whether `undo` takes it back: it changes the layout's shape.
    pub undoable: bool,
    /// niri's action it matches, if niri has one.
    pub niri: Option<&'static str>,
    /// How it runs; `None` for the commands the session itself handles
    /// (`viewport` and `undo`).
    pub run: Option<Run>,
}

impl std::fmt::Debug for Action {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.name)
    }
}

/// The command named `name`, if the model has it: a binary search of
/// the names in order, built once, since every command line looks here
/// (the engine bench).
#[must_use]
pub fn find(name: &str) -> Option<&'static Action> {
    static SORTED: OnceLock<Vec<&'static Action>> = OnceLock::new();
    let sorted = SORTED.get_or_init(|| {
        let mut all: Vec<&'static Action> = ACTIONS.iter().collect();
        all.sort_unstable_by_key(|a| a.name);
        all
    });
    sorted.binary_search_by(|a| a.name.cmp(name)).ok().map(|at| sorted[at])
}

/// `share S` sizes the focused column; `share S ID` window ID's, for an
/// app's width rule.
pub(crate) fn share(layout: &mut Layout, args: &[&str]) -> Result<(), String> {
    let share = number(args.first(), 0.05, 1.0)?;
    let (strip, window) = if args.len() == 2 {
        let window = id(&args[1..])?;
        (layout.strip_of(window).ok_or("no such window")?, window)
    } else {
        let strip = layout.current_mut();
        let window = strip.focused().ok_or("no column to size")?;
        (strip, window)
    };
    strip.set_width(window, Width::Proportion(share));
    Ok(())
}

pub(crate) fn width(layout: &mut Layout, args: &[&str]) -> Result<(), String> {
    let points = number(args.get(1), 1.0, MAX_POINTS)?;
    let window = id(args)?;
    if let Some(strip) = layout.strip_of(window) {
        strip.set_width(window, Width::Fixed(points));
    }
    Ok(())
}

pub(crate) fn height(layout: &mut Layout, args: &[&str]) -> Result<(), String> {
    let points = number(args.get(1), 1.0, MAX_POINTS)?;
    let window = id(args)?;
    if let Some(strip) = layout.strip_of(window) {
        strip.set_height(window, points);
    }
    Ok(())
}

/// The command reference `makiniri-strip --help` prints.
#[must_use]
pub fn help() -> String {
    let mut text = String::from(
        "usage: makiniri-strip [--record FILE | --replay FILE | --help]\n\n\
         One command per line on standard input; each reply ends in `end`.\n\nCommands:\n",
    );
    for action in ACTIONS {
        let call = format!("{} {}", action.name, action.usage);
        let undo = if action.undoable { " (undoable)" } else { "" };
        let _ = writeln!(text, "  {:<34} {}{undo}", call.trim_end(), action.summary);
    }
    text
}

/// `docs/PARITY.md`: each command beside niri's action, and niri's
/// everyday actions Makiniri does not have yet.
#[must_use]
pub fn parity() -> String {
    let mut text = String::from(PARITY_HEAD);
    for action in ACTIONS {
        let niri = action.niri.map_or_else(|| "none".to_owned(), |n| format!("`{n}`"));
        let _ = writeln!(text, "| `{}` | {niri} | {} |", action.name, action.summary);
    }
    text.push_str(PARITY_MISSING_HEAD);
    for (niri, why) in NIRI_NOT_YET {
        let _ = writeln!(text, "| `{niri}` | {why} |");
    }
    text
}

const PARITY_HEAD: &str =
    "<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Generated by `cargo xtask parity` from crates/makiniri-layout/src/actions.rs: do not edit. -->

# Parity with niri

Each command Makiniri's layout model takes, beside the niri action it
matches. niri's names are from its `resources/default-config.kdl` at
release v26.04 (read 2026-12-18). The keys that run them are in the key
guide (Option-Command-/).

| Makiniri | niri | What it does |
| --- | --- | --- |
";

const PARITY_MISSING_HEAD: &str = "
## Not Yet

niri actions from the same file that Makiniri does not have, and why.

| niri | Why not yet |
| --- | --- |
";

/// niri's actions Makiniri lacks: the action, and why.
const NIRI_NOT_YET: &[(&str, &str)] = &[
    (
        "fullscreen-window",
        "macOS full screen moves a window to its own Space, which Makiniri leaves alone (D3)",
    ),
    ("center-visible-columns", "not built yet"),
    ("expand-column-to-available-width", "not built yet"),
    ("focus-workspace-previous", "not built yet"),
    (
        "move-window-up",
        "not built yet: windows move within a column only by consume or expel",
    ),
    (
        "move-window-down",
        "not built yet: windows move within a column only by consume or expel",
    ),
    ("move-workspace-up", "not built yet"),
    ("move-workspace-down", "not built yet"),
    ("switch-preset-column-width-back", "not built yet"),
    ("switch-focus-between-floating-and-tiling", "not built yet"),
    (
        "toggle-window-floating",
        "the app floats a window (Option-Command-Return), outside the model",
    ),
    (
        "show-hotkey-overlay",
        "the app shows its key guide (Option-Command-/), outside the model",
    ),
    ("quit", "the app stops tiling (Option-Command-Q), outside the model"),
    ("spawn", "launching apps is the shell phase's (D14)"),
    ("screenshot", "macOS has its own (Command-Shift-3 to 5)"),
    ("power-off-monitors", "macOS's to do"),
];

#[cfg(test)]
#[path = "actions_tests.rs"]
mod tests;
