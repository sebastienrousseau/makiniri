// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The gate's command line, run as `cargo xtask` runs it.

use std::process::Command;

fn xtask(task: &str) -> std::io::Result<std::process::Output> {
    Command::new(env!("CARGO_BIN_EXE_xtask")).arg(task).output()
}

#[test]
fn an_unknown_task_prints_the_usage_and_fails() {
    let out = xtask("fly").expect("xtask runs");
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("usage: cargo xtask"));
}

#[test]
fn the_source_checks_pass_on_this_tree() {
    let out = xtask("source").expect("xtask runs");
    assert!(out.status.success(), "{}", String::from_utf8_lossy(&out.stderr));
    assert!(String::from_utf8_lossy(&out.stdout).contains("xtask source: ok"));
}
