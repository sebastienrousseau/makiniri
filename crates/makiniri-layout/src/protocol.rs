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
//! `focus-last`, `move-first`, `move-last` and `width-by S` (add S, from
//! -1 to 1, to the focused column's share).
//! Displays and workspaces: `display X Y W H GAP` adds a display right of
//! the viewport's (the viewport is display 0), `open ID D` opens a window
//! on display D, `focus ID` also shows its workspace and display,
//! `workspace-up`, `workspace-down`, `move-to-workspace-up`,
//! `move-to-workspace-down`, `focus-display-left`, `focus-display-right`,
//! `move-to-display-left` and `move-to-display-right`, `workspace N` and
//! `move-to-workspace N` (counted from 1, as niri does); `focus-left` and
//! `focus-right` past a strip's end go on to the display beside.
//! After each, the reply is one `frame ID X Y W H` line per window shown,
//! one `hidden ID D` line per window on a workspace not shown (D its
//! display), then `focus ID` (or `focus -`), then `end`; or
//! `error MESSAGE` then `end`.
//! Input comes from another process, so nothing it sends may panic the
//! model or make it report a frame that is not finite (fuzzed: P0.1).

use crate::strip::MAX_POINTS;
use crate::{Layout, Rect, Strip, Width, WindowId};
use std::fmt::Write as _;

/// The most windows one strip holds; `open` past it is refused, so a
/// runaway client cannot grow the model without bound.
pub const MAX_WINDOWS: usize = 4096;

/// One client's state: the layout, once a viewport has been sent.
#[derive(Debug, Default)]
pub struct Session {
    layout: Option<Layout>,
    reply: String,
}

impl Session {
    /// Apply one command line and return the full reply, ending in `end`.
    /// The reply lives in a buffer the session reuses, so a command
    /// allocates nothing once the buffer has grown to the strip's size.
    pub fn handle(&mut self, line: &str) -> &str {
        let mut reply = std::mem::take(&mut self.reply);
        reply.clear();
        match self.apply(line) {
            Ok(layout) => render(layout, &mut reply),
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
            return Ok(self.layout.insert(Layout::new(viewport(&args)?)));
        }
        let layout = self.layout.as_mut().ok_or("send viewport first")?;
        if !arrange(layout, command, &args)? {
            column(layout, command, &args)?;
        }
        Ok(layout)
    }
}

/// The commands about windows, workspaces and displays; false for any
/// other command.
fn arrange(layout: &mut Layout, command: &str, args: &[&str]) -> Result<bool, String> {
    match command {
        "display" => layout.add_display(viewport(args)?)?,
        "open" if layout.windows() >= MAX_WINDOWS => return Err(format!("at most {MAX_WINDOWS} windows")),
        "open" => layout.open(id(args)?, display(args.get(1))?)?,
        "close" => layout.close(id(args)?),
        "focus" => layout.focus(id(args)?),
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
mod tests {
    use super::*;

    fn session() -> Session {
        let mut s = Session::default();
        s.handle("viewport 0 0 1200 800 12");
        s
    }

    #[test]
    fn every_command_replies_with_frames_focus_and_end() {
        let mut s = session();
        assert_eq!(s.handle("open 1"), "frame 1 12 12 582 776\nfocus 1\nend\n");
        for (command, focus) in [
            ("open 2", 2),
            ("focus-left", 1),
            ("focus-right", 2),
            ("move-left", 2),
            ("move-right", 2),
            ("cycle-width", 2),
            ("toggle-full-width", 2),
            ("width 1 300", 2),
            ("share 0.25", 2),
            ("consume-or-expel-left", 2),
            ("height 2 300", 2),
            ("focus-up", 1),
            ("focus-down", 2),
            ("consume-or-expel-right", 2),
            ("focus 1", 1),
            ("focus 7", 1),
            ("focus-last", 2),
            ("focus-first", 1),
            ("move-last", 1),
            ("move-first", 1),
            ("center-column", 1),
            ("width-by 0.1", 1),
            ("width-by -0.1", 1),
            ("move-to-workspace 2", 1),
            ("workspace 1", 2),
            ("workspace 2", 1),
        ] {
            assert!(
                s.handle(command).ends_with(&format!("focus {focus}\nend\n")),
                "{command}"
            );
        }
        assert_eq!(s.handle("close 2"), "frame 1 12 12 300 776\nfocus 1\nend\n");
        assert_eq!(s.handle("close 1"), "focus -\nend\n");
    }

    #[test]
    fn workspaces_and_displays_answer_with_hidden_windows() {
        let mut s = session();
        assert_eq!(s.handle("display 1200 0 1000 800 12"), "focus -\nend\n");
        s.handle("open 1 0");
        s.handle("open 2 1");
        s.handle("open 3");
        assert!(s.handle("focus 3").ends_with("focus 3\nend\n"));
        assert_eq!(
            s.handle("move-to-workspace-down"),
            "frame 3 12 12 582 776\nframe 2 1212 12 482 776\nhidden 1 0\nfocus 3\nend\n"
        );
        for (command, focus) in [
            ("workspace-up", "1"),
            ("workspace-down", "3"),
            ("move-to-workspace-up", "3"),
            ("focus-right", "2"), // past the strip's end: the next display
            ("focus-display-right", "2"),
            ("focus-left", "3"),
            ("focus-display-left", "3"),
            ("move-to-display-right", "3"),
            ("move-to-display-left", "3"),
            ("width 2 400", "3"),
            ("height 2 400", "3"),
            ("width 9 400", "3"),
            ("height 9 400", "3"),
        ] {
            assert!(
                s.handle(command).ends_with(&format!("focus {focus}\nend\n")),
                "{command}"
            );
        }
        assert_eq!(s.handle("open 4 2"), "error no such display\nend\n");
        assert_eq!(s.handle("open 4 x"), "error needs a display number\nend\n");
        assert_eq!(s.handle("display 0 0 1"), "error viewport needs X Y W H GAP\nend\n");
        for _ in 2..crate::MAX_DISPLAYS {
            s.handle("display 2200 0 1000 800 12");
        }
        assert_eq!(
            s.handle("display 2200 0 1000 800 12"),
            format!("error at most {} displays\nend\n", crate::MAX_DISPLAYS)
        );
        assert!(s.layout().is_some_and(|l| l.check().is_ok()));
    }

    #[test]
    fn bad_input_is_an_error_reply_never_a_panic() {
        let mut s = Session::default();
        assert_eq!(s.handle("open 1"), "error send viewport first\nend\n");
        for (line, message) in [
            ("viewport 1 2 3", "viewport needs X Y W H GAP"),
            ("viewport a 2 3 4 5", "bad number"),
            ("viewport nan 0 1200 800 12", "viewport must be finite"),
            ("viewport 0 0 20 800 12", "viewport too small for its gaps"),
            ("viewport 0 0 1200 800 -1", "gap must be at least 0"),
        ] {
            assert_eq!(s.handle(line), format!("error {message}\nend\n"), "{line}");
        }
        let mut s = session();
        assert_eq!(s.handle("open x"), "error needs a numeric ID\nend\n");
        assert_eq!(s.handle("close"), "error needs a numeric ID\nend\n");
        assert_eq!(s.handle("focus -1"), "error needs a numeric ID\nend\n");
        assert_eq!(s.handle("share 0.5"), "error no column to size\nend\n");
        assert_eq!(s.handle("width x 100"), "error needs a numeric ID\nend\n");
        assert_eq!(s.handle("height x 100"), "error needs a numeric ID\nend\n");
        s.handle("open 1");
        for line in [
            "width 1",
            "width 1 0",
            "width 1 nan",
            "width 1 2000000",
            "share 2",
            "share x",
            "height 1 0",
            "height 1",
            "width-by 2",
            "width-by x",
            "workspace 0",
            "workspace x",
            "move-to-workspace 0",
        ] {
            assert!(s.handle(line).starts_with("error needs a number from"), "{line}");
        }
        assert_eq!(s.handle("fly"), "error unknown command `fly`\nend\n");
        assert_eq!(s.handle(""), "error unknown command ``\nend\n");
    }

    #[test]
    fn opening_past_the_window_limit_is_refused_stacked_or_not() {
        let mut s = session();
        for id in 0..MAX_WINDOWS {
            s.handle(&format!("open {id}"));
            if id % 2 == 1 {
                s.handle("consume-or-expel-left"); // pairs: half the columns
            }
        }
        assert_eq!(s.layout().map(|l| l.current().len()), Some(MAX_WINDOWS / 2));
        assert_eq!(
            s.handle("open 999999"),
            format!("error at most {MAX_WINDOWS} windows\nend\n")
        );
    }

    #[test]
    fn points_are_whole_and_large_values_still_print() {
        let mut out = String::new();
        for value in [
            0.0,
            -0.3,
            7.5,
            -12.6,
            1.0,
            1_234_567.0,
            4_294_967_295.0,
            9e15,
            1e300,
            f64::NAN,
        ] {
            push_points(&mut out, value);
            out.push(' ');
        }
        assert_eq!(
            out,
            format!("0 0 8 -13 1 1234567 4294967295 9000000000000000 {} NaN ", 1e300_f64)
        );
    }

    #[test]
    fn scripts_keep_the_invariants() {
        assert_eq!(
            run_script(b"viewport 0 0 1200 800 12\nopen 1\nopen 2\nclose 1\n\xff\n"),
            Ok(())
        );
        assert_eq!(run_script(b"open 1\n"), Ok(()));
    }
}
