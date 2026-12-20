// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{KdlError, MAX_DEPTH, Node, Value, parse};

fn one(text: &str) -> Node {
    let mut nodes = parse(text).unwrap();
    assert_eq!(nodes.len(), 1, "{nodes:?}");
    nodes.remove(0)
}

fn s(text: &str) -> Value {
    Value::Str(text.into())
}

fn error(text: &str) -> KdlError {
    parse(text).unwrap_err()
}

#[test]
fn a_niri_config_reads_as_niri_writes_it() {
    let text = r##"
// niri's own layout block
layout {
    gaps 16
    center-focused-column "on-overflow"
    preset-column-widths {
        proportion 0.33333
        proportion 0.5; proportion 0.66667
    }
    default-column-width { proportion 0.5; }
}
binds {
    Mod+Shift+H { move-column-left; }
    Mod+1 hotkey-overlay-title="Workspace 1" { focus-workspace 1; }
}
window-rule {
    match app-id=r#"^org\.wezfurlong\.wezterm$"#
    open-floating true
}
"##;
    let nodes = parse(text).unwrap();
    let names: Vec<_> = nodes.iter().map(|n| n.name.as_str()).collect();
    assert_eq!(names, ["layout", "binds", "window-rule"]);
    let layout = &nodes[0];
    assert_eq!(layout.line, 3);
    assert_eq!(layout.children[0].args, [Value::Num(16.0)]);
    assert_eq!(layout.children[1].args, [s("on-overflow")]);
    let presets: Vec<_> = layout.children[2].children.iter().map(|n| n.args[0].clone()).collect();
    assert_eq!(presets, [Value::Num(0.33333), Value::Num(0.5), Value::Num(0.66667)]);
    let bind = &nodes[1].children[1];
    assert_eq!(bind.name, "Mod+1");
    assert_eq!(bind.props, [("hotkey-overlay-title".into(), s("Workspace 1"))]);
    assert_eq!(bind.children[0].args, [Value::Num(1.0)]);
    let rule = &nodes[2].children;
    assert_eq!(rule[0].props, [("app-id".into(), s(r"^org\.wezfurlong\.wezterm$"))]);
    assert_eq!(rule[1].args, [Value::Bool(true)]);
}

#[test]
fn values_of_every_kind_from_kdl_1_and_2() {
    let raw = "#\"raw \"x\"\"#"; // KDL 2's raw string, #"raw "x""#
    let node = one(&format!(
        r#"n "a\n\"\u{{e9}}\s" {raw} r"r1" 1_000 -2.5 +3 1e2 #true #false false #null null bare"#
    ));
    assert_eq!(
        node.args,
        [
            s("a\n\"é "),
            s(r#"raw "x""#),
            s("r1"),
            Value::Num(1000.0),
            Value::Num(-2.5),
            Value::Num(3.0),
            Value::Num(100.0),
            Value::Bool(true),
            Value::Bool(false),
            Value::Bool(false),
            Value::Null,
            Value::Null,
            s("bare"),
        ]
    );
    assert_eq!(one(r#""quoted name" "k"=1"#).name, "quoted name");
    assert_eq!(one(r#"n "k"=1"#).props, [("k".into(), Value::Num(1.0))]);
    assert_eq!(one(r#"n "\t\r\b\f\\\/""#).args, [s("\t\r\u{8}\u{c}\\/")]);
}

#[test]
fn comments_slashdash_annotations_and_continuations_are_skipped() {
    let text = "/* a /* nested */ comment */ a 1 /* inline */ 2 // to the end\n\
                /-b 1\n\
                c /-1 2 /-k=3 j=4 /-{ gone } { kept }\n\
                (type)d (u8)5 \\ // continued\n  6\n\
                e; f";
    let nodes = parse(text).unwrap();
    let names: Vec<_> = nodes.iter().map(|n| n.name.as_str()).collect();
    assert_eq!(names, ["a", "c", "d", "e", "f"]);
    assert_eq!(nodes[0].args, [Value::Num(1.0), Value::Num(2.0)]);
    assert_eq!(nodes[1].args, [Value::Num(2.0)]);
    assert_eq!(nodes[1].props, [("j".into(), Value::Num(4.0))]);
    assert_eq!(nodes[1].children[0].name, "kept");
    assert_eq!(nodes[2].args, [Value::Num(5.0), Value::Num(6.0)]);
    assert_eq!(nodes[2].line, 4);
    assert_eq!(one("a { b }").children[0].name, "b", "a block closes its last node");
    assert_eq!(parse("").unwrap(), []);
    assert_eq!(parse("a\\").unwrap().len(), 1, "a continuation at the very end");
}

#[test]
fn what_is_not_kdl_is_refused_with_its_line() {
    let cases = [
        ("a {\n b", 2, "a `{` is never closed"),
        ("a\n}", 2, "a `}` closes nothing"),
        ("a /* open", 1, "a `/*` comment is never closed"),
        ("a\n/* open", 2, "a `/*` comment is never closed"),
        ("/- /* open", 1, "a `/*` comment is never closed"),
        ("a {\n/- /* open", 2, "a `/*` comment is never closed"),
        ("a /- /* open", 1, "a `/*` comment is never closed"),
        ("a \"open", 1, "a string is never closed"),
        ("a \"\\q\"", 1, "an unknown `\\` escape"),
        ("a \"\\u0041\"", 1, "`\\u` must be followed by `{`"),
        ("a \"\\u{110000}\"", 1, "not a Unicode scalar"),
        ("a \"\\u{}\"", 1, "not a Unicode scalar"),
        ("a \"\\u{41", 1, "a `\\u{` escape is never closed"),
        ("a #\"open", 1, "a raw string is never closed"),
        ("a r#x", 1, "a raw string needs `\"` after its `#`s"),
        ("a #maybe", 1, "`#` must start #true, #false, #null or a raw string"),
        ("a 1.2.3", 1, "not a number"),
        ("a 1e999", 1, "not a number"),
        ("a 1=2", 1, "a property's name must be a word or a string"),
        ("1 a", 1, "a node's name must be a word or a string"),
        ("a (u8 1", 1, "a `(type)` annotation is never closed"),
        ("(t a", 1, "a `(type)` annotation is never closed"),
        ("a k=(t 1", 1, "a `(type)` annotation is never closed"),
        ("a k=", 1, "expected a value"),
        ("a (u8\n1)", 2, "a `(type)` annotation is never closed"),
        ("a \\ b\n", 1, "a `\\` must end its line"),
        ("a =", 1, "expected a value"),
        ("= a", 1, "expected a value"),
    ];
    for (text, line, message) in cases {
        assert_eq!(error(text), KdlError { line, message }, "{text:?}");
    }
    assert_eq!(error("a =").to_string(), "line 1: expected a value");
}

#[test]
fn no_file_can_nest_deep_or_run_large() {
    let deep = "a {".repeat(MAX_DEPTH + 1) + &"}".repeat(MAX_DEPTH + 1);
    assert_eq!(error(&deep).message, "nested deeper than 32 blocks");
    let fits = "a {".repeat(MAX_DEPTH) + &"}".repeat(MAX_DEPTH);
    assert!(parse(&fits).is_ok());
    let large = "a\n".repeat(super::MAX_BYTES / 2 + 1);
    assert_eq!(error(&large).message, "the file is larger than 1 MiB");
}
