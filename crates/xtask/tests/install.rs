// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! `make install` and `make uninstall` (scorecard C3), run against a
//! scratch prefix, state folder and a stand-in app, never the person's
//! own: settings and the Accessibility grant are left alone here.
//! Makiniri and the script are macOS only (`codesign`, `ditto`,
//! `tccutil`), so these run in the macOS gate, not the Linux MSRV build.
#![cfg(target_os = "macos")]

use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Output};

fn root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../..")
}

/// A scratch folder holding a signed stand-in for `build/Makiniri.app`.
fn scratch(name: &str) -> std::io::Result<PathBuf> {
    let dir = std::env::temp_dir().join(format!("makiniri-install-{name}-{}", std::process::id()));
    let _ = fs::remove_dir_all(&dir);
    let macos = dir.join("build/Makiniri.app/Contents/MacOS");
    fs::create_dir_all(&macos)?;
    fs::copy("/usr/bin/true", macos.join("Makiniri"))?;
    let signed = Command::new("codesign")
        .args(["--force", "--sign", "-"])
        .arg(dir.join("build/Makiniri.app"))
        .output()?;
    assert!(signed.status.success());
    Ok(dir)
}

fn run(dir: &Path, task: &str) -> std::io::Result<Output> {
    Command::new(root().join("scripts/install.sh"))
        .arg(task)
        .env("MAKINIRI_APP", dir.join("build/Makiniri.app"))
        .env("PREFIX", dir.join("Applications"))
        .env("MAKINIRI_STATE", dir.join("state"))
        .env(
            "MAKINIRI_PROCESS",
            format!("makiniri-not-running-{}", std::process::id()),
        )
        .env("MAKINIRI_KEEP_SETTINGS", "1")
        .output()
}

fn said(out: &Output) -> String {
    format!(
        "{}{}",
        String::from_utf8_lossy(&out.stdout),
        String::from_utf8_lossy(&out.stderr)
    )
}

#[test]
fn install_then_uninstall_leaves_nothing_behind() {
    let dir = scratch("clean").expect("scratch");
    let out = run(&dir, "install").expect("install.sh runs");
    assert!(out.status.success(), "{}", said(&out));
    assert!(dir.join("Applications/Makiniri.app/Contents/MacOS/Makiniri").is_file());
    fs::create_dir_all(dir.join("state")).expect("state folder");
    fs::write(dir.join("state/tiling.lock"), "").expect("lock");
    let out = run(&dir, "uninstall").expect("install.sh runs");
    assert!(out.status.success(), "{}", said(&out));
    assert!(!dir.join("Applications/Makiniri.app").exists());
    assert!(!dir.join("state").exists());
    let again = run(&dir, "uninstall").expect("install.sh runs");
    assert!(
        again.status.success(),
        "uninstalling twice is not an error: {}",
        said(&again)
    );
    fs::remove_dir_all(dir).expect("clean up");
}

#[test]
fn uninstall_keeps_a_journal_of_windows_not_yet_put_back() {
    let dir = scratch("journal").expect("scratch");
    assert!(run(&dir, "install").expect("install.sh runs").status.success());
    for name in ["journal.json", "journal.previous.json"] {
        fs::create_dir_all(dir.join("state")).expect("state folder");
        fs::write(dir.join("state").join(name), "{}").expect("journal");
        let out = run(&dir, "uninstall").expect("install.sh runs");
        assert!(!out.status.success(), "{name}");
        assert!(said(&out).contains("Rescue Windows"), "{}", said(&out));
        assert!(dir.join("state").join(name).exists() && dir.join("Applications/Makiniri.app").exists());
        fs::remove_file(dir.join("state").join(name)).expect("journal");
    }
    fs::remove_dir_all(dir).expect("clean up");
}

#[test]
fn nothing_changes_while_makiniri_runs_or_without_a_build() {
    let dir = scratch("refusals").expect("scratch");
    let mut running = Command::new("sleep").arg("30").spawn().expect("a stand-in process");
    let out = Command::new(root().join("scripts/install.sh"))
        .arg("install")
        .env("MAKINIRI_APP", dir.join("build/Makiniri.app"))
        .env("PREFIX", dir.join("Applications"))
        .env("MAKINIRI_PROCESS", "sleep")
        .output()
        .expect("install.sh runs");
    running.kill().expect("stop the stand-in");
    let _ = running.wait();
    assert!(
        !out.status.success() && said(&out).contains("Quit Makiniri"),
        "{}",
        said(&out)
    );
    assert!(!dir.join("Applications").exists());
    fs::remove_dir_all(dir.join("build")).expect("no build");
    let out = run(&dir, "install").expect("install.sh runs");
    assert!(
        !out.status.success() && said(&out).contains("make bundle"),
        "{}",
        said(&out)
    );
    let out = run(&dir, "sideways").expect("install.sh runs");
    assert!(!out.status.success() && said(&out).contains("usage"), "{}", said(&out));
    fs::remove_dir_all(dir).expect("clean up");
}
