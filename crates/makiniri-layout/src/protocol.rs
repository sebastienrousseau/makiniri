// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip model's line protocol, one command per line, as `makiniri-strip`
//! speaks it to the strip preview. A stopgap until the C ABI (plan D8,
//! P1.4): it keeps the model in Rust without deciding the bridge early.
//!
//! Commands: `viewport X Y W H GAP`, `open ID`, `close ID`, `focus ID`, `focus-left`,
//! `focus-right`, `move-left`, `move-right`, `cycle-width`, `toggle-full-width`,
//! `width ID POINTS` (a column's width in points), `share S` (the focused
//! column's share of the viewport, 0.05 to 1), `focus-up`, `focus-down`
//! (within the focused column), `height ID POINTS` (a stacked window's
//! row height), `consume-or-expel-left` and
//! `consume-or-expel-right` (stack a window into the next column, or take
//! it out into its own), and niri's `center-column`, `focus-first`,
//! `focus-last`, `move-first`, `move-last`, `width-by S` (add S, from
//! -1 to 1, to the focused column's share) and `toggle-tabbed` (the
//! focused column shows only its active window; the others are hidden),
//! `cycle-height` (the focused window's next preset height: a third, a
//! half, two thirds) and `reset-heights` (equal rows again).
//! Displays and workspaces: `display X Y W H GAP` adds a display right of
//! the viewport's (the viewport is display 0), `open ID D` opens a window
//! on display D, `focus ID` also shows its workspace and display,
//! `workspace-up`, `workspace-down`, `move-to-workspace-up`,
//! `move-to-workspace-down`, `focus-display-left`, `focus-display-right`,
//! `move-to-display-left` and `move-to-display-right`, `workspace N` and
//! `move-to-workspace N` (counted from 1, as niri does); `focus-left` and
//! `focus-right` past a strip's end go on to the display beside.
//! Recovery (plan P1.14): `bring ID` moves a window to the focused
//! display's shown workspace and focuses it; `undo` takes back the last
//! command that changed the layout's shape (a move, a width, a stack, a
//! workspace or display move, a bring), up to [`MAX_UNDO`] of them,
//! keeping the windows there are now. Focus and view changes are not
//! undone, and `viewport` and `display` start the history again.
//! After each, the reply is one `frame ID X Y W H` line per window shown,
//! one `hidden ID D` line per window on a workspace not shown or in a
//! tabbed column out of sight (D its display), one `tabs ID COUNT INDEX`
//! line per tabbed column shown with more than one window (ID the window
//! showing, INDEX its place from 0), then `focus ID` (or `focus -`), then
//! `end`; or after `overview`, which changes nothing, one `place D W C
//! ID` line per window on every workspace (display, workspace, column,
//! each from 0) before `end`; or
//! `error MESSAGE` then `end`.
//! Input comes from another process, so nothing it sends may panic the
//! model or make it report a frame that is not finite (fuzzed: P0.1).

use crate::layout::Outline;
use crate::strip::MAX_POINTS;
use crate::{Layout, Rect, Strip, Width, WindowId};
use std::collections::VecDeque;
use std::fmt::Write as _;

/// The most windows one strip holds; `open` past it is refused, so a
/// runaway client cannot grow the model without bound.
pub const MAX_WINDOWS: usize = 4096;

/// How many layout changes `undo` can take back.
pub const MAX_UNDO: usize = 32;

/// The commands `undo` takes back: those that change the layout's shape,
/// not only what is focused or shown.
const UNDOABLE: [&str; 21] = [
    "move-to-workspace-up",
    "move-to-workspace-down",
    "move-to-display-left",
    "move-to-display-right",
    "move-to-workspace",
    "width",
    "height",
    "bring",
    "consume-or-expel-left",
    "consume-or-expel-right",
    "move-left",
    "move-right",
    "cycle-width",
    "toggle-full-width",
    "toggle-tabbed",
    "cycle-height",
    "reset-heights",
    "move-first",
    "move-last",
    "width-by",
    "share",
];

/// One client's state: the layout, once a viewport has been sent; the
/// shapes `undo` can go back to, oldest first; and spare buffers, so a
/// full history takes no allocation per command.
#[derive(Debug, Default)]
pub struct Session {
    layout: Option<Layout>,
    history: VecDeque<Outline>,
    spare: Vec<Outline>,
    reply: String,
}

impl Session {
    /// Apply one command line and return the full reply, ending in `end`.
    /// The reply lives in a buffer the session reuses, so a command
    /// allocates nothing once the buffer has grown to the strip's size.
    pub fn handle(&mut self, line: &str) -> &str {
        let mut reply = std::mem::take(&mut self.reply);
        reply.clear();
        let overview = line.split_whitespace().next() == Some("overview");
        match self.apply(line) {
            Ok(layout) => {
                render(layout, &mut reply);
                if overview {
                    render_places(layout, &mut reply);
                }
            }
            Err(message) => {
                reply.push_str("error ");
                reply.push_str(&message);
                reply.push('\n');
            }
        }
        reply.push_str("end\n");
        self.reply = reply;
        &self.reply
    }

    /// The layout, once a viewport has been sent.
    #[must_use]
    pub fn layout(&self) -> Option<&Layout> {
        self.layout.as_ref()
    }

    fn apply(&mut self, line: &str) -> Result<&Layout, String> {
        let mut words = line.split_whitespace();
        let command = words.next().unwrap_or_default();
        let args: Vec<&str> = words.collect();
        if command == "viewport" {
            self.spare.extend(self.history.drain(..));
            return Ok(self.layout.insert(Layout::new(viewport(&args)?)));
        }
        let layout = self.layout.as_mut().ok_or("send viewport first")?;
        if command == "undo" {
            undo(layout, &mut self.history, &mut self.spare);
            return Ok(layout);
        }
        if !UNDOABLE.contains(&command) {
            run(layout, command, &args)?;
            if command == "display" {
                self.spare.extend(self.history.drain(..));
            }
            return Ok(layout);
        }
        let mut before = self.spare.pop().unwrap_or_default();
        layout.outline_into(&mut before);
        match run(layout, command, &args) {
            Ok(()) => remember(&mut self.history, &mut self.spare, before),
            Err(message) => {
                self.spare.push(before);
                return Err(message);
            }
        }
        Ok(layout)
    }
}

/// Go back to the newest shape that differs from now; a command that
/// changed nothing (a move at the strip's end) left one equal to the next.
fn undo(layout: &mut Layout, history: &mut VecDeque<Outline>, spare: &mut Vec<Outline>) {
    let mut now = spare.pop().unwrap_or_default();
    layout.outline_into(&mut now);
    while let Some(earlier) = history.pop_back() {
        let differs = earlier != now;
        if differs {
            layout.restore(Layout::from_outline(&earlier));
        }
        spare.push(earlier);
        if differs {
            break;
        }
    }
    spare.push(now);
}

/// Keep `before` as the newest shape `undo` returns to, the oldest going
/// to the spare buffers once there are [`MAX_UNDO`].
fn remember(history: &mut VecDeque<Outline>, spare: &mut Vec<Outline>, before: Outline) {
    if history.len() == MAX_UNDO {
        spare.extend(history.pop_front());
    }
    history.push_back(before);
}

/// Apply a command that is not `viewport` or `undo`.
fn run(layout: &mut Layout, command: &str, args: &[&str]) -> Result<(), String> {
    if !arrange(layout, command, args)? {
        column(layout, command, args)?;
    }
    Ok(())
}

/// The commands about windows, workspaces and displays; false for any
/// other command.
fn arrange(layout: &mut Layout, command: &str, args: &[&str]) -> Result<bool, String> {
    match command {
        "display" => layout.add_display(viewport(args)?)?,
        "open" if layout.windows() >= MAX_WINDOWS => return Err(format!("at most {MAX_WINDOWS} windows")),
        "open" => layout.open(id(args)?, display(args.get(1))?)?,
        "close" => layout.close(id(args)?),
        "overview" => {}
        "focus" => layout.focus(id(args)?),
        "bring" => layout.bring(id(args)?),
        "focus-left" => layout.focus_column(true),
        "focus-right" => layout.focus_column(false),
        "workspace-up" => layout.switch_workspace(true),
        "workspace-down" => layout.switch_workspace(false),
        "move-to-workspace-up" => layout.move_to_workspace(true),
        "move-to-workspace-down" => layout.move_to_workspace(false),
        "focus-display-left" => layout.focus_display(true),
        "focus-display-right" => layout.focus_display(false),
        "move-to-display-left" => layout.move_to_display(true),
        "move-to-display-right" => layout.move_to_display(false),
        "workspace" => layout.focus_workspace(ordinal(args)?),
        "move-to-workspace" => layout.move_to_workspace_number(ordinal(args)?),
        "width" => {
            let points = number(args.get(1), 1.0, MAX_POINTS)?;
            let window = id(args)?;
            if let Some(strip) = layout.strip_of(window) {
                strip.set_width(window, Width::Fixed(points));
            }
        }
        "height" => {
            let points = number(args.get(1), 1.0, MAX_POINTS)?;
            let window = id(args)?;
            if let Some(strip) = layout.strip_of(window) {
                strip.set_height(window, points);
            }
        }
        _ => return Ok(false),
    }
    Ok(true)
}

/// The commands about the focused strip.
fn column(layout: &mut Layout, command: &str, args: &[&str]) -> Result<(), String> {
    let strip = layout.current_mut();
    match command {
        "focus-up" => strip.focus_up(),
        "focus-down" => strip.focus_down(),
        "consume-or-expel-left" => strip.consume_or_expel(true),
        "consume-or-expel-right" => strip.consume_or_expel(false),
        "move-left" => strip.move_left(),
        "move-right" => strip.move_right(),
        "cycle-width" => strip.cycle_width(),
        "toggle-full-width" => strip.toggle_full_width(),
        "toggle-tabbed" => strip.toggle_tabbed(),
        "cycle-height" => strip.cycle_height(),
        "reset-heights" => strip.reset_heights(),
        "center-column" => strip.center_column(),
        "focus-first" => strip.focus_first(),
        "focus-last" => strip.focus_last(),
        "move-first" => strip.move_first(),
        "move-last" => strip.move_last(),
        "width-by" => strip.grow_width(number(args.first(), -1.0, 1.0)?),
        "share" => {
            let window = strip.focused().ok_or("no column to size")?;
            strip.set_width(window, Width::Proportion(number(args.first(), 0.05, 1.0)?));
        }
        _ => return Err(format!("unknown command `{command}`")),
    }
    Ok(())
}

/// The display a window opens on: 0 when none is named.
fn display(arg: Option<&&str>) -> Result<usize, String> {
    arg.map_or(Ok(0), |a| {
        a.parse::<usize>().map_err(|_| "needs a display number".to_owned())
    })
}

/// A workspace number, counted from 1 as niri counts them.
fn ordinal(args: &[&str]) -> Result<usize, String> {
    args.first()
        .and_then(|a| a.parse::<usize>().ok())
        .filter(|n| (1..=MAX_WINDOWS).contains(n))
        .ok_or_else(|| format!("needs a number from 1 to {MAX_WINDOWS}"))
}

fn id(args: &[&str]) -> Result<WindowId, String> {
    args.first()
        .and_then(|a| a.parse::<u32>().ok())
        .map(WindowId)
        .ok_or_else(|| "needs a numeric ID".to_owned())
}

/// A finite number within `low..=high`.
fn number(arg: Option<&&str>, low: f64, high: f64) -> Result<f64, String> {
    arg.and_then(|a| a.parse::<f64>().ok())
        .filter(|v| (low..=high).contains(v))
        .ok_or_else(|| format!("needs a number from {low} to {high}"))
}

fn viewport(args: &[&str]) -> Result<Strip, String> {
    let numbers: Vec<f64> = args
        .iter()
        .map(|a| a.parse::<f64>())
        .collect::<Result<_, _>>()
        .map_err(|_| "bad number")?;
    let [x, y, w, h, gap] = numbers[..] else {
        return Err("viewport needs X Y W H GAP".into());
    };
    Strip::checked(Rect { x, y, w, h }, gap)
}

fn render(layout: &Layout, text: &mut String) {
    // Frames share their top and height, and widths come from a few
    // presets: each distinct value is formatted once per reply.
    let mut cache = [Cached::default(), Cached::default(), Cached::default()];
    for (id, r) in layout.shown() {
        text.push_str("frame ");
        push_points(text, f64::from(id.0));
        text.push(' ');
        push_points(text, r.x);
        for (value, cached) in [r.y, r.w, r.h].into_iter().zip(&mut cache) {
            text.push(' ');
            text.push_str(cached.get(value));
        }
        text.push('\n');
    }
    for (id, display) in layout.hidden() {
        text.push_str("hidden ");
        push_points(text, f64::from(id.0));
        text.push(' ');
        push_points(text, f64::from(u32::try_from(display).unwrap_or(u32::MAX)));
        text.push('\n');
    }
    for (id, count, index) in layout.tabs() {
        text.push_str("tabs ");
        push_points(text, f64::from(id.0));
        for n in [count, index] {
            text.push(' ');
            push_points(text, f64::from(u32::try_from(n).unwrap_or(u32::MAX)));
        }
        text.push('\n');
    }
    text.push_str("focus ");
    match layout.focused() {
        Some(id) => push_points(text, f64::from(id.0)),
        None => text.push('-'),
    }
    text.push('\n');
}

/// One value's text, kept while the next value is the same.
#[derive(Default)]
struct Cached {
    bits: Option<u64>,
    text: String,
}

impl Cached {
    fn get(&mut self, value: f64) -> &str {
        if self.bits != Some(value.to_bits()) {
            self.bits = Some(value.to_bits());
            self.text.clear();
            push_points(&mut self.text, value);
        }
        &self.text
    }
}

/// Append `value` rounded to a whole point. Digits are written with
/// integer arithmetic: float formatting cost 99% of a reply (58 of 59
/// microseconds at 200 windows). Values from 2^53 on, and non-finite
/// ones, which no checked viewport produces, use the standard formatter.
fn push_points(out: &mut String, value: f64) {
    let n = value.round();
    if n.is_nan() || n.abs() >= 9_007_199_254_740_992.0 {
        let _ = write!(out, "{n}");
        return;
    }
    if n < 0.0 {
        out.push('-');
    }
    let mut whole = whole_to_u64(n.abs());
    let mut digits = [0u8; 16];
    let mut at = digits.len();
    loop {
        at -= 1;
        digits[at] = b'0' + u8::try_from(whole % 10).unwrap_or(0);
        whole /= 10;
        if whole == 0 {
            break;
        }
    }
    out.push_str(std::str::from_utf8(&digits[at..]).unwrap_or_default());
}

/// A whole `n` in `0..2^53` as an integer, read from its bits: the value
/// is the 53-bit significand shifted right by `1075 - exponent`. Exact,
/// and needs no lossy cast.
fn whole_to_u64(n: f64) -> u64 {
    if n == 0.0 {
        return 0;
    }
    let bits = n.to_bits();
    let significand = (bits & ((1 << 52) - 1)) | (1 << 52);
    let shift = 1075 - ((bits >> 52) & 0x7ff);
    significand >> shift
}

/// One `place D W C ID` line per window, for the overview.
fn render_places(layout: &Layout, text: &mut String) {
    for place in layout.places() {
        text.push_str("place");
        for n in place {
            text.push(' ');
            push_points(text, f64::from(u32::try_from(n).unwrap_or(u32::MAX)));
        }
        text.push('\n');
    }
}

/// Run a whole script through a fresh session and check the model's
/// invariants after every line: the fuzz target's body, and what the
/// gate replays every committed seed through.
///
/// # Errors
///
/// The first broken invariant; the input that reached it is the record.
pub fn run_script(input: &[u8]) -> Result<(), String> {
    let mut session = Session::default();
    String::from_utf8_lossy(input).lines().try_for_each(|line| {
        session.handle(line);
        session.layout().map_or(Ok(()), Layout::check)
    })
}

#[cfg(test)]
#[path = "protocol_tests.rs"]
mod tests;
