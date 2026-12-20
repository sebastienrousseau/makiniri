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
    assert_eq!(
        lines,
        [
            "workspace 0 1",
            "revision 0",
            "focus -",
            "end",
            "frame 7 12 12 582 776",
            "column 0 1",
            "workspace 0 1",
            "revision 1",
            "focus 7",
            "end"
        ]
    );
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

#[test]
fn records_a_private_trace_that_replays_to_the_same_replies() {
    use std::os::unix::fs::PermissionsExt;
    let folder = std::env::temp_dir().join(format!("makiniri-trace-{}", std::process::id()));
    std::fs::create_dir_all(&folder).expect("a folder");
    let trace = folder.join("session.trace");
    let mut child = Command::new(env!("CARGO_BIN_EXE_makiniri-strip"))
        .args(["--record", trace.to_str().expect("a path")])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .expect("makiniri-strip starts");
    let mut stdin = child.stdin.take().expect("stdin");
    writeln!(stdin, "viewport 0 0 1200 800 12\nopen 7\nopen 8\nmove-left").expect("write");
    drop(stdin);
    let served = child.wait_with_output().expect("exit");
    assert!(served.status.success());
    let mode = std::fs::metadata(&trace).expect("the trace").permissions().mode();
    assert_eq!(mode & 0o777, 0o600, "only its owner reads a trace");
    let replayed = Command::new(env!("CARGO_BIN_EXE_makiniri-strip"))
        .args(["--replay", trace.to_str().expect("a path")])
        .output()
        .expect("replays");
    assert!(replayed.status.success());
    assert_eq!(replayed.stdout, served.stdout);
    std::fs::remove_dir_all(&folder).expect("clean up");
}

#[test]
fn a_wrong_argument_or_a_missing_trace_fails_with_a_reason() {
    for args in [
        &["--replay", "/nonexistent/trace"][..],
        &["--config", "/nonexistent/config.kdl"],
        &["--record", "/nonexistent/x/trace"],
        &["--bogus"],
    ] {
        let out = Command::new(env!("CARGO_BIN_EXE_makiniri-strip"))
            .args(args)
            .stdin(Stdio::null())
            .output()
            .expect("runs");
        assert!(!out.status.success(), "{args:?}");
        assert!(
            String::from_utf8_lossy(&out.stderr).starts_with("makiniri-strip: "),
            "{args:?}"
        );
    }
}

#[test]
fn help_lists_every_command_from_the_registry() {
    let out = Command::new(env!("CARGO_BIN_EXE_makiniri-strip"))
        .arg("--help")
        .stdin(Stdio::null())
        .output()
        .expect("runs");
    assert!(out.status.success());
    assert_eq!(String::from_utf8_lossy(&out.stdout), makiniri_layout::actions::help());
}

#[test]
fn config_prints_the_settings_then_the_report() {
    let seed = concat!(env!("CARGO_MANIFEST_DIR"), "/../../fuzz/seeds/config_kdl/makiniri.kdl");
    let out = Command::new(env!("CARGO_BIN_EXE_makiniri-strip"))
        .args(["--config", seed])
        .output()
        .expect("runs");
    assert!(out.status.success());
    let text = String::from_utf8_lossy(&out.stdout);
    assert!(text.starts_with("set gaps 12\n"), "{text}");
    assert!(text.ends_with("report 24 applied binds.Mod+Shift+1\n"), "{text}");
}
