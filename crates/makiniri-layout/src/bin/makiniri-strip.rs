// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip model over stdin and stdout, one command per line, for the
//! app and the strip preview. The protocol lives in
//! `makiniri_layout::protocol`; this only moves lines. It stops at end of
//! input, at a line that is not UTF-8, or when its reader goes away.
//!
//! `--record FILE` also writes each line received to FILE, a trace;
//! `--replay FILE` prints the replies to a trace and exits (plan P1.11);
//! `--config FILE` prints what a config file (Makiniri's or niri's) sets
//! and how each of its nodes was read, and exits;
//! `--help` prints every command, from the action registry.

use makiniri_layout::{actions, config, replay};
use std::fs::{File, OpenOptions};
use std::io::Write;
use std::os::unix::fs::OpenOptionsExt;
use std::process::ExitCode;

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let done = match args.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        [] => replay::serve(&mut std::io::stdin().lock(), &mut std::io::stdout().lock(), None),
        ["--record", path] => OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(true)
            .mode(0o600)
            .open(path)
            .and_then(|mut trace: File| {
                replay::serve(
                    &mut std::io::stdin().lock(),
                    &mut std::io::stdout().lock(),
                    Some(&mut trace),
                )
            }),
        ["--help"] => std::io::stdout().lock().write_all(actions::help().as_bytes()),
        ["--config", path] => std::fs::read_to_string(path)
            .and_then(|text| std::io::stdout().lock().write_all(config::render(&text).as_bytes())),
        ["--replay", path] => std::fs::read_to_string(path)
            .and_then(|trace| std::io::stdout().lock().write_all(replay::replay(&trace).as_bytes())),
        _ => Err(std::io::Error::other(
            "usage: makiniri-strip [--record FILE | --replay FILE | --config FILE | --help]",
        )),
    };
    match done {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("makiniri-strip: {error}");
            ExitCode::FAILURE
        }
    }
}
