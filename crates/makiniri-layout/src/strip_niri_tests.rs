// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Tests for niri's column actions: centre, first and last, width steps.

use super::*;

const SCREEN: Rect = Rect {
    x: 0.0,
    y: 0.0,
    w: 1200.0,
    h: 800.0,
};

/// `n` third-width columns, the last focused.
fn thirds(n: u32) -> Strip {
    let mut s = Strip::new(SCREEN, 12.0);
    for id in 1..=n {
        s.open(WindowId(id));
        s.set_width(WindowId(id), Width::Proportion(1.0 / 3.0));
    }
    s
}

fn frame(s: &Strip, id: u32) -> Rect {
    s.frames()
        .into_iter()
        .find(|(w, _)| *w == WindowId(id))
        .map(|(_, r)| r)
        .unwrap()
}

#[test]
fn centring_puts_the_focused_column_in_the_middle() {
    let mut s = thirds(4);
    s.focus_left();
    s.center_column();
    let f = frame(&s, 3);
    assert!((f.x + f.w / 2.0 - 600.0).abs() < 1e-6, "{f:?}");
    s.check().unwrap();
    // The first column centred leaves room on its left, as niri's does.
    s.focus_first();
    s.center_column();
    let f = frame(&s, 1);
    assert!((f.x + f.w / 2.0 - 600.0).abs() < 1e-6, "{f:?}");
    Strip::new(SCREEN, 12.0).center_column();
}

#[test]
fn focus_and_move_go_to_either_end() {
    let mut s = thirds(4);
    s.focus_first();
    assert_eq!(s.focused(), Some(WindowId(1)));
    s.focus_last();
    assert_eq!(s.focused(), Some(WindowId(4)));
    s.move_first();
    assert_eq!(s.ids().next(), Some(WindowId(4)));
    assert_eq!(s.focused(), Some(WindowId(4)));
    s.move_last();
    assert_eq!(s.ids().last(), Some(WindowId(4)));
    assert_eq!(s.ids().collect::<Vec<_>>(), [1, 2, 3, 4].map(WindowId));
    s.check().unwrap();
    let mut empty = Strip::new(SCREEN, 12.0);
    empty.focus_last();
    empty.move_first();
    empty.move_last();
    empty.check().unwrap();
}

#[test]
fn width_steps_by_a_share_within_its_bounds() {
    let mut s = thirds(1);
    s.grow_width(0.1);
    let wide = frame(&s, 1).w;
    assert!(
        (wide - ((1200.0 - 12.0) * (1.0 / 3.0 + 0.1) - 12.0)).abs() < 1e-6,
        "{wide}"
    );
    s.grow_width(5.0);
    assert!((frame(&s, 1).w - 1176.0).abs() < 1e-6);
    s.grow_width(-5.0);
    assert!((frame(&s, 1).w - (1188.0_f64 * 0.05 - 12.0).max(1.0)).abs() < 1e-6);
    // A dragged width steps from where it is, and full width ends.
    s.set_width(WindowId(1), Width::Fixed(582.0));
    s.toggle_full_width();
    s.grow_width(0.1);
    assert!((frame(&s, 1).w - ((1200.0 - 12.0) * 0.6 - 12.0)).abs() < 1e-6);
    Strip::new(SCREEN, 12.0).grow_width(0.1);
}

#[test]
fn a_tabbed_column_shows_its_active_window_at_full_height() {
    let mut s = thirds(2);
    s.consume_or_expel(true);
    s.toggle_tabbed();
    let shown: Vec<u32> = s.frames().iter().map(|(id, _)| id.0).collect();
    assert_eq!(shown, [2]);
    assert!((frame(&s, 2).h - 776.0).abs() < 1e-6);
    assert_eq!(s.tabbed_away().collect::<Vec<_>>(), [WindowId(1)]);
    assert_eq!(s.tab_bars().collect::<Vec<_>>(), [(WindowId(2), 2, 1)]);
    s.focus_up();
    assert_eq!(s.tab_bars().collect::<Vec<_>>(), [(WindowId(1), 2, 0)]);
    assert_eq!(s.frames().len(), 1);
    assert_eq!(s.tabbed_away().collect::<Vec<_>>(), [WindowId(2)]);
    s.check().unwrap();
    // Untabbed, both rows show again.
    s.toggle_tabbed();
    assert_eq!(s.frames().len(), 2);
    assert_eq!(s.tabbed_away().count(), 0);
    assert_eq!(s.tab_bars().count(), 0);
    // A tabbed column of one window needs no bar.
    s.consume_or_expel(true);
    s.toggle_tabbed();
    assert_eq!(s.tab_bars().count(), 0);
    Strip::new(SCREEN, 12.0).toggle_tabbed();
}

#[test]
fn window_heights_cycle_through_presets_and_reset_to_equal() {
    let mut s = thirds(3);
    s.consume_or_expel(true);
    s.focus_left();
    s.consume_or_expel(false);
    // Three rows of a 776-point column: 776 - 2 gaps = 752 to share.
    assert_eq!(s.focused(), Some(WindowId(1)));
    let room = 752.0;
    s.cycle_height();
    assert!((frame(&s, 1).h - room / 2.0).abs() < 1e-6, "past a third: half");
    s.cycle_height();
    assert!((frame(&s, 1).h - room * 2.0 / 3.0).abs() < 1e-6);
    s.cycle_height();
    assert!((frame(&s, 1).h - room / 3.0).abs() < 1e-6, "past the last: the first");
    s.cycle_height();
    s.reset_heights();
    for id in 1..=3 {
        assert!((frame(&s, id).h - room / 3.0).abs() < 1e-6);
    }
    s.check().unwrap();
    // A window alone in its column, or no column, changes nothing.
    let mut one = thirds(1);
    one.cycle_height();
    one.reset_heights();
    assert!((frame(&one, 1).h - 776.0).abs() < 1e-6);
    Strip::new(SCREEN, 12.0).cycle_height();
    Strip::new(SCREEN, 12.0).reset_heights();
}
