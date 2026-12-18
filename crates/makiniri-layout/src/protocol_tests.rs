// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The line protocol's tests.

use super::*;

fn session() -> Session {
    let mut s = Session::default();
    s.handle("viewport 0 0 1200 800 12");
    s
}

#[test]
fn every_command_replies_with_frames_focus_and_end() {
    let mut s = session();
    assert_eq!(s.handle("open 1"), "frame 1 12 12 582 776\nfocus 1\nend\n");
    for (command, focus) in [
        ("open 2", 2),
        ("focus-left", 1),
        ("focus-right", 2),
        ("move-left", 2),
        ("move-right", 2),
        ("cycle-width", 2),
        ("toggle-full-width", 2),
        ("width 1 300", 2),
        ("share 0.25", 2),
        ("consume-or-expel-left", 2),
        ("height 2 300", 2),
        ("focus-up", 1),
        ("focus-down", 2),
        ("consume-or-expel-right", 2),
        ("focus 1", 1),
        ("focus 7", 1),
        ("focus-last", 2),
        ("focus-first", 1),
        ("move-last", 1),
        ("move-first", 1),
        ("center-column", 1),
        ("width-by 0.1", 1),
        ("width-by -0.1", 1),
        ("move-to-workspace 2", 1),
        ("workspace 1", 2),
        ("workspace 2", 1),
        ("toggle-tabbed", 1),
        ("toggle-tabbed", 1),
        ("cycle-height", 1),
        ("reset-heights", 1),
    ] {
        assert!(
            s.handle(command).ends_with(&format!("focus {focus}\nend\n")),
            "{command}"
        );
    }
    assert_eq!(s.handle("close 2"), "frame 1 12 12 300 776\nfocus 1\nend\n");
    assert_eq!(s.handle("close 1"), "focus -\nend\n");
}

#[test]
fn the_overview_places_every_window_on_every_workspace() {
    let mut s = session();
    s.handle("display 1200 0 1000 800 12");
    s.handle("open 1");
    s.handle("open 2");
    s.handle("consume-or-expel-left");
    s.handle("open 3");
    s.handle("move-to-workspace-down");
    s.handle("open 4 1");
    let reply = s.handle("overview");
    let places: Vec<&str> = reply.lines().filter(|l| l.starts_with("place ")).collect();
    // Display, workspace, column, window: 1 and 2 stacked in a column.
    assert_eq!(
        places,
        ["place 0 0 0 1", "place 0 0 0 2", "place 0 1 0 3", "place 1 0 0 4"]
    );
    assert!(reply.ends_with("focus 3\nplace 0 0 0 1\nplace 0 0 0 2\nplace 0 1 0 3\nplace 1 0 0 4\nend\n"));
    assert!(!s.handle("focus 1").contains("place "), "only when asked");
}

#[test]
fn a_tabbed_column_names_its_bar() {
    let mut s = session();
    s.handle("open 1");
    s.handle("open 2");
    s.handle("consume-or-expel-left");
    assert_eq!(
        s.handle("toggle-tabbed"),
        "frame 2 12 12 582 776\nhidden 1 0\ntabs 2 2 1\nfocus 2\nend\n"
    );
}

#[test]
fn workspaces_and_displays_answer_with_hidden_windows() {
    let mut s = session();
    assert_eq!(s.handle("display 1200 0 1000 800 12"), "focus -\nend\n");
    s.handle("open 1 0");
    s.handle("open 2 1");
    s.handle("open 3");
    assert!(s.handle("focus 3").ends_with("focus 3\nend\n"));
    assert_eq!(
        s.handle("move-to-workspace-down"),
        "frame 3 12 12 582 776\nframe 2 1212 12 482 776\nhidden 1 0\nfocus 3\nend\n"
    );
    for (command, focus) in [
        ("workspace-up", "1"),
        ("workspace-down", "3"),
        ("move-to-workspace-up", "3"),
        ("focus-right", "2"), // past the strip's end: the next display
        ("focus-display-right", "2"),
        ("focus-left", "3"),
        ("focus-display-left", "3"),
        ("move-to-display-right", "3"),
        ("move-to-display-left", "3"),
        ("width 2 400", "3"),
        ("height 2 400", "3"),
        ("width 9 400", "3"),
        ("height 9 400", "3"),
    ] {
        assert!(
            s.handle(command).ends_with(&format!("focus {focus}\nend\n")),
            "{command}"
        );
    }
    assert_eq!(s.handle("open 4 2"), "error no such display\nend\n");
    assert_eq!(s.handle("open 4 x"), "error needs a display number\nend\n");
    assert_eq!(s.handle("display 0 0 1"), "error viewport needs X Y W H GAP\nend\n");
    for _ in 2..crate::MAX_DISPLAYS {
        s.handle("display 2200 0 1000 800 12");
    }
    assert_eq!(
        s.handle("display 2200 0 1000 800 12"),
        format!("error at most {} displays\nend\n", crate::MAX_DISPLAYS)
    );
    assert!(s.layout().is_some_and(|l| l.check().is_ok()));
}

#[test]
fn bad_input_is_an_error_reply_never_a_panic() {
    let mut s = Session::default();
    assert_eq!(s.handle("open 1"), "error send viewport first\nend\n");
    for (line, message) in [
        ("viewport 1 2 3", "viewport needs X Y W H GAP"),
        ("viewport a 2 3 4 5", "bad number"),
        ("viewport nan 0 1200 800 12", "viewport must be finite"),
        ("viewport 0 0 20 800 12", "viewport too small for its gaps"),
        ("viewport 0 0 1200 800 -1", "gap must be at least 0"),
    ] {
        assert_eq!(s.handle(line), format!("error {message}\nend\n"), "{line}");
    }
    let mut s = session();
    assert_eq!(s.handle("open x"), "error needs a numeric ID\nend\n");
    assert_eq!(s.handle("close"), "error needs a numeric ID\nend\n");
    assert_eq!(s.handle("focus -1"), "error needs a numeric ID\nend\n");
    assert_eq!(s.handle("share 0.5"), "error no column to size\nend\n");
    assert_eq!(s.handle("width x 100"), "error needs a numeric ID\nend\n");
    assert_eq!(s.handle("height x 100"), "error needs a numeric ID\nend\n");
    s.handle("open 1");
    for line in [
        "width 1",
        "width 1 0",
        "width 1 nan",
        "width 1 2000000",
        "share 2",
        "share x",
        "height 1 0",
        "height 1",
        "width-by 2",
        "width-by x",
        "workspace 0",
        "workspace x",
        "move-to-workspace 0",
    ] {
        assert!(s.handle(line).starts_with("error needs a number from"), "{line}");
    }
    assert_eq!(s.handle("fly"), "error unknown command `fly`\nend\n");
    assert_eq!(s.handle(""), "error unknown command ``\nend\n");
}

#[test]
fn opening_past_the_window_limit_is_refused_stacked_or_not() {
    let mut s = session();
    for id in 0..MAX_WINDOWS {
        s.handle(&format!("open {id}"));
        if id % 2 == 1 {
            s.handle("consume-or-expel-left"); // pairs: half the columns
        }
    }
    assert_eq!(s.layout().map(|l| l.current().len()), Some(MAX_WINDOWS / 2));
    assert_eq!(
        s.handle("open 999999"),
        format!("error at most {MAX_WINDOWS} windows\nend\n")
    );
}

#[test]
fn points_are_whole_and_large_values_still_print() {
    let mut out = String::new();
    for value in [
        0.0,
        -0.3,
        7.5,
        -12.6,
        1.0,
        1_234_567.0,
        4_294_967_295.0,
        9e15,
        1e300,
        f64::NAN,
    ] {
        push_points(&mut out, value);
        out.push(' ');
    }
    assert_eq!(
        out,
        format!("0 0 8 -13 1 1234567 4294967295 9000000000000000 {} NaN ", 1e300_f64)
    );
}

#[test]
fn scripts_keep_the_invariants() {
    assert_eq!(
        run_script(b"viewport 0 0 1200 800 12\nopen 1\nopen 2\nclose 1\n\xff\n"),
        Ok(())
    );
    assert_eq!(run_script(b"open 1\n"), Ok(()));
}

/// The frames and focus a reply gives, without the closing `end`.
fn shape(s: &mut Session, command: &str) -> String {
    s.handle(command).to_owned()
}

#[test]
fn undo_takes_back_shape_changes_but_not_focus() {
    let mut s = session();
    let empty = shape(&mut s, "undo");
    assert_eq!(empty, "focus -\nend\n", "nothing to undo changes nothing");
    let one = shape(&mut s, "open 1");
    s.handle("move-left");
    assert_eq!(s.history.len(), 1, "a move at the strip's end is recorded");
    assert_eq!(shape(&mut s, "undo"), one, "and skipped: undo finds nothing to change");
    assert!(s.history.is_empty());
    let two = shape(&mut s, "open 2");
    assert!(s.history.is_empty(), "opening is not undone");
    assert_ne!(shape(&mut s, "move-left"), two);
    assert_eq!(shape(&mut s, "undo"), two);
    s.handle("focus-left");
    assert!(s.history.is_empty(), "focus is not undone");
    s.handle("cycle-width");
    assert!(s.handle("width 9 0").starts_with("error"));
    assert_eq!(s.history.len(), 1, "a refused command is not recorded");
}

#[test]
fn undo_keeps_the_windows_there_are_now() {
    let mut s = session();
    s.handle("open 1");
    s.handle("open 2");
    s.handle("move-left");
    s.handle("close 1");
    s.handle("open 3");
    s.handle("undo");
    let layout = s.layout().expect("a layout");
    let mut ids: Vec<u32> = layout.ids().map(|id| id.0).collect();
    ids.sort_unstable();
    assert_eq!(ids, [2, 3]);
    assert_eq!(layout.check(), Ok(()));
}

#[test]
fn undo_holds_a_bounded_history_that_a_new_viewport_or_display_clears() {
    let mut s = session();
    s.handle("open 1");
    for _ in 0..MAX_UNDO + 8 {
        s.handle("width-by 0.01");
    }
    assert_eq!(s.history.len(), MAX_UNDO);
    s.handle("display 1200 0 800 600 12");
    assert!(s.history.is_empty());
    s.handle("cycle-width");
    s.handle("viewport 0 0 1200 800 12");
    assert!(s.history.is_empty());
}

#[test]
fn bring_moves_a_window_here_and_undo_sends_it_back() {
    let mut s = session();
    s.handle("open 1");
    s.handle("open 2");
    s.handle("move-to-workspace 2");
    let away = shape(&mut s, "workspace 1");
    assert!(away.contains("hidden 2 0") && away.ends_with("focus 1\nend\n"));
    let here = shape(&mut s, "bring 2");
    assert!(here.contains("frame 2 ") && here.ends_with("focus 2\nend\n"));
    assert_eq!(shape(&mut s, "bring 2"), here, "a window already here is only focused");
    assert!(
        s.handle("bring 99").ends_with("focus 2\nend\n"),
        "an unknown window changes nothing"
    );
    assert!(s.handle("bring").starts_with("error"), "bring names a window");
    s.handle("undo");
    assert!(
        shape(&mut s, "workspace 1").contains("hidden 2 0"),
        "back on its own workspace"
    );
    assert!(
        shape(&mut s, "undo").contains("frame 2 "),
        "and before that, beside window 1"
    );
    assert_eq!(s.layout().expect("a layout").check(), Ok(()));
}
