// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{Config, read};
use crate::kdl::parse;

fn config(text: &str) -> Config {
    read(&parse(text).unwrap())
}

fn settings(text: &str) -> Vec<String> {
    config(text).settings
}

fn report(text: &str) -> Vec<String> {
    config(text).report_lines()
}

#[test]
fn niris_layout_and_input_settings_become_the_apps() {
    let text = r#"
layout {
    gaps 16
    center-focused-column "on-overflow"
    always-center-single-column
    preset-column-widths { proportion 0.25; proportion 0.5; proportion 0.75; }
    default-column-width { proportion 0.5; }
    preset-window-heights { proportion 0.5; proportion 1.0; }
    default-column-display "tabbed"
}
input {
    focus-follows-mouse
    warp-mouse-to-focus false
    workspace-auto-back-and-forth
}
workspace "mail"
workspace "web-2_x"
"#;
    assert_eq!(
        settings(text),
        [
            "gaps 16",
            "center-focused-column on-overflow",
            "always-center-single-column on",
            "preset-widths 0.25 0.5 0.75",
            "default-width 0.5",
            "preset-heights 0.5 1",
            "default-column-display tabbed",
            "focus-follows-mouse on",
            "warp-mouse-to-focus off",
            "workspace-auto-back-and-forth on",
            "workspace mail",
            "workspace web-2_x",
        ]
    );
    assert_eq!(report(text)[0], "3 applied layout.gaps");
    assert_eq!(report(text)[10], "16 applied workspace.mail");
}

#[test]
fn niris_hot_corners_open_the_overview_or_are_off() {
    let corners = |inner: &str| settings(&format!("gestures {{ hot-corners {{ {inner} }} }}"));
    assert_eq!(corners(""), ["hot-corners top-left"]);
    assert_eq!(corners("off;"), ["hot-corners off"]);
    assert_eq!(
        corners("top-right; bottom-left;"),
        ["hot-corners top-right bottom-left"]
    );
    assert_eq!(corners("middle;"), Vec::<String>::new());
    assert_eq!(corners("off; top-left;"), Vec::<String>::new());
    let text = "gestures {\n    hot-corners { middle; }\n    dnd-edge-view-scroll { trigger-width 30; }\n}";
    assert_eq!(
        report(text),
        [
            "2 ignored gestures.hot-corners: takes off, or top-left, top-right, bottom-left, bottom-right",
            "3 ignored gestures.dnd-edge-view-scroll: not something Makiniri sets",
        ]
    );
}

#[test]
fn niris_animations_turn_the_glide_off_or_slow_it() {
    let animations = |inner: &str| settings(&format!("animations {{ {inner} }}"));
    assert_eq!(animations("off;"), ["animations off"]);
    assert_eq!(animations("slowdown 3.0;"), ["animations-slowdown 3"]);
    assert_eq!(animations(""), Vec::<String>::new());
    let text = "animations {\n    slowdown 50\n    window-open { off; }\n}";
    assert_eq!(
        report(text),
        [
            "2 ignored animations.slowdown: takes a number from 0.1 to 10",
            "3 ignored animations.window-open: Makiniri has one glide: only off and slowdown",
        ]
    );
}

#[test]
fn what_makiniri_cannot_do_is_reported_with_its_reason() {
    let text = r#"
output "eDP-1" { scale 2; }
spawn-at-startup "waybar"
prefer-no-csd
cursor { xcursor-size 24; }
mystery
layout {
    gaps 900
    center-focused-column "sometimes"
    always-center-single-column 3
    preset-column-widths { fixed 800; }
    default-column-width {}
    focus-ring { width 4; }
    struts { left 8; }
    background-color "black"
    default-column-display "stacked"
    wobble
}
input {
    keyboard { xkb { layout "us"; } }
    disable-power-key-handling
}
workspace "has space"
"#;
    assert_eq!(settings(text), Vec::<String>::new());
    assert_eq!(
        report(text),
        [
            "2 ignored output: macOS sets each display's mode and scale",
            "3 ignored spawn-at-startup: Makiniri starts no programs; use Login Items",
            "4 ignored prefer-no-csd: macOS apps draw their own title bars",
            "5 ignored cursor: not something Makiniri sets",
            "6 ignored mystery: not a niri or Makiniri setting",
            "8 ignored layout.gaps: takes a number of points from 0 to 200",
            "9 ignored layout.center-focused-column: takes \"never\", \"always\" or \"on-overflow\"",
            "10 ignored layout.always-center-single-column: takes nothing, or true or false",
            "11 ignored layout.preset-column-widths: takes 1 to 12 `proportion SHARE` sizes, each from 0.05 to 1",
            "12 ignored layout.default-column-width: takes `{ proportion SHARE; }`, a share from 0.05 to 1",
            "13 ignored layout.focus-ring: Makiniri draws no borders around other apps' windows",
            "14 ignored layout.struts: Makiniri keeps clear of the menu bar and Dock itself",
            "15 ignored layout.background-color: not something Makiniri sets yet",
            "16 ignored layout.default-column-display: takes \"normal\" or \"tabbed\"",
            "17 ignored layout.wobble: not a niri layout setting",
            "20 ignored input.keyboard: macOS sets its input devices in System Settings",
            "21 ignored input.disable-power-key-handling: not something Makiniri sets",
            "23 ignored workspace: takes a name of 1 to 32 letters, digits, `-` or `_`",
        ]
    );
}

#[test]
fn a_window_rule_names_apps_by_bundle_id_and_says_how_they_open() {
    let text = r##"
window-rule {
    match app-id=r#"^com\.apple\.Safari$"#
    match app-id="com.mitchellh.ghostty"
    default-column-width { proportion 0.66667; }
    open-floating true
    open-maximized
    open-on-workspace "web"
    open-fullscreen true
}
"##;
    assert_eq!(
        settings(text),
        [
            "rule com.apple.Safari width=0.66667 floating=on maximized=on workspace=web",
            "rule com.mitchellh.ghostty width=0.66667 floating=on maximized=on workspace=web",
        ]
    );
    assert_eq!(report(text)[0], "3 applied window-rule.match");
    assert_eq!(
        report(text)[6],
        "9 ignored window-rule.open-fullscreen: Makiniri leaves macOS full screen to the app"
    );
}

#[test]
fn a_rule_makiniri_cannot_follow_says_why() {
    let text = r#"
window-rule {
    match app-id="^firefox.*$"
    match title="Inbox"
    match app-id="a" is-floating=true
    open-floating false
    exclude app-id="b"
    open-on-output "eDP-1"
    open-on-workspace "two words"
    default-column-width { fixed 800; }
    opacity 0.9
}
window-rule {
    open-floating true
}
window-rule {
    match app-id="com.apple.Notes"
    opacity 0.9
}
"#;
    assert_eq!(settings(text), Vec::<String>::new());
    assert_eq!(
        report(text),
        [
            "3 ignored window-rule.match: takes a plain bundle ID, such as com.apple.Safari or ^com\\.apple\\.Safari$",
            "4 ignored window-rule.match: Makiniri never reads window titles",
            "5 ignored window-rule.match: takes app-id=\"BUNDLE-ID\" alone",
            "6 ignored window-rule.open-floating: only `true` changes anything",
            "7 ignored window-rule.exclude: Makiniri's rules have no exclusions yet",
            "8 ignored window-rule.open-on-output: not something Makiniri sets yet",
            "9 ignored window-rule.open-on-workspace: takes a name of 1 to 32 letters, digits, `-` or `_`",
            "10 ignored window-rule.default-column-width: takes `{ proportion SHARE; }`, a share from 0.05 to 1",
            "11 ignored window-rule.opacity: a niri rule Makiniri does not have",
            "14 ignored window-rule.open-floating: the rule names no app by bundle ID",
            "17 ignored window-rule.match: the rule sets nothing Makiniri does",
            "18 ignored window-rule.opacity: a niri rule Makiniri does not have",
        ]
    );
}

#[test]
fn niris_binds_become_makiniri_chords_and_commands() {
    let text = r#"
binds {
    Mod+H { focus-column-left; }
    Mod+Shift+Ctrl+L { move-column-right; }
    Super+Alt+1 { focus-workspace 1; }
    Mod+M { move-column-to-workspace "mail"; }
    Mod+O repeat=false { toggle-overview; }
    Ctrl+F12 { switch-preset-column-width; }
    Mod+Page_Down { focus-workspace-down; }
    Mod+Shift+E { quit; }
    Super+W { focus-column-first; }
    Mod+Tab { focus-window-previous; }
    Mod+Ctrl+Shift+Left { move-column-left-or-to-monitor-left; }
}
"#;
    assert_eq!(
        settings(text),
        [
            "bind Option+Command+H focus-left",
            "bind Control+Option+Shift+Command+L move-right",
            "bind Option+Command+1 workspace 1",
            "bind Option+Command+M move-to-workspace mail",
            "bind Option+Command+O toggle-overview",
            "bind Control+F12 cycle-width",
            "bind Option+Command+Page_Down workspace-down",
            "bind Option+Shift+Command+E quit",
            "bind Command+W focus-first",
            "bind Option+Command+Tab focus-previous",
            "bind Control+Option+Shift+Command+Left move-left-or-to-display-left",
        ]
    );
    assert_eq!(report(text)[0], "3 applied binds.Mod+H");
}

#[test]
fn binds_makiniri_cannot_keep_say_why() {
    let text = r#"
binds {
    Mod+T { spawn "alacritty"; }
    Mod+Q { close-window; }
    Print { screenshot; }
    Shift+A { focus-column-left; }
    Hyper+A { focus-column-left; }
    Mod+WheelScrollDown { focus-workspace-down; }
    Mod+F13 { focus-column-left; }
    Mod+A
    Mod+B { focus-column-left; focus-column-right; }
    Mod+C { focus-column-left 2; }
    Mod+D { focus-workspace 0; }
    Mod+E { focus-workspace "has space"; }
    Mod+F { power-off-monitors; }
    Mod+P { screenshot-screen; }
}
"#;
    assert_eq!(settings(text), Vec::<String>::new());
    assert_eq!(
        report(text),
        [
            "3 ignored binds.Mod+T: Makiniri runs no programs from keys; use Shortcuts or a launcher",
            "4 ignored binds.Mod+Q: Makiniri never closes windows; use Command-W",
            "5 ignored binds.Print: the key must be a letter, digit, arrow, F1 to F12 or a named key Makiniri knows",
            "6 ignored binds.Shift+A: needs Mod, Ctrl, Alt or Super, so typing is left alone",
            "7 ignored binds.Hyper+A: takes Mod, Ctrl, Alt, Shift or Super before the key",
            "8 ignored binds.Mod+WheelScrollDown: the key must be a letter, digit, arrow, F1 to F12 or a named key Makiniri knows",
            "9 ignored binds.Mod+F13: the key must be a letter, digit, arrow, F1 to F12 or a named key Makiniri knows",
            "10 ignored binds.Mod+A: takes one action, such as `{ focus-column-left; }`",
            "11 ignored binds.Mod+B: takes one action, such as `{ focus-column-left; }`",
            "12 ignored binds.Mod+C: takes no argument",
            "13 ignored binds.Mod+D: takes a workspace number from 1 to 99, or a name",
            "14 ignored binds.Mod+E: takes a workspace number from 1 to 99, or a name",
            "15 ignored binds.Mod+F: a niri action Makiniri does not have",
            "16 ignored binds.Mod+P: use macOS's screenshot keys",
        ]
    );
}
