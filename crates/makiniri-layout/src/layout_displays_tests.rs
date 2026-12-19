// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::{Rect, WindowId};

const LEFT: Rect = Rect {
    x: 0.0,
    y: 0.0,
    w: 1000.0,
    h: 800.0,
};
const RIGHT: Rect = Rect {
    x: 1000.0,
    y: 0.0,
    w: 1200.0,
    h: 900.0,
};

fn strip(area: Rect) -> Strip {
    Strip::new(area, 12.0)
}

/// Two displays, keys 7 (left) and 9 (right): windows 1 and 2 on the
/// left's first workspace, 3 on its second, 4 on the right.
fn two() -> Layout {
    let mut l = Layout::new(strip(LEFT));
    l.rearrange(vec![(7, strip(LEFT)), (9, strip(RIGHT))]).unwrap();
    for (w, d) in [(1, 0), (2, 0), (4, 1)] {
        l.open(WindowId(w), d).unwrap();
    }
    l.focus(WindowId(1));
    l.move_to_workspace(false);
    l.switch_workspace(true);
    l.open(WindowId(3), 0).unwrap();
    l.focus(WindowId(3));
    l.move_to_workspace(false);
    l.focus(WindowId(2));
    l.check().unwrap();
    l
}

fn where_is(l: &Layout, window: u32) -> (usize, usize) {
    l.places()
        .find(|p| p[3] == window as usize)
        .map(|p| (p[0], p[1]))
        .unwrap()
}

#[test]
fn a_kept_display_keeps_its_workspaces_and_fills_its_new_area() {
    let mut l = two();
    let before: Vec<_> = [1, 2, 3, 4].iter().map(|w| where_is(&l, *w)).collect();
    // The right display moves right and narrows, as a new resolution
    // or arrangement would have it.
    let moved = Rect {
        x: 1500.0,
        w: 1000.0,
        ..RIGHT
    };
    l.rearrange(vec![(7, strip(LEFT)), (9, strip(moved))]).unwrap();
    l.check().unwrap();
    let after: Vec<_> = [1, 2, 3, 4].iter().map(|w| where_is(&l, *w)).collect();
    assert_eq!(before, after, "every window on its display and workspace");
    assert_eq!(l.focused(), Some(WindowId(2)));
    let (shown, _) = l.frames();
    let four = shown.iter().find(|(id, _)| *id == WindowId(4)).unwrap().1;
    assert!(
        four.x >= 1500.0 && four.x + four.w <= 2500.0,
        "in its new area: {four:?}"
    );
}

#[test]
fn a_display_gone_lends_its_workspaces_until_it_returns() {
    let mut l = two();
    // The left display goes: its workspaces move to the right one, the
    // focused window still focused and shown.
    l.rearrange(vec![(9, strip(RIGHT))]).unwrap();
    l.check().unwrap();
    assert_eq!(l.keys().collect::<Vec<_>>(), [9]);
    assert_eq!(l.focused(), Some(WindowId(2)));
    assert!(l.frames().0.iter().any(|(id, r)| *id == WindowId(2) && r.x >= 1000.0));
    for w in [1, 2, 3, 4] {
        assert_eq!(where_is(&l, w).0, 0, "window {w} on the display left");
    }
    // Work goes on there: window 5 opens beside window 2.
    l.open(WindowId(5), 0).unwrap();
    // The left display returns, and its workspaces go home, 5 with them.
    l.rearrange(vec![(7, strip(LEFT)), (9, strip(RIGHT))]).unwrap();
    l.check().unwrap();
    for (w, d) in [(1, 0), (2, 0), (3, 0), (5, 0), (4, 1)] {
        assert_eq!(where_is(&l, w).0, d, "window {w} home");
    }
    assert_eq!(l.focused(), Some(WindowId(5)));
    assert!(
        l.frames()
            .0
            .iter()
            .all(|(id, r)| *id == WindowId(4) || r.x + r.w <= 1000.0)
    );
    // At home a workspace has no home of its own to go back to.
    assert!(l.strips().all(|s| s.home().is_none()));
}

#[test]
fn a_new_display_shows_an_empty_workspace_and_order_follows_the_keys() {
    let mut l = two();
    let third = Rect { x: 2200.0, ..LEFT };
    l.rearrange(vec![(9, strip(RIGHT)), (7, strip(LEFT)), (3, strip(third))])
        .unwrap();
    l.check().unwrap();
    assert_eq!(l.keys().collect::<Vec<_>>(), [9, 7, 3]);
    assert_eq!(where_is(&l, 4).0, 0);
    assert_eq!(where_is(&l, 2).0, 1);
    assert_eq!(l.shape(2), (3, 1), "one empty workspace");
}

#[test]
fn a_window_set_aside_keeps_its_display_by_key() {
    let mut l = two();
    l.set_aside(WindowId(4));
    l.rearrange(vec![(9, strip(RIGHT)), (7, strip(LEFT))]).unwrap();
    l.put_back(WindowId(4));
    assert_eq!(where_is(&l, 4).0, 0, "back on display 9, first now");
    l.set_aside(WindowId(4));
    l.rearrange(vec![(7, strip(LEFT))]).unwrap();
    l.put_back(WindowId(4));
    assert_eq!(where_is(&l, 4).0, 0, "its display gone: the first");
    l.check().unwrap();
}

#[test]
fn a_bad_arrangement_changes_nothing() {
    let mut l = two();
    let before = l.places().collect::<Vec<_>>();
    assert!(l.rearrange(vec![]).unwrap_err().contains("KEY X Y W H GAP"));
    let twice = vec![(1, strip(LEFT)), (1, strip(RIGHT))];
    assert_eq!(l.rearrange(twice).unwrap_err(), "display key 1 twice");
    let many = (0..=MAX_DISPLAYS as u64).map(|k| (k, strip(LEFT))).collect();
    assert!(l.rearrange(many).unwrap_err().starts_with("at most"));
    assert_eq!(l.places().collect::<Vec<_>>(), before);
}

#[test]
fn a_display_too_short_for_a_stack_keeps_every_frame_whole() {
    let mut l = Layout::new(strip(LEFT));
    for w in [1, 2] {
        l.open(WindowId(w), 0).unwrap();
    }
    l.current_mut().consume_or_expel(true);
    assert_eq!(l.current().len(), 1, "one column of two rows");
    l.rearrange(vec![(0, strip(Rect { h: 27.0, ..LEFT }))]).unwrap();
    l.check().unwrap();
}

#[test]
fn a_shorter_display_keeps_every_row_a_point_tall() {
    let mut l = Layout::new(strip(LEFT));
    for w in [1, 2] {
        l.open(WindowId(w), 0).unwrap();
    }
    l.current_mut().consume_or_expel(true);
    // Window 1 takes all it can: window 2 is a point tall.
    l.current_mut().set_height(WindowId(1), 10_000.0);
    l.rearrange(vec![(0, strip(Rect { h: 400.0, ..LEFT }))]).unwrap();
    let (shown, _) = l.frames();
    assert_eq!(l.current().len(), 1, "both rows fit: still one stack");
    assert!(shown.iter().all(|(_, r)| r.h >= 1.0), "{shown:?}");
}
