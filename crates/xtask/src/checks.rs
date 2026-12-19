// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Source checks, each a pure function over text so it can be tested.

/// Where the standards this repository follows are published.
pub const STANDARDS_URL: &str = "https://github.com/sebastienrousseau/standards";

/// AX and event calls that change another app's state. The observer and
/// the platform layer must never contain them in 0.0.1 (plan P0.1); only
/// the fixture driver may (F51).
const WRITE_CALLS: [&str; 4] = [
    "AXUIElementSetAttributeValue",
    "AXUIElementPerformAction",
    "CGEventPost",
    "AXUIElementPostKeyboardEvent",
];

/// Directories whose Swift must stay read-only against other apps.
const READ_ONLY_DIRS: [&str; 3] = [
    "app/Sources/MakiniriPlatform/",
    "app/Sources/MakiniriHost/",
    "app/Sources/Makiniri/",
];

/// The licence tag every source file starts with, split so that REUSE
/// does not read this line as a licence expression.
const SPDX_TAG: &str = concat!("SPDX-", "License-Identifier:");

/// Every problem in one file.
pub fn check_file(path: &str, text: &str) -> Vec<String> {
    let mut problems = Vec::new();
    if text.contains('\u{2014}') {
        problems.push(format!("{path}: em dash (U+2014); use a comma, colon or parentheses"));
    }
    if is_source(path) && !text.lines().take(5).any(|l| l.contains(SPDX_TAG)) {
        problems.push(format!("{path}: no {SPDX_TAG} line in the first five lines"));
    }
    if READ_ONLY_DIRS.iter().any(|dir| path.starts_with(dir)) {
        problems.extend(write_calls(path, text));
    }
    problems
}

fn is_source(path: &str) -> bool {
    [".rs", ".swift", ".sh", ".toml", ".yml"]
        .iter()
        .any(|ext| path.ends_with(ext))
        && path != "Cargo.lock"
}

fn write_calls(path: &str, text: &str) -> Vec<String> {
    text.lines()
        .enumerate()
        .filter(|(_, line)| !line.trim_start().starts_with("//"))
        .flat_map(|(n, line)| {
            WRITE_CALLS
                .iter()
                .filter(move |call| line.contains(*call))
                .map(move |call| format!("{path}:{}: {call} in observation-only code", n + 1))
        })
        .collect()
}

/// Third-party packages in `Cargo.lock` that the baseline does not list.
/// Workspace members carry no `source`, so any package with one is
/// third-party; the baseline may only shrink (`~/Code/AGENTS.md` 11.4).
pub fn dependency_baseline(lock: &str, baseline: &str) -> Vec<String> {
    let allowed: Vec<&str> = baseline
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.starts_with('#'))
        .collect();
    lock.split("[[package]]")
        .filter(|block| block.contains("\nsource = "))
        .filter_map(|block| block.lines().find_map(|l| l.strip_prefix("name = ")))
        .map(|name| name.trim_matches('"'))
        .filter(|name| !allowed.contains(name))
        .map(|name| format!("Cargo.lock: third-party package `{name}` is not in .dependency-baseline (D13)"))
        .collect()
}

/// Every model command the key guide binds (`command: "..."` and the
/// `numbered(...)` rows in `Hotkeys.swift`) is one the registry lists, so
/// a key cannot send a command the model does not have.
#[must_use]
pub fn unbound_keys(hotkeys: &str, known: &[&str]) -> Vec<String> {
    let quoted = |marker: &str| -> Vec<String> {
        hotkeys
            .split(marker)
            .skip(1)
            .filter_map(|rest| rest.split('"').next())
            .filter_map(|command| command.split_whitespace().next().map(str::to_owned))
            // `numbered` builds its rows from its argument, checked above.
            .filter(|command| !command.starts_with("\\("))
            .collect()
    };
    let mut commands = quoted("command: \"");
    commands.extend(quoted("numbered(stack, \""));
    commands.extend(quoted("numbered(screens, \""));
    commands
        .into_iter()
        .filter(|command| !known.contains(&command.as_str()))
        .map(|command| format!("app/Sources/Tiling/Hotkeys.swift: `{command}` is not in the action registry"))
        .collect()
}

/// `docs/PARITY.md` is written from the action registry: a copy that
/// differs from what `cargo xtask parity` writes is stale.
#[must_use]
pub fn parity_drift(committed: Option<&str>, generated: &str) -> Option<String> {
    (committed != Some(generated)).then(|| "docs/PARITY.md is stale: run `cargo xtask parity`".to_owned())
}

/// `Some(message)` when `ls-remote` lists a standards tag newer than the pin.
pub fn standards_drift(pinned: &str, listing: &str) -> Option<String> {
    let pin = parse_version(pinned.lines().next().unwrap_or_default().trim())?;
    let latest = listing
        .lines()
        .filter_map(|l| l.rsplit("refs/tags/").next())
        .filter_map(parse_version)
        .max()?;
    (latest > pin).then(|| {
        format!(
            "standards v{}.{}.{} is out; .standards-version pins v{}.{}.{}",
            latest.0, latest.1, latest.2, pin.0, pin.1, pin.2
        )
    })
}

fn parse_version(tag: &str) -> Option<(u32, u32, u32)> {
    let numbers: Vec<u32> = tag
        .strip_prefix('v')?
        .split('.')
        .map(str::parse)
        .collect::<Result<_, _>>()
        .ok()?;
    match numbers[..] {
        [major, minor, patch] => Some((major, minor, patch)),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const HEADER: &str = concat!("// SPDX-", "License-Identifier: GPL-3.0-or-later\n");

    #[test]
    fn a_key_bound_to_a_command_the_model_lacks_is_refused() {
        let known = ["focus-left", "workspace"];
        let ok = "command: \"focus-left\", x\n] + numbered(stack, \"workspace\", \"Show\")";
        assert_eq!(unbound_keys(ok, &known), Vec::<String>::new());
        let bad = "command: \"fly 2\", command: nil, command: \"\\(c) \\(n)\", numbered(screens, \"jump\", \"x\")";
        assert_eq!(unbound_keys(bad, &known).len(), 2);
    }

    #[test]
    fn a_parity_list_that_differs_or_is_missing_is_stale() {
        assert_eq!(parity_drift(Some("a"), "a"), None);
        assert!(parity_drift(Some("a"), "b").is_some_and(|m| m.contains("cargo xtask parity")));
        assert!(parity_drift(None, "b").is_some());
    }

    #[test]
    fn em_dash_is_refused() {
        let problems = check_file("README.md", "one \u{2014} two");
        assert_eq!(problems.len(), 1);
    }

    #[test]
    fn source_without_spdx_is_refused() {
        assert_eq!(check_file("crates/a.rs", "fn main() {}").len(), 1);
        assert_eq!(check_file("crates/a.rs", HEADER), Vec::<String>::new());
        assert_eq!(check_file("Cargo.lock", "x"), Vec::<String>::new());
    }

    #[test]
    fn write_call_in_observer_is_refused_with_its_line() {
        let text = format!("{HEADER}let x = 1\nAXUIElementSetAttributeValue(e, a, v)\n");
        let problems = check_file("app/Sources/MakiniriPlatform/Window.swift", &text);
        assert_eq!(
            problems,
            ["app/Sources/MakiniriPlatform/Window.swift:3: AXUIElementSetAttributeValue in observation-only code"]
        );
    }

    #[test]
    fn write_call_in_fixture_driver_or_comment_is_allowed() {
        let call = format!("{HEADER}AXUIElementSetAttributeValue(e, a, v)\n");
        assert_eq!(
            check_file("app/Sources/MakiniriFixtureDriver/main.swift", &call),
            Vec::<String>::new()
        );
        let comment = format!("{HEADER}// never AXUIElementSetAttributeValue here\n");
        assert_eq!(
            check_file("app/Sources/Makiniri/App.swift", &comment),
            Vec::<String>::new()
        );
    }

    #[test]
    fn third_party_package_outside_baseline_is_refused() {
        let lock = "[[package]]\nname = \"xtask\"\nversion = \"0.0.1\"\n\n[[package]]\nname = \"regex\"\nversion = \"1.0.0\"\nsource = \"registry+https://github.com/rust-lang/crates.io-index\"\n";
        assert_eq!(dependency_baseline(lock, "").len(), 1);
        assert_eq!(dependency_baseline(lock, "# reason\nregex\n"), Vec::<String>::new());
    }

    #[test]
    fn newer_standards_release_is_reported() {
        let listing = "a\trefs/tags/v0.0.21\nb\trefs/tags/v0.0.22\nc\trefs/tags/v0.0.3\n";
        assert!(standards_drift("v0.0.22\n", listing).is_none());
        assert!(standards_drift("", listing).is_none());
        assert!(standards_drift("v0.0.1", "abc\trefs/tags/latest\n").is_none());
        for bad in ["0.0.1", "v1.x.1", "v1.2", "v1.2.3.4"] {
            assert_eq!(parse_version(bad), None, "{bad}");
        }
        let drift = standards_drift("v0.0.21\n880a233\n", listing);
        assert_eq!(
            drift.as_deref(),
            Some("standards v0.0.22 is out; .standards-version pins v0.0.21")
        );
    }

    #[test]
    fn malformed_tags_are_ignored() {
        assert_eq!(parse_version("v1.2"), None);
        assert_eq!(parse_version("v1.2.3.4"), None);
        assert_eq!(parse_version("1.2.3"), None);
        assert_eq!(parse_version("v0.0.22"), Some((0, 0, 22)));
    }
}
