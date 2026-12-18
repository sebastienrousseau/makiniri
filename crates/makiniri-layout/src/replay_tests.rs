// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Record and replay's tests.

use super::*;
use std::io::Cursor;

/// A writer that takes `left` writes, then refuses every one, as a disk
/// that fills or a pipe whose reader goes away.
struct Refusing {
    left: usize,
}

impl Write for Refusing {
    fn write(&mut self, bytes: &[u8]) -> std::io::Result<usize> {
        if self.left == 0 {
            return Err(std::io::ErrorKind::BrokenPipe.into());
        }
        self.left -= 1;
        Ok(bytes.len())
    }
    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

const COMMANDS: &str = "viewport 0 0 1200 800 12\nopen 1\nopen 2\nmove-left\nundo\n";

#[test]
fn a_recorded_session_replays_to_the_same_replies() {
    let mut replies = Vec::new();
    let mut trace = Vec::new();
    serve(&mut Cursor::new(COMMANDS), &mut replies, Some(&mut trace)).expect("serves");
    let trace = String::from_utf8(trace).expect("UTF-8");
    assert_eq!(trace, format!("{HEADER}\n{COMMANDS}"));
    assert_eq!(replay(&trace), String::from_utf8(replies).expect("UTF-8"));
    assert_eq!(replay(&trace), replay(&trace), "replay is deterministic");
}

#[test]
fn serving_without_a_record_writes_none() {
    let mut replies = Vec::new();
    serve(&mut Cursor::new("open 1\n"), &mut replies, None).expect("serves");
    assert_eq!(replies, b"error send viewport first\nend\n");
}

#[test]
fn a_trace_that_cannot_be_written_is_an_error_and_a_gone_reader_ends_serving() {
    let mut replies = Vec::new();
    for left in [0, 1] {
        let mut refusing = Refusing { left };
        assert!(serve(&mut Cursor::new(COMMANDS), &mut replies, Some(&mut refusing)).is_err());
        assert!(replies.is_empty(), "nothing is served unrecorded");
    }
    let mut trace = Vec::new();
    serve(&mut Cursor::new(COMMANDS), &mut Refusing { left: 0 }, Some(&mut trace)).expect("ends quietly");
    let written = String::from_utf8(trace).expect("UTF-8");
    assert_eq!(
        written,
        format!("{HEADER}\nviewport 0 0 1200 800 12\n"),
        "the header and the first line"
    );
}
