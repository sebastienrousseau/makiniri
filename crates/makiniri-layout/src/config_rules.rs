// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! `window-rule`, as niri writes it: `match app-id=…` names the apps (a
//! bundle ID on macOS; niri's regular expression is taken only when it
//! is a plain name, `^com\.apple\.Safari$`), and the rule's other nodes
//! say how their windows open. Titles are never matched: Makiniri does
//! not read them.

use super::config::{Config, NAME_REASON, Outcome, WIDTH_REASON, first_str, is_name, width};
use crate::kdl::{Node, Value};

pub(crate) fn rule(config: &mut Config, node: &Node) {
    let verdicts: Vec<Result<String, &'static str>> = node.children.iter().map(judge).collect();
    let apps: Vec<&String> = matches(node, &verdicts, true);
    let settings: Vec<&String> = matches(node, &verdicts, false);
    let unusable = if apps.is_empty() {
        "the rule names no app by bundle ID"
    } else {
        "the rule sets nothing Makiniri does"
    };
    let usable = !apps.is_empty() && !settings.is_empty();
    for (child, verdict) in node.children.iter().zip(&verdicts) {
        let outcome = match verdict {
            Ok(_) if usable => Outcome::Applied,
            Ok(_) => Outcome::Ignored(unusable),
            Err(why) => Outcome::Ignored(why),
        };
        config.report.push(super::config::Entry {
            line: child.line,
            path: format!("window-rule.{}", child.name),
            outcome,
        });
    }
    if usable {
        let words: Vec<&str> = settings.iter().map(|s| s.as_str()).collect();
        for app in apps {
            config.settings.push(format!("rule {app} {}", words.join(" ")));
        }
    }
}

/// The accepted verdicts of the `match` nodes (`apps`) or of the others.
fn matches<'a>(node: &Node, verdicts: &'a [Result<String, &'static str>], apps: bool) -> Vec<&'a String> {
    node.children
        .iter()
        .zip(verdicts)
        .filter(|(child, _)| (child.name == "match") == apps)
        .filter_map(|(_, verdict)| verdict.as_ref().ok())
        .collect()
}

/// A `match` node's bundle ID, or a setting's words.
fn judge(node: &Node) -> Result<String, &'static str> {
    match node.name.as_str() {
        "match" => app(node),
        "default-column-width" => width(node).map(|share| format!("width={share}")).ok_or(WIDTH_REASON),
        "open-floating" => switch(node, "floating"),
        "open-maximized" => switch(node, "maximized"),
        "open-on-workspace" => match first_str(node) {
            Some(name) if is_name(name) => Ok(format!("workspace={name}")),
            _ => Err(NAME_REASON),
        },
        "exclude" => Err("Makiniri's rules have no exclusions yet"),
        "open-fullscreen" => Err("Makiniri leaves macOS full screen to the app"),
        "open-on-output" => Err("not something Makiniri sets yet"),
        _ => Err("a niri rule Makiniri does not have"),
    }
}

/// `open-floating true` turns it on; `false` is the default.
fn switch(node: &Node, word: &str) -> Result<String, &'static str> {
    match node.args.as_slice() {
        [] | [Value::Bool(true)] => Ok(format!("{word}=on")),
        _ => Err("only `true` changes anything"),
    }
}

/// `match app-id="…"`: the bundle ID it names.
fn app(node: &Node) -> Result<String, &'static str> {
    if node.props.iter().any(|(key, _)| key == "title") {
        return Err("Makiniri never reads window titles");
    }
    match node.props.as_slice() {
        [(key, Value::Str(pattern))] if key == "app-id" => {
            literal(pattern).ok_or("takes a plain bundle ID, such as com.apple.Safari or ^com\\.apple\\.Safari$")
        }
        _ => Err("takes app-id=\"BUNDLE-ID\" alone"),
    }
}

/// A regular expression that names one app, as its plain name.
fn literal(pattern: &str) -> Option<String> {
    let inner = pattern.strip_prefix('^').unwrap_or(pattern);
    let inner = inner.strip_suffix('$').unwrap_or(inner).replace("\\.", ".");
    let plain = !inner.is_empty()
        && inner.len() <= 255
        && inner
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_'));
    plain.then_some(inner)
}
