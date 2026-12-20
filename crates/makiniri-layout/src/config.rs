// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Makiniri's config file, written in niri's own format: a niri
//! `config.kdl` is read the same way, and what Makiniri cannot do is
//! reported line by line rather than refused (plan P1.19).
//!
//! **Data.** Reading gives [`Config`]: `settings`, one line each for the
//! app to apply (`gaps 16`, `rule com.apple.Safari width=0.5`), and
//! `report`, one [`Entry`] per node read: its line, its path
//! (`layout.gaps`), and whether it was applied or why not.
//!
//! The settings lines, all in the app's own words:
//! - `center-focused-column never|always|on-overflow`
//! - `always-center-single-column on|off`, `focus-follows-mouse on|off`,
//!   `warp-mouse-to-focus on|off`
//! - `gaps POINTS`
//! - `preset-widths SHARE…`, `default-width SHARE`
//! - `rule BUNDLE-ID [width=SHARE] [floating=on] [maximized=on]
//!   [workspace=NAME]`
//! - `workspace NAME`
//! - `bind CHORD COMMAND [ARG]`

use crate::kdl::{Node, Value};

/// What a config file says, for the app, and how each node was read.
#[derive(Debug, Default, PartialEq)]
pub struct Config {
    /// One line per setting to apply, in file order.
    pub settings: Vec<String>,
    /// One entry per node read.
    pub report: Vec<Entry>,
}

/// How one node was read.
#[derive(Debug, PartialEq)]
pub struct Entry {
    /// Its line in the file.
    pub line: usize,
    /// Its path: `layout.gaps`, `binds.Mod+H`.
    pub path: String,
    /// Applied, or why not.
    pub outcome: Outcome,
}

/// Applied, or not and why.
#[derive(Debug, PartialEq, Eq)]
pub enum Outcome {
    /// Makiniri does what it says.
    Applied,
    /// Makiniri leaves it, for this reason.
    Ignored(&'static str),
}

impl Config {
    /// The report as lines: `LINE applied PATH` or `LINE ignored PATH:
    /// REASON`.
    #[must_use]
    pub fn report_lines(&self) -> Vec<String> {
        self.report
            .iter()
            .map(|entry| match entry.outcome {
                Outcome::Applied => format!("{} applied {}", entry.line, entry.path),
                Outcome::Ignored(why) => format!("{} ignored {}: {why}", entry.line, entry.path),
            })
            .collect()
    }

    fn applied(&mut self, node: &Node, path: &str, setting: String) {
        self.settings.push(setting);
        self.note(node, path, Outcome::Applied);
    }

    fn ignored(&mut self, node: &Node, path: &str, why: &'static str) {
        self.note(node, path, Outcome::Ignored(why));
    }

    fn note(&mut self, node: &Node, path: &str, outcome: Outcome) {
        self.report.push(Entry {
            line: node.line,
            path: path.to_owned(),
            outcome,
        });
    }
}

/// A config file's text as the lines `makiniri-strip --config` prints:
/// `set SETTING` for each setting, `report LINE applied|ignored …` for
/// each node, or `error line N: …` alone when it is not KDL.
#[must_use]
pub fn render(text: &str) -> String {
    match crate::kdl::parse(text) {
        Ok(nodes) => {
            let config = read(&nodes);
            let sets = config.settings.iter().map(|s| format!("set {s}\n"));
            let reports = config.report_lines().into_iter().map(|r| format!("report {r}\n"));
            sets.chain(reports).collect()
        }
        Err(error) => format!("error {error}\n"),
    }
}

/// The fuzz target's body: any bytes, read as a config file (lossily
/// as UTF-8), give one rendering, the same each time, ending in a newline.
///
/// # Errors
/// What went wrong, for the fuzzer to report.
pub fn check(data: &[u8]) -> Result<(), String> {
    let text = String::from_utf8_lossy(data);
    let once = render(&text);
    let sound = once == render(&text) && (once.is_empty() || once.ends_with('\n'));
    sound
        .then_some(())
        .ok_or("read two ways, or a line not ended".to_owned())
}

/// Read a config file's nodes.
#[must_use]
pub fn read(nodes: &[Node]) -> Config {
    let mut config = Config::default();
    for node in nodes {
        let name = node.name.as_str();
        match name {
            "layout" => node.children.iter().for_each(|child| layout(&mut config, child)),
            "input" => input(&mut config, node),
            "window-rule" => crate::config_rules::rule(&mut config, node),
            "workspace" => workspace(&mut config, node),
            "gestures" => gestures(&mut config, node),
            "animations" => animations(&mut config, node),
            "binds" => node
                .children
                .iter()
                .for_each(|bind| crate::config_binds::bind(&mut config, bind)),
            _ => config.ignored(node, name, top_reason(name)),
        }
    }
    config
}

/// Why a top-level niri section is left.
fn top_reason(name: &str) -> &'static str {
    match name {
        "output" => "macOS sets each display's mode and scale",
        "spawn-at-startup" | "spawn-sh-at-startup" => "Makiniri starts no programs; use Login Items",
        "prefer-no-csd" => "macOS apps draw their own title bars",
        "cursor"
        | "screenshot-path"
        | "environment"
        | "hotkey-overlay"
        | "clipboard"
        | "debug"
        | "xwayland-satellite"
        | "switch-events"
        | "overview"
        | "layer-rule"
        | "config-notification"
        | "recent-windows" => "not something Makiniri sets",
        _ => "not a niri or Makiniri setting",
    }
}

fn layout(config: &mut Config, node: &Node) {
    let name = node.name.as_str();
    let path = format!("layout.{name}");
    match name {
        "center-focused-column" => match first_str(node) {
            Some(word @ ("never" | "always" | "on-overflow")) => {
                config.applied(node, &path, format!("center-focused-column {word}"));
            }
            _ => config.ignored(node, &path, "takes \"never\", \"always\" or \"on-overflow\""),
        },
        "always-center-single-column" => flag(config, node, &path, name),
        "gaps" => match first_num(node) {
            Some(points) if (0.0..=200.0).contains(&points) => {
                config.applied(node, &path, format!("gaps {points}"));
            }
            _ => config.ignored(node, &path, "takes a number of points from 0 to 200"),
        },
        "preset-column-widths" => presets(config, node, &path, "preset-widths"),
        "preset-window-heights" => presets(config, node, &path, "preset-heights"),
        "default-column-display" => match first_str(node) {
            Some(word @ ("normal" | "tabbed")) => {
                config.applied(node, &path, format!("default-column-display {word}"));
            }
            _ => config.ignored(node, &path, "takes \"normal\" or \"tabbed\""),
        },
        "default-column-width" => match width(node) {
            Some(share) => config.applied(node, &path, format!("default-width {share}")),
            None => config.ignored(node, &path, WIDTH_REASON),
        },
        _ => config.ignored(node, &path, layout_reason(name)),
    }
}

fn layout_reason(name: &str) -> &'static str {
    match name {
        "focus-ring" | "border" | "shadow" | "tab-indicator" | "insert-hint" => {
            "Makiniri draws no borders around other apps' windows"
        }
        "struts" => "Makiniri keeps clear of the menu bar and Dock itself",
        "background-color" | "empty-workspace-above-first" => "not something Makiniri sets yet",
        _ => "not a niri layout setting",
    }
}

pub(crate) const WIDTH_REASON: &str = "takes `{ proportion SHARE; }`, a share from 0.05 to 1";

fn presets(config: &mut Config, node: &Node, path: &str, command: &str) {
    let shares: Option<Vec<f64>> = node.children.iter().map(proportion).collect();
    match shares {
        Some(shares) if !shares.is_empty() && shares.len() <= 12 => {
            let words: Vec<String> = shares.iter().map(f64::to_string).collect();
            config.applied(node, path, format!("{command} {}", words.join(" ")));
        }
        _ => config.ignored(
            node,
            path,
            "takes 1 to 12 `proportion SHARE` sizes, each from 0.05 to 1",
        ),
    }
}

/// `{ proportion SHARE; }`: the share.
pub(crate) fn width(node: &Node) -> Option<f64> {
    match node.children.as_slice() {
        [only] => proportion(only),
        _ => None,
    }
}

fn proportion(node: &Node) -> Option<f64> {
    (node.name == "proportion")
        .then(|| first_num(node))
        .flatten()
        .filter(|share| (0.05..=1.0).contains(share))
}

fn input(config: &mut Config, node: &Node) {
    for child in &node.children {
        let name = child.name.as_str();
        let path = format!("input.{name}");
        match name {
            "focus-follows-mouse" | "warp-mouse-to-focus" | "workspace-auto-back-and-forth" => {
                flag(config, child, &path, name);
            }
            "keyboard" | "touchpad" | "mouse" | "trackpoint" | "trackball" | "tablet" | "touch" => {
                config.ignored(child, &path, "macOS sets its input devices in System Settings");
            }
            _ => config.ignored(child, &path, "not something Makiniri sets"),
        }
    }
}

/// A niri flag: present means on; `false` turns it off.
fn flag(config: &mut Config, node: &Node, path: &str, name: &str) {
    match node.args.as_slice() {
        [] | [Value::Bool(true)] => config.applied(node, path, format!("{name} on")),
        [Value::Bool(false)] => config.applied(node, path, format!("{name} off")),
        _ => config.ignored(node, path, "takes nothing, or true or false"),
    }
}

/// niri's `gestures`: of them, only `hot-corners`, which is `off` or
/// the corners that open the overview (top-left when none is named).
fn gestures(config: &mut Config, node: &Node) {
    const CORNERS: [&str; 4] = ["top-left", "top-right", "bottom-left", "bottom-right"];
    for child in &node.children {
        let path = format!("gestures.{}", child.name);
        if child.name != "hot-corners" {
            config.ignored(child, &path, "not something Makiniri sets");
            continue;
        }
        let names: Vec<&str> = child.children.iter().map(|c| c.name.as_str()).collect();
        let setting = match names.as_slice() {
            [] => Some("top-left".to_owned()),
            ["off"] => Some("off".to_owned()),
            corners if corners.iter().all(|c| CORNERS.contains(c)) => Some(corners.join(" ")),
            _ => None,
        };
        match setting {
            Some(corners) => config.applied(child, &path, format!("hot-corners {corners}")),
            None => config.ignored(
                child,
                &path,
                "takes off, or top-left, top-right, bottom-left, bottom-right",
            ),
        }
    }
}

/// niri's `animations`: `off`, or `slowdown FACTOR`. Makiniri has one
/// glide, so niri's per-animation settings are reported and left.
fn animations(config: &mut Config, node: &Node) {
    for child in &node.children {
        let path = format!("animations.{}", child.name);
        match child.name.as_str() {
            "off" => config.applied(child, &path, "animations off".to_owned()),
            "slowdown" => match first_num(child) {
                Some(factor) if (0.1..=10.0).contains(&factor) => {
                    config.applied(child, &path, format!("animations-slowdown {factor}"));
                }
                _ => config.ignored(child, &path, "takes a number from 0.1 to 10"),
            },
            _ => config.ignored(child, &path, "Makiniri has one glide: only off and slowdown"),
        }
    }
}

fn workspace(config: &mut Config, node: &Node) {
    match first_str(node) {
        Some(name) if is_name(name) => config.applied(node, &format!("workspace.{name}"), format!("workspace {name}")),
        _ => config.ignored(node, "workspace", NAME_REASON),
    }
}

pub(crate) const NAME_REASON: &str = "takes a name of 1 to 32 letters, digits, `-` or `_`";

/// A workspace name Makiniri can put on a line: no spaces or `=`.
pub(crate) fn is_name(name: &str) -> bool {
    (1..=32).contains(&name.chars().count()) && name.chars().all(|c| c.is_alphanumeric() || c == '-' || c == '_')
}

pub(crate) fn first_str(node: &Node) -> Option<&str> {
    match node.args.first() {
        Some(Value::Str(text)) => Some(text),
        _ => None,
    }
}

pub(crate) fn first_num(node: &Node) -> Option<f64> {
    match node.args.first() {
        Some(Value::Num(number)) => Some(*number),
        _ => None,
    }
}

#[cfg(test)]
#[path = "config_tests.rs"]
mod tests;
