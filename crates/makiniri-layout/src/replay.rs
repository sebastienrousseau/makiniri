// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Record and replay (plan P1.11). A trace is the command lines a client
//! sent the model, one per line, as `makiniri-strip --record` wrote them;
//! a line starting with `#` is a note. It holds window numbers, displays
//! and sizes, never a title, an OS handle or a time. Replaying it gives
//! the same replies, byte for byte, on any machine: the model reads no
//! clock and no randomness, and iterates nothing in an unordered way.

use crate::protocol::Session;
use std::io::{BufRead, Write};

/// The first line of every trace: the format and its version.
pub const HEADER: &str = "# makiniri trace 1";

/// Every reply the model gives to `trace`, in order.
#[must_use]
pub fn replay(trace: &str) -> String {
    let mut session = Session::default();
    trace
        .lines()
        .filter(|line| !line.starts_with('#'))
        .map(|line| session.handle(line).to_owned())
        .collect()
}

/// Serve the model over `input` and `output`, one reply per line, until
/// input ends, a line is not UTF-8 or the reader goes away; with a
/// `record` writer, write the header and then each line received.
///
/// # Errors
///
/// When the trace cannot be written.
pub fn serve(
    input: &mut dyn BufRead,
    output: &mut dyn Write,
    mut record: Option<&mut dyn Write>,
) -> std::io::Result<()> {
    let mut note = |line: &str| match record.as_mut() {
        Some(trace) => trace
            .write_all(format!("{line}\n").as_bytes())
            .and_then(|()| trace.flush()),
        None => Ok(()),
    };
    note(HEADER)?;
    let mut session = Session::default();
    for line in input.lines().map_while(Result::ok) {
        note(&line)?;
        let sent = output
            .write_all(session.handle(&line).as_bytes())
            .and_then(|()| output.flush());
        if sent.is_err() {
            break;
        }
    }
    Ok(())
}

#[cfg(test)]
#[path = "replay_tests.rs"]
mod tests;
