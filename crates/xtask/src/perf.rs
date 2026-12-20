// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The real-app latency gate (`cargo xtask perf`, plan P0.2 and P1.13):
//! what `.perf-budgets` allows each app, what `Makiniri --tile --latency`
//! reported, and the verdict. Runs on the trusted test machine only, as
//! it moves the owner's real windows; CI runs these functions' tests.

/// The kinds of timing `--latency` reports: whole frames, moves alone,
/// and a moved window shown at its frame by the window server.
pub const KINDS: [&str; 3] = ["writes", "moves", "shown"];

/// The fewest timed samples a p95 is judged on: under 20, nearest-rank
/// p95 is the worst sample (F28), and one slow write decides it.
pub const MIN_TIMED: u64 = 20;

/// The plan's interaction target (P1.13): an app over it at p95 is named,
/// as the app's own time, whatever its budget.
pub const TARGET_US: u64 = 10_000;

/// One budget line: an app, its class, a kind, and the p95 it may not
/// exceed, in microseconds.
#[derive(Debug, PartialEq, Eq)]
pub struct Budget {
    pub app: String,
    pub class: String,
    pub kind: String,
    pub p95_us: u64,
}

/// One `--latency` line for an app and a kind.
#[derive(Debug, PartialEq, Eq)]
pub struct Summary {
    pub app: String,
    pub kind: String,
    pub attempts: u64,
    pub success: u64,
    pub p95_us: Option<u64>,
}

/// `.perf-budgets`: `app class kind p95_us`, tab-separated, `#` comments.
pub fn parse_budgets(text: &str) -> Result<Vec<Budget>, String> {
    let lines = text.lines().enumerate().map(|(i, line)| (i + 1, line.trim()));
    let lines = lines.filter(|(_, line)| !line.is_empty() && !line.starts_with('#'));
    lines
        .map(|(n, line)| budget(line).ok_or(format!(".perf-budgets:{n}: expected `app class kind p95_us`")))
        .collect()
}

fn budget(line: &str) -> Option<Budget> {
    let fields: Vec<&str> = line.split('\t').collect();
    let [app, class, kind, p95] = fields[..] else {
        return None;
    };
    let p95_us = p95.parse().ok()?;
    KINDS.contains(&kind).then(|| Budget {
        app: app.into(),
        class: class.into(),
        kind: kind.into(),
        p95_us,
    })
}

/// The apps the budgets name, in file order, each once.
pub fn apps(budgets: &[Budget]) -> Vec<String> {
    let mut apps: Vec<String> = Vec::new();
    for budget in budgets {
        if !apps.contains(&budget.app) {
            apps.push(budget.app.clone());
        }
    }
    apps
}

/// `Makiniri --list`: the pid showing a window of `app`, if any.
pub fn pid_of(listing: &str, app: &str) -> Option<u32> {
    listing.lines().find_map(|line| {
        let (pid, rest) = line.split_once(' ')?;
        (rest.split(' ').next() == Some(app))
            .then(|| pid.parse().ok())
            .flatten()
    })
}

/// The `--latency` lines: `Makiniri: APP KIND attempts N success N
/// refused N timeout N p50 Xus p95 Xus p99 Xus worst Xus`.
pub fn parse_report(output: &str) -> Vec<Summary> {
    output.lines().filter_map(summary).collect()
}

fn summary(line: &str) -> Option<Summary> {
    let fields: Vec<&str> = line.strip_prefix("Makiniri: ")?.split(' ').collect();
    let [
        app,
        kind,
        "attempts",
        attempts,
        "success",
        success,
        _,
        _,
        _,
        _,
        "p50",
        _,
        "p95",
        p95,
        ..,
    ] = fields[..]
    else {
        return None;
    };
    Some(Summary {
        app: app.into(),
        kind: kind.into(),
        attempts: attempts.parse().ok()?,
        success: success.parse().ok()?,
        p95_us: p95.strip_suffix("us").and_then(|v| v.parse().ok()),
    })
}

/// One app's two runs as one report: its writes and moves from the run
/// with the glide (what a person sees by default), and when its windows
/// showed from the run without it, so that time is the app's and the
/// window server's, not the glide's planned 0.16 s.
pub fn merge(glide: &str, direct: &str) -> Vec<Summary> {
    let mut found: Vec<Summary> = parse_report(glide).into_iter().filter(|s| s.kind != "shown").collect();
    found.extend(parse_report(direct).into_iter().filter(|s| s.kind == "shown"));
    found
}

/// `Makiniri: APP shown superseded N`: the waits a newer layout ended.
pub fn superseded(output: &str, app: &str) -> u64 {
    let prefix = format!("Makiniri: {app} shown superseded ");
    output
        .lines()
        .find_map(|line| line.strip_prefix(&prefix)?.parse().ok())
        .unwrap_or(0)
}

/// What fails the gate for one budget. Not measured; under 95% of the
/// attempts succeeding (a speed figure over a few successes hides the
/// failures, F28); under [`MIN_TIMED`] timed; more than a tenth of the shown waits superseded (the
/// run went faster than the windows could show); or p95 over budget.
pub fn judge(budget: &Budget, found: Option<&Summary>, superseded: u64) -> Option<String> {
    let name = format!("{} {} ({})", budget.app, budget.kind, budget.class);
    let Some(found) = found else {
        return Some(format!("{name}: not measured"));
    };
    if found.attempts == 0 || found.success * 20 < found.attempts * 19 {
        return Some(format!(
            "{name}: {} of {} succeeded, under 95%",
            found.success, found.attempts
        ));
    }
    if found.success < MIN_TIMED {
        return Some(format!(
            "{name}: {} timed, under {MIN_TIMED}: its p95 would be its worst",
            found.success
        ));
    }
    if budget.kind == "shown" && superseded * 10 > found.attempts {
        return Some(format!(
            "{name}: {superseded} waits superseded against {} timed",
            found.attempts
        ));
    }
    match found.p95_us {
        Some(p95) if p95 <= budget.p95_us => None,
        p95 => Some(format!(
            "{name}: p95 {} us over its budget {} us",
            p95.unwrap_or(0),
            budget.p95_us
        )),
    }
}

/// One line per budget for the run's table: app, kind, measured p95,
/// budget, and whether the app is over the plan's target.
pub fn row(budget: &Budget, found: Option<&Summary>) -> String {
    let p95 = found.and_then(|s| s.p95_us);
    let shown = p95.map_or_else(|| "-".to_owned(), |v| v.to_string());
    let over = if budget.kind != "shown" && p95.is_some_and(|v| v > TARGET_US) {
        "  over the 10 ms target (the app's own time)"
    } else {
        ""
    };
    format!(
        "{:<36} {:<6} {:<8} p95 {:>7} us  budget {:>7} us{over}",
        budget.app, budget.kind, budget.class, shown, budget.p95_us
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    const REPORT: &str = "Makiniri: tiling 3 windows.
Makiniri: com.example.a writes attempts 40 success 40 refused 0 timeout 0 p50 900us p95 9000us p99 9500us worst 9900us
Makiniri: com.example.a moves attempts 100 success 99 refused 1 timeout 0 p50 400us p95 4000us p99 5000us worst 6000us
Makiniri: com.example.a shown attempts 20 success 20 refused 0 timeout 0 p50 170ms p95 200000us p99 - worst -
Makiniri: com.example.b moves attempts 10 success 0 refused 10 timeout 0 p50 - p95 - p99 - worst -
Makiniri: com.example.a shown superseded 3
Makiniri: restored 3 windows";

    fn line(app: &str, kind: &str, p95_us: u64) -> Budget {
        Budget {
            app: app.into(),
            class: "Test".into(),
            kind: kind.into(),
            p95_us,
        }
    }

    #[test]
    fn budgets_are_read_and_a_bad_line_is_named() {
        let text = "# app\tclass\tkind\tp95\n\ncom.example.a\tAppKit\tmoves\t5000\ncom.example.a\tAppKit\tshown\t1\n";
        let appkit = |kind, p95_us| Budget {
            class: "AppKit".into(),
            ..line("com.example.a", kind, p95_us)
        };
        assert_eq!(
            parse_budgets(text).unwrap(),
            [appkit("moves", 5000), appkit("shown", 1)]
        );
        assert_eq!(
            parse_budgets("a\tb\tjumps\t5").unwrap_err(),
            ".perf-budgets:1: expected `app class kind p95_us`"
        );
        assert!(parse_budgets("a\tb\tmoves\tfast").is_err());
        assert!(parse_budgets("a b moves 5").is_err());
    }

    #[test]
    fn apps_come_once_in_file_order() {
        let budgets = [line("b", "moves", 1), line("a", "moves", 1), line("b", "shown", 1)];
        assert_eq!(apps(&budgets), ["b", "a"]);
    }

    #[test]
    fn a_pid_is_found_by_its_app() {
        let listing = "11248 net.kovidgoyal.kitty 708 38 692 835\n900 com.apple.Safari 0 0 10 10\nbad line\nnone\n";
        assert_eq!(pid_of(listing, "com.apple.Safari"), Some(900));
        assert_eq!(pid_of(listing, "com.example.none"), None);
        assert_eq!(pid_of(listing, "line"), None, "a pid that is not a number");
    }

    #[test]
    fn report_lines_are_read_and_others_skipped() {
        let found = parse_report(REPORT);
        assert_eq!(found.len(), 4);
        assert_eq!(
            found[0],
            Summary {
                app: "com.example.a".into(),
                kind: "writes".into(),
                attempts: 40,
                success: 40,
                p95_us: Some(9000),
            }
        );
        assert_eq!(found[3].p95_us, None);
        assert_eq!(superseded(REPORT, "com.example.a"), 3);
        assert_eq!(superseded(REPORT, "com.example.b"), 0);
        assert_eq!(
            parse_report("Makiniri: x moves attempts many success 1 refused 0 timeout 0 p50 - p95 -"),
            []
        );
        let report = "Makiniri: x moves attempts 1 success all refused 0 timeout 0 p50 - p95 - p99 - worst -\n\
                      x moves attempts 1 success 1 refused 0 timeout 0 p50 - p95 - p99 - worst -";
        assert_eq!(
            parse_report(report),
            [],
            "a count that is not a number, a line not Makiniri's"
        );
    }

    #[test]
    fn writes_and_moves_come_from_the_glide_and_shown_from_the_direct_run() {
        let direct = "Makiniri: com.example.a shown attempts 5 success 5 refused 0 timeout 0 \
                      p50 9us p95 9us p99 9us worst 9us\n\
                      Makiniri: com.example.a moves attempts 1 success 1 refused 0 timeout 0 \
                      p50 1us p95 1us p99 1us worst 1us";
        let found = merge(REPORT, direct);
        let kinds: Vec<(&str, Option<u64>)> = found.iter().map(|s| (s.kind.as_str(), s.p95_us)).collect();
        assert_eq!(
            kinds,
            [
                ("writes", Some(9000)),
                ("moves", Some(4000)),
                ("moves", None),
                ("shown", Some(9))
            ]
        );
    }

    #[test]
    fn each_failure_is_named_and_within_budget_passes() {
        let found = parse_report(REPORT);
        assert_eq!(judge(&line("com.example.a", "moves", 4000), Some(&found[1]), 0), None);
        assert_eq!(
            judge(&line("com.example.a", "moves", 3999), Some(&found[1]), 0).unwrap(),
            "com.example.a moves (Test): p95 4000 us over its budget 3999 us"
        );
        assert_eq!(
            judge(&line("com.example.b", "moves", 1), Some(&found[3]), 0).unwrap(),
            "com.example.b moves (Test): 0 of 10 succeeded, under 95%"
        );
        assert_eq!(
            judge(&line("c", "moves", 1), None, 0).unwrap(),
            "c moves (Test): not measured"
        );
        let shown = line("com.example.a", "shown", 200_000);
        assert_eq!(judge(&shown, Some(&found[2]), 2), None);
        assert_eq!(
            judge(&shown, Some(&found[2]), 3).unwrap(),
            "com.example.a shown (Test): 3 waits superseded against 20 timed"
        );
        let few = Summary {
            attempts: 19,
            success: 19,
            ..parse_report(REPORT).remove(0)
        };
        assert_eq!(
            judge(&line("com.example.a", "writes", 9000), Some(&few), 0).unwrap(),
            "com.example.a writes (Test): 19 timed, under 20: its p95 would be its worst"
        );
        let none = Summary {
            attempts: 0,
            success: 0,
            ..found.into_iter().next().unwrap()
        };
        assert!(judge(&line("com.example.a", "writes", 1), Some(&none), 0).is_some());
    }

    #[test]
    fn a_row_names_an_app_over_the_target() {
        let found = parse_report(REPORT);
        let writes = row(&line("com.example.a", "writes", 9000), Some(&found[0]));
        assert!(writes.contains("p95    9000 us  budget    9000 us") && !writes.contains("over"));
        let over = Summary {
            p95_us: Some(12_000),
            ..parse_report(REPORT).remove(1)
        };
        assert!(row(&line("com.example.a", "moves", 20_000), Some(&over)).ends_with("(the app's own time)"));
        assert!(!row(&line("com.example.a", "shown", 300_000), Some(&found[2])).contains("over"));
        assert!(row(&line("x", "moves", 1), None).contains("p95       - us"));
    }
}
