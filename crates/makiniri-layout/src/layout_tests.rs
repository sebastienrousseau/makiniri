// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::Width;

const LEFT: Rect = Rect {
    x: 0.0,
    y: 0.0,
    w: 1200.0,
    h: 800.0,
};
const RIGHT: Rect = Rect {
    x: 1200.0,
    y: 0.0,
    w: 1000.0,
    h: 800.0,
};

fn one() -> Layout {
    Layout::new(Strip::new(LEFT, 12.0))
}

fn two() -> Layout {
    let mut l = one();
    l.add_display(Strip::new(RIGHT, 12.0)).unwrap();
    l
}

fn ids(list: &[(WindowId, Rect)]) -> Vec<u32> {
    list.iter().map(|(id, _)| id.0).collect()
}

#[test]
fn a_column_moves_down_a_workspace_and_the_list_keeps_one_empty_last() {
    let mut l = one();
    l.open(WindowId(1), 0).unwrap();
    l.open(WindowId(2), 0).unwrap();
    assert_eq!(l.shape(0), (1, 2), "one in use, one empty");
    l.move_to_workspace(false);
    let (shown, hidden) = l.frames();
    assert_eq!((ids(&shown), hidden), (vec![2], vec![(WindowId(1), 0)]));
    assert_eq!(l.shape(0), (1, 3));
    assert_eq!(l.focused(), Some(WindowId(2)));
    l.switch_workspace(true);
    let (shown, hidden) = l.frames();
    assert_eq!((ids(&shown), hidden), (vec![1], vec![(WindowId(2), 0)]));
    l.switch_workspace(true); // the top: stays
    l.move_to_workspace(true); // nowhere above
    assert_eq!(l.focused(), Some(WindowId(1)));
    l.check().unwrap();

    // Back down: workspace 1 empties and goes, the last empty one stays.
    l.switch_workspace(false);
    l.move_to_workspace(true);
    assert_eq!(l.shape(0), (1, 2));
    assert_eq!(ids(&l.frames().0), vec![1, 2]);
    l.check().unwrap();
}

#[test]
fn the_empty_workspace_shown_stays_until_left() {
    let mut l = one();
    l.open(WindowId(1), 0).unwrap();
    l.switch_workspace(false);
    l.switch_workspace(false); // already the last
    assert_eq!((l.focused(), l.shape(0)), (None, (1, 2)));
    l.move_to_workspace(false); // nothing to move
    l.move_to_workspace(true); // nothing to move
    l.open(WindowId(2), 0).unwrap(); // here: a new empty one below
    assert_eq!(l.shape(0), (1, 3));
    l.switch_workspace(true);
    l.close(WindowId(1)); // shown, so kept while shown
    assert_eq!(l.shape(0), (1, 3));
    l.check().unwrap();
    l.switch_workspace(false); // left: it goes
    assert_eq!((l.shape(0), l.focused()), ((1, 2), Some(WindowId(2))));
    l.check().unwrap();
}

#[test]
fn focusing_a_hidden_window_shows_its_workspace_and_display() {
    let mut l = two();
    l.open(WindowId(1), 0).unwrap();
    l.open(WindowId(2), 1).unwrap();
    l.open(WindowId(3), 1).unwrap();
    l.focus(WindowId(3));
    l.move_to_workspace(false);
    l.focus_display(true);
    assert_eq!(l.focused(), Some(WindowId(1)));
    l.focus(WindowId(3));
    assert_eq!(l.focused(), Some(WindowId(3)));
    assert_eq!(l.frames().1, vec![(WindowId(2), 1)]);
    l.focus(WindowId(9)); // unknown: nothing
    assert_eq!(l.focused(), Some(WindowId(3)));
    l.close(WindowId(3)); // its workspace empties, shown: kept
    l.check().unwrap();
}

#[test]
fn focus_runs_on_past_a_strips_end_to_the_display_beside() {
    let mut l = two();
    for (id, display) in [(1, 0), (2, 0), (3, 1)] {
        l.open(WindowId(id), display).unwrap();
    }
    l.focus(WindowId(1));
    l.focus_column(false);
    assert_eq!(l.focused(), Some(WindowId(2)));
    l.focus_column(false);
    assert_eq!(l.focused(), Some(WindowId(3)));
    l.focus_column(false); // the last display: stays
    assert_eq!(l.focused(), Some(WindowId(3)));
    l.focus_column(true);
    assert_eq!(l.focused(), Some(WindowId(2)));
    l.focus_column(true);
    l.focus_column(true); // the first display's first column: stays
    assert_eq!(l.focused(), Some(WindowId(1)));
    let (shown, _) = l.frames();
    let right = shown.iter().find(|(id, _)| id.0 == 3).map(|(_, r)| r.x);
    assert_eq!(right, Some(1212.0), "on the right display");
}

#[test]
fn a_column_moves_to_the_display_beside_and_focus_follows() {
    let mut l = two();
    l.open(WindowId(1), 0).unwrap();
    l.open(WindowId(2), 0).unwrap();
    l.move_to_display(true); // none left of display 0
    l.move_to_display(false);
    assert_eq!(l.focused(), Some(WindowId(2)));
    assert!(l.frames().0.iter().any(|(id, r)| id.0 == 2 && r.x >= RIGHT.x));
    l.focus_display(false); // the last: stays
    l.move_to_display(false);
    l.focus_display(true);
    assert_eq!(l.focused(), Some(WindowId(1)));
    l.move_to_display(false);
    l.move_to_display(true);
    l.focus_display(true);
    l.focus_display(true);
    l.close(WindowId(1));
    l.move_to_display(false); // an empty strip: nothing moves
    assert_eq!((l.windows(), l.focused()), (1, None));
    l.check().unwrap();
}

#[test]
fn displays_are_limited_and_must_exist() {
    let mut l = one();
    assert_eq!(l.open(WindowId(1), 1), Err("no such display".into()));
    for _ in 1..MAX_DISPLAYS {
        l.add_display(Strip::new(RIGHT, 12.0)).unwrap();
    }
    assert_eq!(
        l.add_display(Strip::new(RIGHT, 12.0)),
        Err(format!("at most {MAX_DISPLAYS} displays"))
    );
    assert_eq!(l.shape(MAX_DISPLAYS), (MAX_DISPLAYS, 0));
}

#[test]
fn width_and_height_reach_a_window_on_any_workspace() {
    let mut l = two();
    l.open(WindowId(1), 1).unwrap();
    l.strip_of(WindowId(1))
        .unwrap()
        .set_width(WindowId(1), Width::Fixed(300.0));
    assert_eq!(l.frames().0[0].1.w, 300.0);
    assert!(l.strip_of(WindowId(5)).is_none());
}

#[test]
fn check_finds_each_broken_rule() {
    let mut l = two();
    l.open(WindowId(1), 0).unwrap();
    let broken = |change: &dyn Fn(&mut Layout)| {
        let mut b = l.clone();
        change(&mut b);
        b.check().unwrap_err()
    };
    assert!(broken(&|b| b.focus = 2).starts_with("focus on display 2"));
    assert!(broken(&|b| b.displays[0].active = 5).starts_with("display 0 shows workspace 5"));
    assert!(
        broken(&|b| {
            b.displays[0].workspaces.pop();
        })
        .contains("no empty workspace last")
    );
    assert!(
        broken(&|b| b.displays[0].workspaces.insert(1, Strip::new(LEFT, 12.0))).contains("keeps empty workspace 1")
    );
    assert!(
        broken(&|b| {
            b.displays[1].shown_mut().open(WindowId(1));
            b.displays[1].tidy();
        })
        .contains("in two places")
    );
    let nan = Rect { x: f64::NAN, ..LEFT };
    assert!(
        broken(&|b| {
            b.displays[0].workspaces[0] = Strip::new(nan, 12.0);
            b.displays[0].workspaces[0].open(WindowId(7));
        })
        .contains("window 7 has frame")
    );
    l.check().unwrap();
}

#[test]
fn a_window_already_in_the_layout_is_not_opened_twice() {
    // Found by ClusterFuzzLite: `open 2` twice put window 2 in two places.
    let mut l = two();
    l.open(WindowId(2), 0).unwrap();
    l.open(WindowId(2), 0).unwrap();
    l.open(WindowId(2), 1).unwrap();
    assert_eq!(l.windows(), 1);
    l.check().unwrap();
}

#[test]
fn a_stack_too_tall_for_the_display_beside_stays_where_it_is() {
    // Found by ClusterFuzzLite: a stack moved to a short display had rows
    // under a point tall (a negative height).
    let mut l = one();
    l.add_display(Strip::new(
        Rect {
            x: 1200.0,
            y: 0.0,
            w: 1000.0,
            h: 27.0,
        },
        12.0,
    ))
    .unwrap();
    l.open(WindowId(1), 0).unwrap();
    l.open(WindowId(2), 0).unwrap();
    l.current_mut().consume_or_expel(true);
    l.move_to_display(false);
    assert_eq!(l.focused(), Some(WindowId(2)), "the stack stays on display 0");
    assert_eq!(ids(&l.frames().0), vec![1, 2]);
    l.check().unwrap();
}

#[test]
fn workspaces_are_reached_by_number() {
    let mut l = one();
    l.open(WindowId(1), 0).unwrap();
    l.open(WindowId(2), 0).unwrap();
    l.move_to_workspace(false);
    // Workspaces 1 and 2 hold a window each; 3 is the empty one.
    l.focus_workspace_word(&["1"]).unwrap();
    assert_eq!(l.focused(), Some(WindowId(1)));
    l.focus_workspace_word(&["9"]).unwrap();
    assert_eq!(l.focused(), None);
    assert_eq!(l.shape(0).1, 3);
    l.focus_workspace_word(&["2"]).unwrap();
    l.move_to_workspace_number(1);
    assert_eq!(l.focused(), Some(WindowId(2)));
    assert_eq!(l.shape(0).1, 2);
    l.move_to_workspace_number(1);
    l.move_to_workspace_number(0);
    l.check().unwrap();
    // From the empty workspace there is no column to send.
    l.focus_workspace_word(&["9"]).unwrap();
    l.move_to_workspace_number(1);
    assert_eq!(l.focused(), None);
    l.check().unwrap();
}

#[test]
fn tabs_out_of_sight_are_hidden_on_their_display() {
    let mut l = two();
    l.open(WindowId(1), 1).unwrap();
    l.open(WindowId(2), 1).unwrap();
    l.focus(WindowId(2));
    l.current_mut().consume_or_expel(true);
    l.current_mut().toggle_tabbed();
    let (shown, hidden) = l.frames();
    assert_eq!(ids(&shown), [2]);
    assert_eq!(hidden, [(WindowId(1), 1)]);
    assert_eq!(l.tabs().collect::<Vec<_>>(), [(WindowId(2), 2, 1)]);
    l.check().unwrap();
}

#[test]
fn the_workspace_shown_before_is_one_step_back() {
    let mut l = one();
    for id in 1..=3 {
        l.open(WindowId(id), 0).unwrap();
    }
    l.focus_workspace_previous(); // none yet: stays
    assert_eq!(l.focused(), Some(WindowId(3)));
    l.move_to_workspace_number(2);
    l.focus(WindowId(2));
    l.move_to_workspace_number(3); // [1] [3] [2] [], showing [2]
    assert_eq!(l.shape(0), (1, 4));
    l.focus_workspace_previous();
    assert_eq!(l.focused(), Some(WindowId(1)), "where 2 left from");
    l.focus_workspace_previous();
    assert_eq!(l.focused(), Some(WindowId(2)), "and back");
    // A workspace after the previous one goes: it is still found.
    l.close(WindowId(3)); // [1] [2] []
    l.focus_workspace_previous();
    assert_eq!(l.focused(), Some(WindowId(1)));
    // One before it goes: still found.
    l.switch_workspace(false);
    l.switch_workspace(false); // the empty one, after [2]
    l.close(WindowId(1)); // [2] []
    l.focus_workspace_previous();
    assert_eq!(l.focused(), Some(WindowId(2)));
    // The previous one itself goes: nothing to go back to.
    l.move_to_workspace(false); // [2] moves on, its old place goes
    assert_eq!(l.shape(0), (1, 2));
    l.focus_workspace_previous();
    assert_eq!((l.focused(), l.shape(0)), (Some(WindowId(2)), (1, 2)));
    l.check().unwrap();
}

#[test]
fn a_workspace_moves_up_and_down_the_list_and_stays_shown() {
    let mut l = one();
    l.open(WindowId(1), 0).unwrap();
    l.open(WindowId(2), 0).unwrap();
    l.move_to_workspace(false); // [1] [2] [], showing [2]
    for _ in 0..2 {
        l.move_workspace(true); // [2] [1] []; the top: stays
        let (shown, hidden) = l.frames();
        assert_eq!((ids(&shown), hidden), (vec![2], vec![(WindowId(1), 0)]));
    }
    l.focus_workspace_previous(); // the previous one moved too
    assert_eq!(l.focused(), Some(WindowId(1)));
    l.move_workspace(false); // past the last with windows: the list keeps one empty last
    assert_eq!((l.focused(), l.shape(0)), (Some(WindowId(1)), (1, 3)));
    l.focus_workspace_previous();
    assert_eq!(l.focused(), Some(WindowId(2)));
    l.check().unwrap();
}
