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
//! it out into its own).
//! After each, the reply is one `frame ID X Y W H` line per window, then
//! `focus ID` (or `focus -`), then `end`; or `error MESSAGE` then `end`.
//! Input comes from another process, so nothing it sends may panic the
//! model or make it report a frame that is not finite (fuzzed: P0.1).

use crate::strip::MAX_POINTS;
use crate::{Rect, Strip, Width, WindowId};
use std::fmt::Write as _;

/// The most windows one strip holds; `open` past it is refused, so a
/// runaway client cannot grow the model without bound.
pub const MAX_WINDOWS: usize = 4096;

/// One client's state: the strip, once a viewport has been sent.
#[derive(Debug, Default)]
pub struct Session {
    strip: Option<Strip>,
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
            Ok(strip) => render(strip, &mut reply),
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

    /// The strip, once a viewport has been sent.
    #[must_use]
    pub fn strip(&self) -> Option<&Strip> {
        self.strip.as_ref()
    }

    fn apply(&mut self, line: &str) -> Result<&Strip, String> {
        let mut words = line.split_whitespace();
        let command = words.next().unwrap_or_default();
        let args: Vec<&str> = words.collect();
        if command == "viewport" {
            return Ok(self.strip.insert(viewport(&args)?));
        }
        let strip = self.strip.as_mut().ok_or("send viewport first")?;
        match command {
            "open" if strip.windows() >= MAX_WINDOWS => return Err(format!("at most {MAX_WINDOWS} windows")),
            "open" => strip.open(id(&args)?),
            "close" => strip.close(id(&args)?),
            "focus" => strip.focus(id(&args)?),
            "focus-left" => strip.focus_left(),
            "focus-right" => strip.focus_right(),
            "focus-up" => strip.focus_up(),
            "focus-down" => strip.focus_down(),
            "consume-or-expel-left" => strip.consume_or_expel(true),
            "consume-or-expel-right" => strip.consume_or_expel(false),
            "move-left" => strip.move_left(),
            "move-right" => strip.move_right(),
            "cycle-width" => strip.cycle_width(),
            "toggle-full-width" => strip.toggle_full_width(),
            "width" => strip.set_width(id(&args)?, Width::Fixed(number(args.get(1), 1.0, MAX_POINTS)?)),
            "height" => strip.set_height(id(&args)?, number(args.get(1), 1.0, MAX_POINTS)?),
            "share" => {
                let window = strip.focused().ok_or("no column to size")?;
                strip.set_width(window, Width::Proportion(number(args.first(), 0.05, 1.0)?));
            }
            _ => return Err(format!("unknown command `{command}`")),
        }
        Ok(strip)
    }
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

fn render(strip: &Strip, text: &mut String) {
    // Frames share their top and height, and widths come from a few
    // presets: each distinct value is formatted once per reply.
    let mut cache = [Cached::default(), Cached::default(), Cached::default()];
    for (id, r) in strip.frames_iter() {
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
    text.push_str("focus ");
    match strip.focused() {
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
        session.strip().map_or(Ok(()), Strip::check)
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
        assert_eq!(s.strip().map(Strip::len), Some(MAX_WINDOWS / 2));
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
