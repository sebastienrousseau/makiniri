// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip model over stdin and stdout, one command per line, for the
//! strip preview. A stopgap until the C ABI (plan D8, P1.4): it keeps the
//! model in Rust without deciding the bridge early.
//!
//! Commands: `viewport X Y W H GAP`, `open ID`, `close ID`, `focus-left`,
//! `focus-right`, `move-left`, `move-right`, `cycle-width`.
//! After each, it prints one `frame ID X Y W H` line per window, then
//! `focus ID` (or `focus -`), then `end`; or `error MESSAGE` then `end`.

use maki_layout::{Rect, Strip, WindowId};
use std::fmt::Write as _;
use std::io::{BufRead, Write};

fn main() {
    let mut strip = None;
    let stdin = std::io::stdin();
    let mut out = std::io::stdout().lock();
    for line in stdin.lock().lines() {
        let Ok(line) = line else { break };
        let reply = match apply(&mut strip, &line) {
            Ok(()) => strip.as_ref().map(render).unwrap_or_default(),
            Err(message) => format!("error {message}\n"),
        };
        if writeln!(out, "{reply}end").and_then(|()| out.flush()).is_err() {
            break;
        }
    }
}

fn apply(strip: &mut Option<Strip>, line: &str) -> Result<(), String> {
    let mut words = line.split_whitespace();
    let command = words.next().unwrap_or_default();
    let args: Vec<&str> = words.collect();
    if command == "viewport" {
        *strip = Some(viewport(&args)?);
        return Ok(());
    }
    let strip = strip.as_mut().ok_or("send viewport first")?;
    let id = || {
        args.first()
            .and_then(|a| a.parse::<u32>().ok())
            .map(WindowId)
            .ok_or("needs a numeric ID")
    };
    match command {
        "open" => strip.open(id()?),
        "close" => strip.close(id()?),
        "focus-left" => strip.focus_left(),
        "focus-right" => strip.focus_right(),
        "move-left" => strip.move_left(),
        "move-right" => strip.move_right(),
        "cycle-width" => strip.cycle_width(),
        _ => return Err(format!("unknown command `{command}`")),
    }
    Ok(())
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
    Ok(Strip::new(Rect { x, y, w, h }, gap))
}

fn render(strip: &Strip) -> String {
    let mut text = String::new();
    for (id, r) in strip.frames() {
        let _ = writeln!(text, "frame {} {:.0} {:.0} {:.0} {:.0}", id.0, r.x, r.y, r.w, r.h);
    }
    let _ = match strip.focused() {
        Some(id) => writeln!(text, "focus {}", id.0),
        None => writeln!(text, "focus -"),
    };
    text
}
