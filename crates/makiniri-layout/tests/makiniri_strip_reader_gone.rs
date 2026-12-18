// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! `makiniri-strip` stops when the process reading it goes away. Alone in its
//! own test binary: a child spawned by a parallel test can hold the
//! dropped pipe open for a moment, which made this flaky beside others.

use std::io::Write;
use std::process::{Command, Stdio};

#[test]
fn stops_when_its_reader_goes_away() {
    let mut child = Command::new(env!("CARGO_BIN_EXE_makiniri-strip"))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .expect("makiniri-strip starts");
    drop(child.stdout.take());
    let mut stdin = child.stdin.take().expect("stdin");
    let _ = stdin.write_all(b"viewport 0 0 1200 800 12\n");
    // Keep writing until makiniri-strip, failing to reply, exits and closes
    // its input; a write that succeeded only shows it had not yet failed.
    let wrote = (0..100_000)
        .take_while(|_| stdin.write_all(b"focus-left\n").is_ok())
        .count();
    drop(stdin);
    assert!(child.wait().expect("exit").success());
    assert!(
        wrote < 100_000,
        "makiniri-strip kept reading after its reader went away"
    );
}
