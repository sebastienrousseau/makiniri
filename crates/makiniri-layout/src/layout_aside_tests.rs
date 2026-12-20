// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Windows on another macOS Desktop: set aside and put back.

use crate::protocol::Session;
use crate::{Layout, Rect, Strip, WindowId};

const SCREEN: Rect = Rect {
    x: 0.0,
    y: 0.0,
    w: 1200.0,
    h: 800.0,
};

/// A session showing windows 1 to `n` side by side, focus on `n`.
fn session(n: u32) -> Session {
    let mut s = Session::default();
    s.handle("viewport 0 0 1200 800 12");
    for id in 1..=n {
        s.handle(&format!("open {id}"));
    }
    s
}

fn layout(n: u32) -> Layout {
    let mut l = Layout::new(Strip::new(SCREEN, 12.0));
    for id in 1..=n {
        l.open(WindowId(id), 0).unwrap();
    }
    l
}

#[test]
fn a_window_away_and_back_is_where_it_was() {
    let mut s = session(3);
    s.handle("cycle-width");
    let before = s.handle("focus 2").to_owned();
    let away = s.handle("away 2").to_owned();
    assert!(!away.contains("frame 2 ") && !away.contains("hidden 2"), "{away}");
    assert!(away.contains("focus 3\n"), "focus moves on: {away}");
    assert_eq!(s.handle("focus 2"), away, "a window away cannot be focused");
    let back = s.handle("back 2").to_owned();
    assert!(back.contains("focus 3\n"), "the focus stays: {back}");
    // macOS then focuses the window come back, and the view is as it
    // was; the plan's revision has moved on.
    let frames = |reply: &str| {
        reply
            .lines()
            .filter(|l| !l.starts_with("revision "))
            .collect::<Vec<_>>()
            .join("\n")
    };
    assert_eq!(frames(s.handle("focus 2")), frames(&before));
}

#[test]
fn the_focused_column_keeps_its_place_when_one_comes_back_left_of_it() {
    let mut s = session(4);
    s.handle("away 1");
    let x = |reply: &str| {
        reply
            .lines()
            .find(|l| l.starts_with("frame 4 "))
            .map(|l| l.split(' ').nth(2).unwrap_or_default().to_owned())
    };
    let before = x(s.handle("focus 4"));
    assert_eq!(x(s.handle("back 1")), before);
}

#[test]
fn a_stacked_window_comes_back_in_a_column_as_wide() {
    let mut l = layout(2);
    l.current_mut().consume_or_expel(true);
    l.current_mut().toggle_full_width();
    l.set_aside(WindowId(2));
    assert_eq!(l.windows(), 2, "a window away still counts");
    assert!(l.is_aside(WindowId(2)) && !l.current().contains(WindowId(2)));
    l.put_back(WindowId(2));
    assert!(!l.is_aside(WindowId(2)));
    let frames = l.current().frames();
    assert_eq!(frames.len(), 2, "each in its own column again");
    assert_eq!(frames[1].1.w, frames[0].1.w, "as wide as the column it left");
    l.check().unwrap();
}

#[test]
fn a_window_comes_back_to_the_nearest_place_left() {
    let mut l = layout(2);
    l.move_to_workspace(false);
    l.focus(WindowId(2));
    assert_eq!(l.shape(0).1, 3, "1 shown, 2 below, one empty");
    l.set_aside(WindowId(2));
    l.focus(WindowId(1));
    assert_eq!(l.shape(0).1, 2, "the workspace 2 left is gone");
    l.put_back(WindowId(2));
    assert!(l.ids().any(|id| id == WindowId(2)));
    l.check().unwrap();
    let mut empty = layout(1);
    empty.set_aside(WindowId(1));
    empty.put_back(WindowId(1));
    assert_eq!(empty.focused(), Some(WindowId(1)), "back on its own, so focused");
}

#[test]
fn open_close_and_undo_know_a_window_away() {
    let mut l = layout(2);
    l.set_aside(WindowId(9));
    l.put_back(WindowId(9));
    assert_eq!(l.windows(), 2, "unknown windows change nothing");
    l.set_aside(WindowId(1));
    l.open(WindowId(1), 0).unwrap();
    assert!(!l.is_aside(WindowId(1)), "opening it again brings it back");
    l.set_aside(WindowId(1));
    l.close(WindowId(1));
    assert!(!l.is_aside(WindowId(1)) && l.windows() == 1, "closed away: forgotten");

    let mut s = session(2);
    s.handle("move-left");
    s.handle("away 1");
    let away = s.handle("focus 2").to_owned();
    assert_eq!(s.handle("undo"), away, "nothing to undo past an away");
}

#[test]
fn a_window_opens_at_its_apps_width_once() {
    let mut s = session(1);
    let full = s.handle("open 2 0 1").to_owned();
    assert!(full.contains("frame 2 12 12 1176 776\n"), "full width: {full}");
    assert!(s.handle("open 3 0 0.01").starts_with("error "), "a share out of range");
    assert!(!s.handle("focus 1").contains("frame 3 "), "and nothing opened");
    let half = s.handle("open 4 0 0.5").to_owned();
    assert!(half.contains(" 582 776\n"), "half: {half}");
    s.handle("cycle-width");
    let cycled = s.handle("focus 4").to_owned();
    assert_eq!(s.handle("open 4 0 1"), cycled, "a window held keeps its width");
}

#[test]
fn a_named_windows_column_takes_a_share() {
    let mut s = session(2);
    let full = s.handle("share 1 1").to_owned();
    assert!(full.contains(" 12 1176 776\n") && full.contains("focus 2\n"), "{full}");
    assert!(s.handle("share 1 9").starts_with("error no such window"));
    assert!(s.handle("share 2 1").starts_with("error "), "a share out of range");
    assert!(s.handle("share 1 x").starts_with("error "), "a bad ID");
}

#[test]
fn an_aside_window_counts_in_the_checks_and_needs_an_id() {
    let mut s = session(2);
    assert!(s.handle("away x").starts_with("error needs a numeric ID"));
    assert!(s.handle("back").starts_with("error needs a numeric ID"));
    let mut layout = layout(2);
    layout.set_aside(WindowId(1));
    assert_eq!(layout.check(), Ok(()), "a window set aside is held once");
    assert_eq!(layout.windows(), 2);
}

#[test]
fn windows_set_aside_together_come_back_in_their_order_whatever_order_they_return_in() {
    let ids = |l: &Layout| l.ids().map(|w| w.0).collect::<Vec<_>>();
    let orders = [
        ([1, 2], [1, 2]),
        ([1, 2], [2, 1]),
        ([2, 1], [1, 2]),
        ([2, 1], [2, 1]),
        ([3, 1], [1, 3]),
        ([1, 3], [3, 1]),
    ];
    for (away, back) in orders {
        let mut l = layout(4);
        for w in away {
            l.set_aside(WindowId(w));
        }
        for w in back {
            l.put_back(WindowId(w));
        }
        assert_eq!(ids(&l), [1, 2, 3, 4], "away {away:?}, back {back:?}");
    }
}

#[test]
fn a_desktop_comes_back_as_it_was_left() {
    // The owner's sequence: two windows, the right one focused; another
    // Desktop's window takes the screen; back again, and macOS focusing
    // the right one, the two stand where they stood, whichever order the
    // windows come back in.
    let mut s = session(2);
    let left = s.handle("focus 2").to_owned();
    for line in ["open 3", "fill 3", "away 1", "away 2"] {
        s.handle(line);
    }
    for order in [["away 3", "back 1", "back 2"], ["away 3", "back 2", "back 1"]] {
        for line in order {
            s.handle(line);
        }
        // macOS then focuses the Desktop's front window, as it was left.
        let reply = s.handle("focus 2").to_owned();
        for id in [1, 2] {
            let line = |r: &str| {
                r.lines()
                    .find(|l| l.starts_with(&format!("frame {id} ")))
                    .map(str::to_owned)
            };
            assert_eq!(line(&reply), line(&left), "{order:?}: {reply}");
        }
        assert!(reply.contains("focus 2"), "{order:?}: {reply}");
        for line in ["away 1", "away 2", "back 3"] {
            s.handle(line);
        }
    }
}

#[test]
fn a_window_set_aside_comes_back_whole_on_a_narrower_display() {
    // Found by ClusterFuzzLite on PR #5 (2026-12-20): set aside 594
    // points in on a 1,200-point display, the window came back at the
    // same place on a 1,000-point one after a display change, and ran
    // 88 points past its right edge. It stands where it stood only as
    // far as the screen still shows it whole.
    let mut s = Session::default();
    for line in [
        "displays 4 0 0 1200 800 12 9 1200 0 1000 900 12",
        "open 6",
        "open 1",
        "away 1",
        "displays 9 1200 0 1000 27 12",
        "displays 4 0 0 1200 30 12 9 1200 0 1000 27 12",
    ] {
        s.handle(line);
    }
    let reply = s.handle("open 1").to_owned();
    assert_eq!(s.layout().map(Layout::check), Some(Ok(())), "{reply}");
    assert!(
        reply.contains("frame 1 1706 12 482 3"),
        "flush with the right edge, a gap in: {reply}"
    );
}

/// The frames of a reply, in window order.
fn placed(reply: &str) -> Vec<String> {
    let mut frames: Vec<String> = reply
        .lines()
        .filter(|l| l.starts_with("frame "))
        .map(str::to_owned)
        .collect();
    frames.sort();
    frames
}

#[test]
fn a_desktop_comes_back_as_left_whichever_window_returns_first() {
    let mut s = Session::default();
    s.handle("displays 4 0 0 1440 900 12 9 1440 0 1920 1080 12");
    for line in ["open 1 1", "open 2 1", "open 3 1"] {
        s.handle(line);
    }
    let left = placed(s.handle("open 3 1"));
    for line in ["away 3", "away 2", "away 1"] {
        s.handle(line);
    }
    // macOS lists the windows of a Desktop shown again in any order: the
    // focused one last here.
    s.handle("back 1");
    s.handle("back 2");
    assert_eq!(placed(s.handle("back 3")), left);
}

#[test]
fn only_the_first_window_to_leave_keeps_where_the_focus_stood() {
    let mut s = Session::default();
    s.handle("displays 4 0 0 1440 900 12 9 1440 0 1920 1080 12");
    for line in ["open 1 1", "open 2 1"] {
        s.handle(line);
    }
    let left = placed(s.handle("open 3 1"));
    // Each window takes the focus as the others leave before it.
    for line in ["away 3", "away 2", "away 1", "back 2", "back 3"] {
        s.handle(line);
    }
    assert_eq!(placed(s.handle("back 1")), left);
}

#[test]
fn another_desktops_windows_do_not_reorder_this_ones() {
    let mut s = Session::default();
    s.handle("displays 4 0 0 1440 900 12 9 1440 0 1920 1080 12");
    // Window 9 is on a Desktop left earlier, and stays away.
    for line in ["open 9 1", "away 9", "open 1 1", "open 2 1", "open 3 1"] {
        s.handle(line);
    }
    let left = placed(s.handle("focus 3"));
    for line in ["away 2", "away 3", "away 1", "open 4 1", "away 4", "back 1", "back 2"] {
        s.handle(line);
    }
    assert_eq!(placed(s.handle("back 3")), left);
}

#[test]
fn a_window_whose_neighbours_all_closed_comes_back_last() {
    let lines = |back: [&str; 2]| {
        let mut s = Session::default();
        s.handle("viewport 0 0 1200 800 12");
        // 2 goes to another Desktop alone, its only neighbour closes, then
        // 3 opens and goes too: 3 knows nothing of where 2 was.
        for line in ["open 1", "open 2", "away 2", "close 1", "open 3", "away 3"] {
            s.handle(line);
        }
        s.handle(back[0]);
        let reply = s.handle(back[1]).to_owned();
        let x = |id: u32| {
            reply
                .lines()
                .find_map(|l| l.strip_prefix(&format!("frame {id} ")))
                .and_then(|rest| rest.split(' ').next())
                .and_then(|x| x.parse::<f64>().ok())
        };
        (x(3), x(2))
    };
    for back in [["back 2", "back 3"], ["back 3", "back 2"]] {
        let (three, two) = lines(back);
        assert!(three < two, "{back:?}: 3 at {three:?}, 2 at {two:?}");
    }
}
