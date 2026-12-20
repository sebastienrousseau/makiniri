// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Tests for niri's centring options: `center-focused-column` and
//! `always-center-single-column`.

use super::*;

const SCREEN: Rect = Rect {
    x: 0.0,
    y: 0.0,
    w: 1200.0,
    h: 800.0,
};

/// `n` half-width columns, the last focused, centred as `centre` says.
fn halves(n: u32, centre: Centre) -> Strip {
    let mut s = Strip::new(SCREEN, 12.0);
    s.recentre(centre);
    for id in 1..=n {
        s.open(WindowId(id));
        s.set_width(WindowId(id), Width::Proportion(0.5));
    }
    s
}

fn middle(s: &Strip, id: u32) -> f64 {
    let f = s
        .frames()
        .into_iter()
        .find(|(w, _)| *w == WindowId(id))
        .map(|(_, r)| r)
        .unwrap();
    f.x + f.w / 2.0
}

const ALWAYS: Centre = Centre {
    focused: Focused::Always,
    single: false,
};
const OVERFLOW: Centre = Centre {
    focused: Focused::OnOverflow,
    single: false,
};
const SINGLE: Centre = Centre {
    focused: Focused::Never,
    single: true,
};

#[test]
fn always_keeps_the_focused_column_in_the_middle() {
    let mut s = halves(4, ALWAYS);
    assert!((middle(&s, 4) - 600.0).abs() < 1e-6);
    s.focus_left();
    assert!((middle(&s, 3) - 600.0).abs() < 1e-6);
    s.focus_first();
    assert!((middle(&s, 1) - 600.0).abs() < 1e-6);
    s.check().unwrap();
}

#[test]
fn on_overflow_centres_only_a_column_that_cannot_show_beside_the_last() {
    let mut s = halves(4, OVERFLOW);
    let before = middle(&s, 3);
    s.focus_left(); // 3 shows beside 4: the least move, which is none
    assert!((middle(&s, 3) - before).abs() < 1e-6);
    assert!(middle(&s, 3) < 600.0);
    s.focus_first(); // 1 and 3 do not fit together: centred
    assert!((middle(&s, 1) - 600.0).abs() < 1e-6);
    s.check().unwrap();
}

#[test]
fn never_moves_the_least_and_a_lone_column_is_centred_when_asked() {
    let mut s = halves(4, Centre::default());
    s.focus_first();
    assert!(middle(&s, 1) < 600.0, "never: the first column at the left edge");
    let lone = halves(1, SINGLE);
    assert!((middle(&lone, 1) - 600.0).abs() < 1e-6);
    let left = halves(1, Centre::default());
    assert!(middle(&left, 1) < 600.0);
    // Two columns: no longer single, so the least move again.
    let two = halves(2, SINGLE);
    assert!(middle(&two, 2) > 600.0);
}

#[test]
fn changing_the_option_moves_the_view_at_once() {
    let mut s = halves(4, Centre::default());
    s.focus_left();
    assert!(middle(&s, 3) < 600.0);
    s.recentre(ALWAYS);
    assert!((middle(&s, 3) - 600.0).abs() < 1e-6);
    // A previous column gone (closed) is no evidence: the least move.
    let mut s = halves(3, OVERFLOW);
    s.close(WindowId(3));
    s.check().unwrap();
}
