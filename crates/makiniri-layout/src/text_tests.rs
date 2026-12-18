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
    for n in (0..=12_345).chain([u64::from(u32::MAX), u64::MAX]) {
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
