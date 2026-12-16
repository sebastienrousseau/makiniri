// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The makiniri repository gate.
//!
//! `cargo xtask ci` runs every check CI runs, in one place, so CI and a
//! contributor's machine cannot disagree (`~/Code/AGENTS.md` section 2).
//! Each source check is a pure function over file contents, tested in
//! its module; this file only walks the tree and runs the tools.

mod checks;
mod walk;

use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};

const USAGE: &str = "usage: cargo xtask <ci|source|swift|standards>
  ci         every gate: Rust, sources, Swift, licences
  source     the source checks only (fast, no build)
  swift      build, test and lint the Swift package
  standards  fail when a newer standards release exists (network)";

fn main() -> ExitCode {
    let root = repo_root();
    let task = std::env::args().nth(1).unwrap_or_default();
    let result = match task.as_str() {
        "ci" => ci(&root),
        "source" => source(&root),
        "swift" => swift(&root),
        "standards" => standards(&root),
        _ => Err(USAGE.to_owned()),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("xtask: {message}");
            ExitCode::FAILURE
        }
    }
}

fn repo_root() -> PathBuf {
    let manifest = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    manifest
        .ancestors()
        .nth(2)
        .map_or_else(|| manifest.clone(), Path::to_path_buf)
}

fn ci(root: &Path) -> Result<(), String> {
    run(root, "cargo", &["fmt", "--all", "--check"])?;
    run(
        root,
        "cargo",
        &[
            "clippy",
            "--workspace",
            "--all-targets",
            "--locked",
            "--",
            "-D",
            "warnings",
        ],
    )?;
    run(root, "cargo", &["test", "--workspace", "--locked"])?;
    source(root)?;
    swift(root)?;
    run(root, "reuse", &["lint", "--quiet"])?;
    run(root, "typos", &[])?;
    println!("xtask ci: all gates passed");
    Ok(())
}

fn source(root: &Path) -> Result<(), String> {
    let files = walk::tracked_files(root)?;
    let mut failures = Vec::new();
    for rel in &files {
        let Ok(text) = std::fs::read_to_string(root.join(rel)) else {
            continue; // binary files carry their licence in REUSE.toml
        };
        failures.extend(checks::check_file(rel, &text));
    }
    let lock = std::fs::read_to_string(root.join("Cargo.lock")).map_err(|e| format!("Cargo.lock: {e}"))?;
    let baseline = std::fs::read_to_string(root.join(".dependency-baseline")).unwrap_or_default();
    failures.extend(checks::dependency_baseline(&lock, &baseline));
    report("source", &failures)
}

fn swift(root: &Path) -> Result<(), String> {
    let app = root.join("app");
    run(&app, "swift", &["build", "--build-tests"])?;
    run(&app, "swift", &["test", "--skip-build"])?;
    run(&app, "swift", &["build", "-Xswiftc", "-DMAKI_NO_PRIVATE_SYMBOLS"])?;
    run(root, "swiftlint", &["lint", "--strict", "--quiet", "app"])
}

fn standards(root: &Path) -> Result<(), String> {
    let pinned =
        std::fs::read_to_string(root.join(".standards-version")).map_err(|e| format!(".standards-version: {e}"))?;
    let out = Command::new("git")
        .args(["ls-remote", "--tags", "--refs", checks::STANDARDS_URL, "v*"])
        .output()
        .map_err(|e| format!("git ls-remote: {e}"))?;
    let listing = String::from_utf8_lossy(&out.stdout);
    match checks::standards_drift(&pinned, &listing) {
        None => Ok(()),
        Some(message) => Err(message),
    }
}

fn report(gate: &str, failures: &[String]) -> Result<(), String> {
    for failure in failures {
        eprintln!("  {failure}");
    }
    if failures.is_empty() {
        println!("xtask {gate}: ok");
        Ok(())
    } else {
        Err(format!("{gate}: {} problem(s)", failures.len()))
    }
}

fn run(dir: &Path, program: &str, args: &[&str]) -> Result<(), String> {
    println!("$ {program} {}", args.join(" "));
    let status = Command::new(program)
        .args(args)
        .current_dir(dir)
        .status()
        .map_err(|e| format!("{program}: {e}"))?;
    if status.success() {
        Ok(())
    } else {
        Err(format!("{program} {} failed: {status}", args.join(" ")))
    }
}
