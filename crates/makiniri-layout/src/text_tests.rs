// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The reply writer's tests.

use super::*;

#[test]
fn points_are_whole_and_large_values_still_print() {
    let mut out = Text::default();
    for value in [
        0.0,
        -0.3,
        7.5,
        -12.6,
        1.0,
        99.0,
        100.0,
        999.0,
        1000.0,
        9999.0,
        10_000.0,
        1_234_567.0,
        4_294_967_295.0,
        9e15,
        1e300,
        f64::NAN,
    ] {
        out.points(value);
        out.put(b' ');
    }
    assert_eq!(
        out.as_str(),
        format!(
            "0 0 8 -13 1 99 100 999 1000 9999 10000 1234567 4294967295 \
             9000000000000000 {} NaN ",
            1e300_f64
        )
    );
}

#[test]
fn every_whole_number_matches_the_standard_formatter() {
    let mut out = Text::default();
    let edges = [
        9_999_999,
        10_000_000,
        99_999_999,
        100_000_000,
        u64::from(u32::MAX),
        u64::MAX,
    ];
    let spread = (0..100_000_000).step_by(9_973);
    for n in (0..=12_345).chain(spread).chain(edges) {
        out.clear();
        out.whole(n);
        assert_eq!(out.as_str(), n.to_string());
    }
}

#[test]
fn a_cleared_reply_reuses_its_buffer() {
    let mut out = Text::default();
    out.push(b"a longer first reply");
    let grown = out.bytes.len();
    out.clear();
    out.push(b"short");
    assert_eq!(out.as_str(), "short");
    assert_eq!(out.bytes.len(), grown);
}

#[test]
fn a_frame_line_is_the_same_by_either_path() {
    let mut tail = Tail::default();
    let mut out = Text::default();
    let r = Rect {
        x: -1234.4,
        y: 12.0,
        w: 734.0,
        h: 921.0,
    };
    out.frame(WindowId(7), r, &mut tail);
    out.frame(WindowId(100_000_000), r, &mut tail);
    out.frame(WindowId(8), Rect { x: 1e8, ..r }, &mut tail);
    out.frame(WindowId(9), Rect { x: f64::NAN, ..r }, &mut tail);
    out.frame(WindowId(10), Rect { y: 1e300, ..r }, &mut tail);
    out.frame(WindowId(11), Rect { x: 0.0, ..r }, &mut tail);
    assert_eq!(
        out.as_str(),
        format!(
            "frame 7 -1234 12 734 921\n\
             frame 100000000 -1234 12 734 921\n\
             frame 8 100000000 12 734 921\n\
             frame 9 NaN 12 734 921\n\
             frame 10 -1234 {} 734 921\n\
             frame 11 0 12 734 921\n",
            1e300_f64
        )
    );
}
