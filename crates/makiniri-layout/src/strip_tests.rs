// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip model's tests: the niri invariants, one test each.

use super::*;

const SCREEN: Rect = Rect {
    x: 0.0,
    y: 0.0,
    w: 1200.0,
    h: 800.0,
};

fn strip(n: u32) -> Strip {
    let mut s = Strip::new(SCREEN, 12.0);
    for id in 1..=n {
        s.open(WindowId(id));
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
fn opening_a_window_never_resizes_another() {
    let mut s = strip(2);
    let before = frame(&s, 1).w;
    s.open(WindowId(3));
    assert_eq!(frame(&s, 1).w, before);
    assert_eq!(s.focused(), Some(WindowId(3)));
}

#[test]
fn closing_a_column_left_of_focus_keeps_the_focused_column_still() {
    // Third-width columns, so the focused one sits mid-screen and the
    // camera does not need to move to keep it in view.
    let mut s = Strip::new(SCREEN, 12.0);
    for id in 1..=4 {
        s.open(WindowId(id));
        s.set_width(WindowId(id), Width::Proportion(1.0 / 3.0));
    }
    s.focus_left();
    s.focus_left();
    s.focus_right();
    let before = frame(&s, 3).x;
    assert!(before > 100.0, "focused column is mid-screen: {before}");
    s.close(WindowId(1));
    assert_eq!(frame(&s, 3).x, before);
    assert_eq!(s.focused(), Some(WindowId(3)));
}

#[test]
fn focus_scrolls_the_least_distance_to_show_the_column() {
    let mut s = strip(4);
    let f = frame(&s, 4);
    assert!(f.x >= 0.0 && f.x + f.w <= SCREEN.w, "focused column on screen: {f:?}");
    assert!(
        (f.x + f.w + 12.0 - SCREEN.w).abs() < 1e-9,
        "flush right, no extra scroll"
    );
    s.focus_left();
    assert!(
        (frame(&s, 4).x - f.x).abs() < 1e-9,
        "column 3 already visible: camera stays"
    );
}

#[test]
fn moving_a_column_carries_focus_and_keeps_widths() {
    let mut s = strip(3);
    s.move_left();
    let order: Vec<u32> = s.frames().iter().map(|(w, _)| w.0).collect();
    assert_eq!(order, [1, 3, 2]);
    assert_eq!(s.focused(), Some(WindowId(3)));
}

#[test]
fn width_presets_cycle_and_wrap() {
    let mut s = strip(1);
    let share = |s: &Strip| (frame(s, 1).w + 12.0) / (SCREEN.w - 12.0);
    let mut seen = vec![share(&s)];
    for _ in 0..5 {
        s.cycle_width(&Presets::default());
        seen.push(share(&s));
    }
    let expected = [0.5, 2.0 / 3.0, 0.75, 0.25, 1.0 / 3.0, 0.5];
    assert!(seen.iter().zip(expected).all(|(a, b)| (a - b).abs() < 1e-9), "{seen:?}");
}

#[test]
fn a_fixed_width_is_kept_clamped_and_cycled_from() {
    let mut s = strip(3);
    s.set_width(WindowId(2), Width::Fixed(300.0));
    assert!((frame(&s, 2).w - 300.0).abs() < 1e-9);
    assert!(
        (frame(&s, 3).x - (frame(&s, 2).x + 312.0)).abs() < 1e-9,
        "the neighbour moves"
    );
    s.set_width(WindowId(3), Width::Fixed(9_000.0));
    assert!(
        (frame(&s, 3).w - (SCREEN.w - 24.0)).abs() < 1e-9,
        "clamped to the viewport"
    );
    s.set_width(WindowId(3), Width::Fixed(400.0));
    s.cycle_width(&Presets::default());
    assert!(
        (frame(&s, 3).w - ((SCREEN.w - 12.0) * 0.5 - 12.0)).abs() < 1e-9,
        "next preset up"
    );
    let before = s.frames();
    s.set_width(WindowId(9), Width::Fixed(100.0));
    assert_eq!(s.frames(), before);
}

#[test]
fn full_width_fills_the_viewport_and_gives_the_width_back() {
    let mut s = strip(3);
    let half = frame(&s, 3).w;
    s.toggle_full_width();
    let full = frame(&s, 3);
    assert!((full.w - (SCREEN.w - 24.0)).abs() < 1e-9, "fills: {full:?}");
    assert!((full.x - 12.0).abs() < 1e-9, "in view: {full:?}");
    s.toggle_full_width();
    assert!((frame(&s, 3).w - half).abs() < 1e-9);
    s.toggle_full_width();
    s.cycle_width(&Presets::default());
    assert!(
        frame(&s, 3).w > half && frame(&s, 3).w < SCREEN.w - 24.0,
        "cycling leaves full width"
    );
    Strip::new(SCREEN, 12.0).toggle_full_width();
}

#[test]
fn focusing_a_window_by_id_reveals_it_and_ignores_unknown_ids() {
    let mut s = strip(4);
    s.focus(WindowId(1));
    assert_eq!(s.focused(), Some(WindowId(1)));
    assert!(frame(&s, 1).x >= SCREEN.x);
    s.focus(WindowId(9));
    assert_eq!(s.focused(), Some(WindowId(1)));
}

#[test]
fn closing_the_last_focused_column_focuses_its_left_neighbour() {
    let mut s = strip(3);
    s.close(WindowId(3));
    assert_eq!(s.focused(), Some(WindowId(2)));
    s.close(WindowId(1));
    s.close(WindowId(2));
    assert_eq!(s.focused(), None);
    assert_eq!(s.frames(), Vec::new());
}

#[test]
fn check_names_each_broken_invariant() {
    let mut s = strip(2);
    assert_eq!(s.check(), Ok(()));
    s.focus = 5;
    assert_eq!(s.check(), Err("focus 5 past 2 columns".into()));
    s.focus = 1;
    s.view_x = 5000.0;
    assert!(s.check().unwrap_err().contains("off screen"));
    let mut empty = Strip::new(SCREEN, 12.0);
    assert_eq!(empty.check(), Ok(()));
    empty.focus = 1;
    assert_eq!(empty.check(), Err("focus 1 on an empty strip".into()));
}

#[test]
fn check_catches_the_frames_an_unchecked_viewport_makes() {
    let nan = Rect { x: f64::NAN, ..SCREEN };
    let mut s = Strip::new(nan, 12.0);
    s.open(WindowId(1));
    assert!(s.check().unwrap_err().contains("window 1 has frame"));
    assert!(Strip::checked(nan, 12.0).is_err());
    assert_eq!(
        Strip::checked(Rect { w: 2e6, ..SCREEN }, 12.0).err(),
        Some(format!("viewport values must be within {MAX_POINTS} points"))
    );
    let s = Strip::checked(SCREEN, 12.0).unwrap();
    assert!(s.is_empty());
    assert_eq!(s.len(), 0);
}

#[test]
fn edges_and_repeats_change_nothing() {
    let mut s = strip(2);
    let before = s.frames();
    s.open(WindowId(1));
    s.close(WindowId(9));
    s.move_right();
    s.focus_right();
    assert_eq!(s.frames(), before);
    s.focus_left();
    s.move_left();
    s.move_left();
    assert_eq!(s.focused(), Some(WindowId(1)));
    let mut empty = Strip::new(SCREEN, 12.0);
    empty.cycle_width(&Presets::default());
    assert!(empty.is_empty());
}

#[test]
fn a_column_wider_than_the_viewport_is_centred() {
    let tiny = Rect { w: 10.0, ..SCREEN };
    let mut s = Strip::new(tiny, 12.0);
    s.open(WindowId(1));
    let f = frame(&s, 1);
    assert!((f.x + f.w / 2.0 - tiny.w / 2.0).abs() < 1e-9, "centred: {f:?}");
}

#[test]
fn frames_are_finite_and_never_overlap() {
    let mut s = strip(5);
    for step in 0..40u32 {
        match step % 5 {
            0 => s.focus_left(),
            1 => s.cycle_width(&Presets::default()),
            2 => s.move_right(),
            3 => s.focus_right(),
            _ => s.move_left(),
        }
        let frames = s.frames();
        for pair in frames.windows(2) {
            let (a, b) = (pair[0].1, pair[1].1);
            assert!(a.x.is_finite() && a.w > 0.0);
            assert!((b.x - (a.x + a.w + 12.0)).abs() < 1e-9, "gap kept at step {step}");
        }
    }
}

#[test]
fn a_stacked_column_shares_its_height_and_keeps_its_width() {
    let mut s = strip(3);
    let width = frame(&s, 3).w;
    s.consume_or_expel(true); // 3 joins 2's column, at the bottom
    assert_eq!((s.len(), s.windows(), s.focused()), (2, 3, Some(WindowId(3))));
    let (top, bottom) = (frame(&s, 2), frame(&s, 3));
    assert!((top.x - bottom.x).abs() < 1e-9 && (top.w - bottom.w).abs() < 1e-9);
    assert!((top.h - (SCREEN.h - 36.0) / 2.0).abs() < 1e-9 && (bottom.y - (top.y + top.h + 12.0)).abs() < 1e-9);
    assert!((top.w - width).abs() < 1e-9);
    s.check().unwrap();

    s.focus_up();
    assert_eq!(s.focused(), Some(WindowId(2)));
    s.focus_up();
    assert_eq!(s.focused(), Some(WindowId(2)), "the top stays the top");
    s.focus_down();
    s.focus_down();
    assert_eq!(s.focused(), Some(WindowId(3)), "the bottom stays the bottom");

    s.focus(WindowId(1));
    s.consume_or_expel(false); // 1, alone, joins the column on its right
    assert_eq!((s.len(), s.focused()), (1, Some(WindowId(1))));
    assert_eq!(s.frames().iter().map(|(w, _)| w.0).collect::<Vec<_>>(), [2, 3, 1]);
    s.check().unwrap();
}

#[test]
fn a_stacked_window_is_expelled_to_either_side_with_the_column_width() {
    let mut s = strip(2);
    s.set_width(WindowId(1), Width::Fixed(400.0));
    s.consume_or_expel(true); // 2 joins 1's column, which keeps 1's width
    s.focus(WindowId(1));
    s.consume_or_expel(false); // 1 leaves for a new column on the right
    assert_eq!((s.len(), s.focused()), (2, Some(WindowId(1))));
    assert!(frame(&s, 1).x > frame(&s, 2).x && (frame(&s, 1).w - 400.0).abs() < 1e-9);
    assert!(
        (frame(&s, 2).h - (SCREEN.h - 24.0)).abs() < 1e-9,
        "2 has the column to itself again"
    );

    s.consume_or_expel(true); // alone: joins 2 again
    s.consume_or_expel(true); // stacked: leaves to the left
    assert_eq!(s.frames().iter().map(|(w, _)| w.0).collect::<Vec<_>>(), [1, 2]);
    s.check().unwrap();
}

#[test]
fn consuming_at_an_edge_or_into_a_full_column_changes_nothing() {
    let mut s = strip(2);
    s.focus(WindowId(1));
    let before = s.frames();
    s.consume_or_expel(true); // no column on the left
    s.focus(WindowId(2));
    s.consume_or_expel(false); // none on the right
    s.focus(WindowId(1));
    assert_eq!(s.frames(), before);

    let mut tiny = Strip::new(
        Rect {
            x: 0.0,
            y: 0.0,
            w: 400.0,
            h: 30.0,
        },
        12.0,
    );
    tiny.open(WindowId(1));
    tiny.open(WindowId(2));
    let before = tiny.frames();
    tiny.consume_or_expel(true); // two rows would be under a point tall
    assert_eq!(tiny.frames(), before);
    let mut empty = Strip::new(SCREEN, 12.0);
    empty.consume_or_expel(true);
    empty.focus_up();
    empty.focus_down();
    assert!(empty.is_empty());
}

#[test]
fn closing_a_stacked_window_keeps_the_column_and_its_focus() {
    let mut s = strip(1);
    for id in 2..=4 {
        s.open(WindowId(id));
        s.consume_or_expel(true);
    }
    s.focus(WindowId(3));
    s.close(WindowId(2)); // above the focus: focus stays on 3
    assert_eq!((s.len(), s.focused()), (1, Some(WindowId(3))));
    s.close(WindowId(4)); // below
    assert_eq!(s.focused(), Some(WindowId(3)));
    s.close(WindowId(3)); // the focused bottom one: the one above
    assert_eq!(s.focused(), Some(WindowId(1)));
    assert!((frame(&s, 1).h - (SCREEN.h - 24.0)).abs() < 1e-9);
    s.check().unwrap();
}

/// Windows 1, 2 and 3 stacked top to bottom in one column.
fn stack3() -> Strip {
    let mut s = strip(1);
    for id in 2..=3 {
        s.open(WindowId(id));
        s.consume_or_expel(true);
    }
    s
}

fn heights(s: &Strip) -> Vec<f64> {
    s.frames().iter().map(|(_, r)| r.h).collect()
}

#[test]
fn a_row_takes_the_height_set_and_the_others_share_the_rest() {
    let mut s = stack3();
    let room = SCREEN.h - 4.0 * 12.0;
    s.set_height(WindowId(1), 400.0);
    let h = heights(&s);
    assert!((h[0] - 400.0).abs() < 1e-9 && (h[1] - h[2]).abs() < 1e-9, "{h:?}");
    assert!((h.iter().sum::<f64>() - room).abs() < 1e-9, "the rows fill the column");
    let f3 = frame(&s, 3);
    assert!(
        (f3.y + f3.h - (SCREEN.h - 12.0)).abs() < 1e-9,
        "the last row ends at the bottom gap"
    );

    // The others keep their proportion above a point each.
    s.set_height(WindowId(2), 100.0);
    s.set_height(WindowId(1), 300.0);
    let h = heights(&s);
    assert!((h[0] - 300.0).abs() < 1e-9 && h[1] < h[2] && (h.iter().sum::<f64>() - room).abs() < 1e-9);
    s.check().unwrap();
}

#[test]
fn a_row_height_is_clamped_so_every_row_keeps_a_point() {
    let mut s = stack3();
    let room = SCREEN.h - 4.0 * 12.0;
    s.set_height(WindowId(2), 1.0e6);
    let h = heights(&s);
    assert!((h[1] - (room - 2.0)).abs() < 1e-9 && (h[0] - 1.0).abs() < 1e-9 && (h[2] - 1.0).abs() < 1e-9);
    // Every other row already at a point: what is freed is shared equally.
    s.set_height(WindowId(2), 100.0);
    let h = heights(&s);
    assert!((h[1] - 100.0).abs() < 1e-9 && (h[0] - h[2]).abs() < 1e-9, "{h:?}");
    s.set_height(WindowId(2), 0.0);
    assert!((heights(&s)[1] - 1.0).abs() < 1e-9);
    s.check().unwrap();
}

#[test]
fn heights_ignore_lone_and_unknown_windows_and_reset_when_a_window_joins() {
    let mut s = strip(2);
    let before = s.frames();
    s.set_height(WindowId(1), 100.0);
    s.set_height(WindowId(9), 100.0);
    assert_eq!(s.frames(), before);

    let mut s = stack3();
    s.set_height(WindowId(1), 400.0);
    s.close(WindowId(2)); // a row leaves: the others keep their proportion
    let h = heights(&s);
    assert!(h[0] > h[1]);
    s.open(WindowId(4));
    s.consume_or_expel(true); // a window joins: equal again
    let h = heights(&s);
    assert!(h.windows(2).all(|p| (p[0] - p[1]).abs() < 1e-9), "{h:?}");
}

#[test]
fn a_column_to_the_edges_covers_the_viewport_and_ends_with_a_width() {
    // A window filling its screen (macOS's Fill, or so when first seen)
    // keeps the whole screen, no gaps; the strip's order is kept beside it.
    let mut s = strip(3);
    let half = frame(&s, 2).w;
    s.fill_edges(WindowId(2));
    assert_eq!(frame(&s, 2), SCREEN, "edge to edge");
    assert!(
        frame(&s, 1).x + frame(&s, 1).w <= SCREEN.x,
        "neighbours off screen, in order"
    );
    assert!(frame(&s, 3).x >= SCREEN.x + SCREEN.w);
    s.toggle_full_width();
    assert!(
        (frame(&s, 2).w - (SCREEN.w - 24.0)).abs() < 1e-9,
        "full width replaces it"
    );
    s.fill_edges(WindowId(2));
    s.set_width(WindowId(2), Width::Fixed(half));
    assert!((frame(&s, 2).w - half).abs() < 1e-9, "a width ends it");
    s.fill_edges(WindowId(9));
    assert!(
        (frame(&s, 2).w - half).abs() < 1e-9,
        "an unknown window changes nothing"
    );
}
