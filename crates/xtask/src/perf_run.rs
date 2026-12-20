// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Driving the real-app latency gate (`make perf`, plan P1.13): for each
//! app the budgets name, tile fixture apps A and B with that app's
//! windows (`--pid`), drive a fixed sequence through `Makiniri msg`,
//! stop (every window goes back), and judge the reports with
//! [`crate::perf`]. Tested against a stand-in for Makiniri.

use crate::perf;
use std::path::Path;
use std::process::{Command, Stdio};
use std::thread::sleep;
use std::time::Duration;

/// One gate run: the Makiniri binary and the build folder holding the
/// fixture apps, where the reports go, the rounds of actions, the pause
/// after an action, and how many 0.2 s looks a launch may take.
pub struct Run<'a> {
    pub bin: &'a Path,
    pub build: &'a Path,
    pub out: &'a Path,
    pub rounds: usize,
    pub step: Duration,
    pub patience: usize,
}

/// Run every app in `apps` against `budgets`; print a row per budget and
/// return what fails.
pub fn gate(run: &Run<'_>, budgets: &[perf::Budget], apps: &[String]) -> Result<Vec<String>, String> {
    at(std::fs::create_dir_all(run.out), run.out)?;
    let fixtures = launch_fixtures(run)?;
    let mut failures = Vec::new();
    for app in apps {
        let glide = app_run(run, app, &fixtures, true)?;
        let direct = app_run(run, app, &fixtures, false)?;
        let found = perf::merge(&glide, &direct);
        for budget in budgets.iter().filter(|b| &b.app == app) {
            let summary = found.iter().find(|s| s.app == budget.app && s.kind == budget.kind);
            println!("{}", perf::row(budget, summary));
            failures.extend(perf::judge(budget, summary, perf::superseded(&direct, app)));
        }
    }
    for pid in fixtures {
        quiet(Command::new("kill").arg(pid.to_string()));
    }
    Ok(failures)
}

/// Open fixture apps A and B and return their pids once their windows show.
fn launch_fixtures(run: &Run<'_>) -> Result<Vec<u32>, String> {
    ["A", "B"]
        .iter()
        .map(|name| {
            let app = run.build.join(format!("Makiniri Fixture {name}.app"));
            quiet(Command::new("/usr/bin/open").args(["-g", "-n"]).arg(&app));
            let id = format!("com.sebastienrousseau.makiniri.fixture.{name}");
            (0..run.patience)
                .find_map(|_| {
                    sleep(Duration::from_millis(200));
                    perf::pid_of(&listing(run.bin), &id)
                })
                .ok_or(format!("{id}: no window within {} looks", run.patience))
        })
        .collect()
}

/// One app's run, the glide on or off: its output, kept in
/// `APP-glide.txt` or `APP-direct.txt`; empty when the app shows no
/// window on this Desktop, which the verdict names as not measured.
fn app_run(run: &Run<'_>, app: &str, fixtures: &[u32], glide: bool) -> Result<String, String> {
    let Some(pid) = perf::pid_of(&listing(run.bin), app) else {
        println!("{app}: no window on this Desktop; open one to measure it");
        return Ok(String::new());
    };
    let dir = run.out.join("run");
    let _ = std::fs::remove_dir_all(&dir); // a first run has none
    let config = if glide { "" } else { "animations {\n    off\n}\n" };
    let made = std::fs::create_dir_all(dir.join("config"));
    at(
        made.and_then(|()| std::fs::write(dir.join("config/config.kdl"), config)),
        &dir,
    )?;
    let socket = dir.join("s.sock");
    let log = run
        .out
        .join(format!("{app}-{}.txt", if glide { "glide" } else { "direct" }));
    let opened = std::fs::File::create(&log);
    let (stdout, stderr) = at(opened.and_then(|f| f.try_clone().map(|g| (f, g))), &log)?;
    let pids: Vec<String> = fixtures
        .iter()
        .chain([&pid])
        .flat_map(|p| ["--pid".to_owned(), p.to_string()])
        .collect();
    let msg = |args: &[&str]| {
        quiet(
            Command::new(run.bin)
                .arg("msg")
                .args(args)
                .env("MAKINIRI_SOCKET", &socket),
        )
    };
    let tiling = Command::new(run.bin)
        .args(["--tile", "--latency"])
        .args(&pids)
        .env("MAKINIRI_STATE", dir.join("state"))
        .env("MAKINIRI_CONFIG", dir.join("config"))
        .env("MAKINIRI_SOCKET", &socket)
        .stdout(stdout)
        .stderr(stderr)
        .spawn();
    let ran = tiling.map(|mut child| {
        // Driven once it answers; if it never does, the report says so.
        let _ = (0..run.patience).any(|_| {
            sleep(Duration::from_millis(200));
            msg(&["revision"])
        });
        drive(&msg, run.rounds, run.step);
        quiet(Command::new("kill").args(["-INT", &child.id().to_string()]));
        let _ = child.wait(); // ours and not yet waited on, so it cannot fail
    });
    at(ran.and_then(|()| std::fs::read_to_string(&log)), &log)
}

/// The fixed sequence: scrolls of the strip, a swap and back, a width
/// change and back, `step` apart (half as long again after a width
/// change, which an app answers by relaying itself out).
fn drive(msg: &dyn Fn(&[&str]) -> bool, rounds: usize, step: Duration) {
    let steps = [
        "focus-right",
        "focus-right",
        "focus-left",
        "focus-left",
        "move-right",
        "move-left",
    ];
    for _ in 0..rounds {
        for action in steps {
            msg(&["action", action]);
            sleep(step);
        }
        for action in ["cycle-width", "cycle-width-back"] {
            msg(&["action", action]);
            sleep(step * 3 / 2);
        }
    }
}

/// `Makiniri --list`: the tileable windows on screen, by pid and app.
fn listing(bin: &Path) -> String {
    Command::new(bin)
        .arg("--list")
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).into_owned())
        .unwrap_or_default()
}

/// Run quietly; whether it succeeded.
pub fn quiet(command: &mut Command) -> bool {
    command
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok_and(|s| s.success())
}

/// An I/O result, its error naming `path`.
pub fn at<T>(result: std::io::Result<T>, path: &Path) -> Result<T, String> {
    result.map_err(|e| format!("{}: {e}", path.display()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;
    use std::path::PathBuf;

    /// A stand-in for Makiniri: lists two fixture windows and one app's
    /// (pids no process can have), answers `msg` once tiling, and on
    /// Control-C prints a report, its shown line only with the glide off.
    const STAND_IN: &str = r#"#!/bin/sh
case "$1" in
  --list) printf '99999901 com.sebastienrousseau.makiniri.fixture.A 0 0 9 9\n'
          printf '99999902 com.sebastienrousseau.makiniri.fixture.B 0 0 9 9\n'
          printf '99999903 com.example.app 0 0 9 9\n' ;;
  msg) [ -e "$MAKINIRI_SOCKET" ] ;;
  --tile) touch "$MAKINIRI_SOCKET"
    if grep -q off "$MAKINIRI_CONFIG/config.kdl"; then
      kind=shown
    else
      kind=moves
    fi
    trap 'echo "Makiniri: com.example.app $kind attempts 20 success 20 refused 0 timeout 0 p50 1us p95 2us p99 2us worst 2us"; exit 0' INT
    while :; do sleep 0.02; done ;;
esac
"#;

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("xtask-perf-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let bin = dir.join("Makiniri");
        std::fs::write(&bin, STAND_IN).unwrap();
        std::fs::set_permissions(&bin, std::fs::Permissions::from_mode(0o755)).unwrap();
        dir
    }

    fn budget(kind: &str, p95_us: u64) -> perf::Budget {
        perf::Budget {
            app: "com.example.app".into(),
            class: "Test".into(),
            kind: kind.into(),
            p95_us,
        }
    }

    #[test]
    fn each_app_is_driven_twice_and_judged() {
        let dir = scratch("gate");
        let (bin, out) = (dir.join("Makiniri"), dir.join("out"));
        let run = Run {
            bin: &bin,
            build: &dir,
            out: &out,
            rounds: 1,
            step: Duration::ZERO,
            patience: 25,
        };
        let budgets = [budget("moves", 2), budget("shown", 1), budget("writes", 5)];
        let apps = ["com.example.app".to_owned(), "com.example.none".to_owned()];
        let failures = gate(&run, &budgets, &apps).unwrap();
        assert_eq!(
            failures,
            [
                "com.example.app shown (Test): p95 2 us over its budget 1 us",
                "com.example.app writes (Test): not measured",
            ]
        );
        let glide = std::fs::read_to_string(out.join("com.example.app-glide.txt")).unwrap();
        assert!(glide.contains(" moves ") && !glide.contains(" shown "));
        assert!(!out.join("com.example.none-glide.txt").exists(), "no window, no run");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_fixture_that_never_shows_and_a_folder_that_cannot_be_made_are_named() {
        let dir = scratch("errors");
        let run = Run {
            bin: &dir.join("none"),
            build: &dir,
            out: &dir.join("out"),
            rounds: 0,
            step: Duration::ZERO,
            patience: 1,
        };
        let error = gate(&run, &[], &[]).unwrap_err();
        assert_eq!(
            error,
            "com.sebastienrousseau.makiniri.fixture.A: no window within 1 looks"
        );
        let file = dir.join("Makiniri");
        let blocked = Run {
            out: &file.join("out"),
            ..run
        };
        assert!(gate(&blocked, &[], &[]).unwrap_err().contains("Makiniri/out: "));
        std::fs::remove_dir_all(&dir).unwrap();
    }

    /// A run folder or a report that cannot be written stops the gate,
    /// named, for the glide's run and for the direct one.
    #[test]
    fn a_run_that_cannot_write_is_named() {
        let dir = scratch("unwritable");
        let (bin, out) = (dir.join("Makiniri"), dir.join("out"));
        let run = Run {
            bin: &bin,
            build: &dir,
            out: &out,
            rounds: 0,
            step: Duration::ZERO,
            patience: 25,
        };
        let apps = ["com.example.app".to_owned()];
        std::fs::create_dir_all(&out).unwrap();
        std::fs::write(out.join("run"), "").unwrap();
        assert!(
            gate(&run, &[], &apps).unwrap_err().contains("out/run: "),
            "a file where the run folder goes"
        );
        std::fs::remove_file(out.join("run")).unwrap();
        std::fs::create_dir_all(out.join("com.example.app-direct.txt")).unwrap();
        assert!(
            gate(&run, &[], &apps)
                .unwrap_err()
                .contains("com.example.app-direct.txt: ")
        );
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
