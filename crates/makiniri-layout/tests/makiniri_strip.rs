// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! `makiniri-strip` as the strip preview runs it: a child process on pipes.

use std::io::{BufRead, BufReader, Write};
use std::process::{Command, Stdio};

fn spawn() -> std::io::Result<std::process::Child> {
    Command::new(env!("CARGO_BIN_EXE_makiniri-strip"))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
}

#[test]
fn replies_to_each_line_and_exits_at_end_of_input() {
    let mut child = spawn().expect("makiniri-strip starts");
    let mut stdin = child.stdin.take().expect("stdin");
    writeln!(stdin, "viewport 0 0 1200 800 12\nopen 7").expect("write");
    drop(stdin);
    let out = BufReader::new(child.stdout.take().expect("stdout"));
    let lines: Vec<String> = out.lines().map_while(Result::ok).collect();
    assert_eq!(lines, ["focus -", "end", "frame 7 12 12 582 776", "focus 7", "end"]);
    assert!(child.wait().expect("exit").success());
}

#[test]
fn stops_at_a_line_that_is_not_utf8() {
    let mut child = spawn().expect("makiniri-strip starts");
    let mut stdin = child.stdin.take().expect("stdin");
    stdin.write_all(b"\xff\nviewport 0 0 1200 800 12\n").expect("write");
    drop(stdin);
    let out = child.wait_with_output().expect("exit");
    assert!(out.status.success());
    assert_eq!(out.stdout, b"");
}
