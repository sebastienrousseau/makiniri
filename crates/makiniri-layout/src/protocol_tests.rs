// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The line protocol's tests.

use super::*;
use crate::Centre;

fn session() -> Session {
    let mut s = Session::default();
    s.handle("viewport 0 0 1200 800 12");
    s
}

#[test]
fn every_command_replies_with_frames_focus_and_end() {
    let mut s = session();
    assert_eq!(
        s.handle("open 1"),
        "frame 1 12 12 582 776\ncolumn 0 1\nworkspace 0 1\nrevision 1\nfocus 1\nend\n"
    );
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
    assert_eq!(
        s.handle("close 2"),
        "frame 1 12 12 300 776\ncolumn 0 1\nworkspace 0 1\nrevision 19\nfocus 1\nend\n"
    );
    assert_eq!(s.handle("close 1"), "workspace 0 1\nrevision 20\nfocus -\nend\n");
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
        "frame 2 12 12 582 776\nhidden 1 0\ntabs 2 2 1\ncolumn 0 1\nworkspace 0 1\nrevision 4\nfocus 2\nend\n"
    );
}

#[test]
fn workspaces_and_displays_answer_with_hidden_windows() {
    let mut s = session();
    assert_eq!(
        s.handle("display 1200 0 1000 800 12"),
        "workspace 0 1\nrevision 0\nfocus -\nend\n"
    );
    s.handle("open 1 0");
    s.handle("open 2 1");
    s.handle("open 3");
    assert!(s.handle("focus 3").ends_with("focus 3\nend\n"));
    assert_eq!(
        s.handle("move-to-workspace-down"),
        "frame 3 12 12 582 776\nframe 2 1212 12 482 776\nhidden 1 0\ncolumn 0 1\nworkspace 1 2\nrevision 4\nfocus 3\nend\n"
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
fn scripts_keep_the_invariants() {
    assert_eq!(
        run_script(b"viewport 0 0 1200 800 12\nopen 1\nopen 2\nclose 1\n\xff\n"),
        Ok(())
    );
    assert_eq!(run_script(b"open 1\n"), Ok(()));
}

/// The reply to `command` without its revision line, which
/// moves on with every change, undo included.
fn shape(s: &mut Session, command: &str) -> String {
    let reply = s.handle(command);
    reply
        .lines()
        .filter(|l| !l.starts_with("revision "))
        .flat_map(|l| [l, "\n"])
        .collect()
}

#[test]
fn undo_takes_back_shape_changes_but_not_focus() {
    let mut s = session();
    let empty = shape(&mut s, "undo");
    assert_eq!(
        empty, "workspace 0 1\nfocus -\nend\n",
        "nothing to undo changes nothing"
    );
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
    let undone = s.handle("undo").to_owned();
    s.handle("workspace 1");
    assert!(
        undone.contains("hidden 2 0")
            && s.layout()
                .expect("a layout")
                .hidden()
                .any(|(id, d)| id.0 == 2 && d == 0),
        "back on its own workspace, named hidden once"
    );
    assert!(
        shape(&mut s, "undo").contains("frame 2 "),
        "and before that, beside window 1"
    );
    assert_eq!(s.layout().expect("a layout").check(), Ok(()));
}

/// The `frame` and `hidden` lines of a reply, each set apart.
fn placed(reply: &str) -> (Vec<&str>, Vec<&str>) {
    let lines: Vec<&str> = reply.lines().collect();
    let pick = |kind: &str| lines.iter().copied().filter(|l| l.starts_with(kind)).collect();
    (pick("frame "), pick("hidden "))
}

/// P0.6: a column more than a screen away on either side is parked, as
/// a hidden workspace's windows are, so moving along the strip changes
/// only the few frames near the screen, not every window's. Within a
/// screen of either edge a window keeps its frame, so it glides in and
/// out of view.
#[test]
fn a_column_more_than_a_screen_away_is_parked() {
    let mut s = session(); // a 1200-point screen
    for id in 0..40 {
        s.handle(&format!("open {id}"));
    }
    let reply = s.handle("focus-first").to_owned();
    let (frames, hidden) = placed(&reply);
    assert!(frames.len() < 10, "only columns near the screen: {}", frames.len());
    let mut parked = 0;
    s.layout()
        .expect("a layout")
        .each_placed(|_, _, rect| parked += usize::from(rect.is_none()));
    assert_eq!(frames.len() + parked, 40, "every window is framed or parked");
    assert!(
        !hidden.is_empty() && hidden.len() <= parked,
        "newly parked ones are named"
    );
    for frame in &frames {
        let x: f64 = frame.split(' ').nth(2).and_then(|x| x.parse().ok()).expect("an x");
        assert!((-1200.0..2400.0).contains(&x), "framed within a screen: {frame}");
    }
    assert!(hidden.contains(&"hidden 39 0"), "the far end is parked on display 0");
    assert!(reply.contains("column 0 40\n"), "the place and count, framed or not");
    // A step along the strip names only what changed: the frames near
    // the screen, and a window newly parked, not every parked one again.
    let (after, parked) = placed(s.handle("focus-right"));
    assert!(
        after.len() < 10 && parked.len() < 3,
        "{} parked named again",
        parked.len()
    );
    // Back at the far end, the first column is parked in its turn.
    let (frames, hidden) = placed(s.handle("focus-last"));
    assert!(frames.iter().any(|f| f.starts_with("frame 39 ")));
    assert!(hidden.contains(&"hidden 0 0"));
    assert_eq!(s.layout().expect("a layout").check(), Ok(()));
}

/// What Makiniri keeps from a reply, as the Tiler does: a window named
/// hidden is parked on its display until a frame names it again (`None`).
fn keep(client: &mut std::collections::BTreeMap<u32, Option<usize>>, reply: &str) {
    for line in reply.lines() {
        let mut words = line.split(' ');
        let kind = words.next();
        let mut numbers = words.map(|w| w.parse::<usize>().ok());
        match (kind, numbers.next().flatten().and_then(|id| u32::try_from(id).ok())) {
            (Some("frame"), Some(id)) => {
                client.insert(id, None);
            }
            (Some("hidden"), Some(id)) => {
                client.insert(id, numbers.next().flatten());
            }
            _ => {}
        }
    }
}

/// The model's own view: each window's display where it is hidden.
fn hidden_in(layout: &Layout) -> std::collections::BTreeMap<u32, Option<usize>> {
    let mut model = std::collections::BTreeMap::new();
    layout.each_placed(|display, id, rect| {
        model.insert(id.0, rect.is_none().then_some(display));
    });
    for (id, display) in layout.hidden() {
        model.insert(id.0, Some(display));
    }
    model
}

/// A client keeping parked windows as the Tiler does, and forgetting a
/// closed one, matches the model's own view after every command of a
/// long mixed run on two displays and several workspaces, window by
/// window and display by display.
#[test]
fn a_client_keeping_parked_windows_agrees_with_the_model() {
    let mut s = session();
    s.handle("display 1200 0 1000 800 12");
    let commands = [
        "focus-left",
        "move-right",
        "focus-right",
        "cycle-width",
        "move-left",
        "focus-first",
        "focus-last",
        "move-to-workspace-down",
        "workspace-down",
        "workspace-up",
        "focus-display-right",
        "move-to-display-left",
        "consume",
        "expel",
        "toggle-tabbed",
        "focus-down",
        "undo",
        "center-column",
    ];
    let mut client = std::collections::BTreeMap::new();
    let (mut next, mut seed) = (0u32, 0x9E37_79B9_7F4A_7C15_u64);
    for step in 0..3000 {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        let roll = usize::try_from(seed % 1000).expect("small");
        let command = if roll < 120 || client.len() < 4 {
            next += 1;
            format!("open {next}")
        } else if roll < 200 {
            let ids: Vec<u32> = client.keys().copied().collect();
            format!("close {}", ids[roll % ids.len()])
        } else {
            commands[roll % commands.len()].to_owned()
        };
        let reply = s.handle(&command).to_owned();
        if let Some(id) = command.strip_prefix("close ") {
            client.remove(&id.parse::<u32>().expect("an id"));
        }
        keep(&mut client, &reply);
        assert_eq!(
            client,
            hidden_in(s.layout().expect("a layout")),
            "step {step}: {command}"
        );
    }
}

#[test]
fn niri_centring_options_hold_across_viewport_undo_and_new_workspaces() {
    let mut s = session();
    assert!(s.handle("open 1").contains("frame 1 12 12 582 776"));
    assert!(
        s.handle("always-center-single-column on")
            .contains("frame 1 309 12 582 776")
    );
    for bad in [
        "center-focused-column sometimes",
        "always-center-single-column",
        "center-focused-column always never",
    ] {
        assert!(s.handle(bad).starts_with("error "), "{bad}");
    }
    s.handle("center-focused-column always");
    s.handle("open 2");
    s.handle("move-to-workspace-down"); // a new workspace follows the options
    assert!(
        s.handle("open 3").contains("frame 3 309 12 582 776"),
        "3 beside 2 on the new workspace, centred"
    );
    s.handle("undo");
    s.handle("viewport 0 0 1200 800 12");
    let centre = s.layout().unwrap().centre();
    assert_eq!(
        centre,
        Centre {
            focused: crate::Focused::Always,
            single: true
        }
    );
    s.handle("center-focused-column never");
    s.handle("always-center-single-column off");
    assert_eq!(s.layout().unwrap().centre(), Centre::default());
}

#[test]
fn niris_preset_widths_are_stepped_through_and_kept() {
    let mut s = session();
    assert!(s.handle("open 1").contains("frame 1 12 12 582 776"), "half by default");
    assert!(
        s.handle("preset-widths 0.75 0.25 0.25").contains(" 582 776"),
        "no column changes"
    );
    assert!(s.handle("cycle-width").contains(" 879 776"), "half to three quarters");
    assert!(s.handle("cycle-width").contains(" 285 776"), "round to a quarter");
    assert!(s.handle("cycle-width-back").contains(" 879 776"), "and back round");
    s.handle("undo");
    s.handle("viewport 0 0 1200 800 12");
    assert_eq!(
        s.layout().unwrap().presets().shares(),
        [0.25, 0.75],
        "sorted, once each, kept"
    );
    s.handle("preset-widths");
    assert_eq!(
        s.layout().unwrap().presets(),
        crate::Presets::default(),
        "none: niri's own"
    );
    for bad in [
        "preset-widths 0.01",
        "preset-widths 2",
        "preset-widths half",
        &"preset-widths 0.5 ".repeat(13),
    ] {
        assert!(s.handle(bad).starts_with("error "), "{bad}");
    }
    assert_eq!(crate::Presets::new(&[]), None);
    assert_eq!(crate::Presets::default().shares().len(), 5);
}

#[test]
fn named_workspaces_stay_and_are_reached_by_name_from_any_display() {
    let mut s = Session::default();
    s.handle("displays 0 0 0 1200 800 12 1 1200 0 1200 800 12");
    s.handle("open 1");
    let reply = s.handle("workspace-names mail code");
    assert!(
        reply.contains("workspace 2 3\n"),
        "1's workspace below the two named: {reply}"
    );
    assert_eq!(s.layout().unwrap().names(), ["mail", "code"]);
    assert!(
        s.handle("workspace mail").contains("workspace 0 3 mail\n"),
        "shown by name, kept while empty"
    );
    assert!(
        s.handle("workspace 3").contains("workspace 2 3\n"),
        "a number still counts from the top"
    );
    s.handle("open 2 1");
    s.handle("focus 2"); // on the second display
    let moved = s.handle("move-to-workspace code");
    assert!(
        moved.contains("workspace 1 3 code\n") && moved.contains("focus 2"),
        "{moved}"
    );
    s.handle("workspace-down");
    s.handle("undo");
    s.handle("viewport 0 0 1200 800 12");
    assert_eq!(
        s.layout().unwrap().names(),
        ["mail", "code"],
        "kept across undo and a new viewport"
    );
    assert!(s.handle("workspace-names mail").contains("workspace "), "fewer names");
    assert_eq!(s.layout().unwrap().names(), ["mail"]);
    s.handle("move-to-workspace mail"); // nothing focused here: nothing moves
    for bad in [
        "workspace-names 2",
        "workspace-names a a",
        "workspace nowhere",
        "workspace a b",
        "move-to-workspace nowhere",
    ] {
        assert!(
            s.handle(bad).starts_with("error needs a number from") || bad.starts_with("workspace-names"),
            "{bad}"
        );
        assert!(s.handle(bad).starts_with("error "), "{bad}");
    }
    let ten: Vec<String> = (0..10).map(|i| format!("w{i}")).collect();
    assert!(
        s.handle(&format!("workspace-names {}", ten.join(" ")))
            .starts_with("error ")
    );
    s.handle("workspace-names");
    assert_eq!(s.layout().unwrap().names(), [] as [String; 0]);
}

#[test]
fn focus_previous_goes_back_and_forth_wherever_the_window_is() {
    let mut s = Session::default();
    s.handle("displays 0 0 0 1200 800 12 1 1200 0 1200 800 12");
    s.handle("focus-previous"); // nothing yet, and nothing focused
    for line in ["open 1", "open 2", "open 3 1", "focus 3", "focus-previous"] {
        s.handle(line);
    }
    assert_eq!(
        s.layout().unwrap().focused(),
        Some(WindowId(2)),
        "a click elsewhere, then back"
    );
    assert!(
        s.handle("focus-previous").contains("focus 3\n"),
        "and back again, on the other display"
    );
    s.handle("move-to-workspace 2"); // 3 goes, and is followed
    s.handle("focus 1");
    assert!(s.handle("focus-previous").contains("focus 3\n"), "to its workspace");
    s.handle("focus 1");
    s.handle("close 3");
    s.handle("focus-previous"); // closed: nothing
    assert_eq!(s.layout().unwrap().focused(), Some(WindowId(1)));
    s.handle("open 4");
    s.handle("move-left"); // keeps the focus on 4: still 1 to go back to
    assert!(s.handle("focus-previous").contains("focus 1\n"));
    s.handle("bring 2"); // an undoable action that moves the focus counts too
    assert!(s.handle("focus-previous").contains("focus 1\n"));
}

#[test]
fn a_new_windows_column_starts_tabbed_when_asked_and_kept() {
    let mut s = session();
    assert!(s.handle("default-column-display tabbed").ends_with("end\n"));
    s.handle("undo");
    s.handle("viewport 0 0 1200 800 12"); // kept by undo and a new viewport
    s.handle("open 1");
    s.handle("open 2");
    let both = s.handle("consume-or-expel-left");
    assert!(both.contains("hidden 1 0\ntabs 2 2 1\n"), "a tab of 2 at once: {both}");
    s.handle("default-column-display normal");
    s.handle("open 3");
    s.handle("open 4");
    assert!(
        !s.handle("consume-or-expel-left").contains("tabs 4"),
        "normal again: 3 and 4 in rows"
    );
    assert!(
        s.handle("default-column-display stacked")
            .starts_with("error default-column-display takes")
    );
}

#[test]
fn niris_preset_heights_are_stepped_through_and_kept() {
    let mut s = session();
    s.handle("open 1");
    s.handle("open 2");
    s.handle("consume-or-expel-left"); // 2 under 1, each half of 776 less the gap: 382
    assert!(s.handle("preset-heights 0.25 1").contains(" 382\n"), "no row changes");
    let room = 776.0 - 12.0;
    let rows = |reply: &str| {
        reply
            .lines()
            .filter(|l| l.starts_with("frame"))
            .map(str::to_owned)
            .collect::<Vec<_>>()
    };
    let whole = rows(s.handle("cycle-height")); // after a half, the next: all of it
    assert!(
        whole.iter().any(|l| l.ends_with(&format!(" {}", room - 1.0))),
        "{whole:?}"
    );
    let quarter = rows(s.handle("cycle-height")); // then round to the first
    assert!(
        quarter
            .iter()
            .any(|l| l.ends_with(&format!(" {}", (room * 0.25_f64).round()))),
        "{quarter:?}"
    );
    s.handle("undo");
    s.handle("viewport 0 0 1200 800 12");
    assert_eq!(
        s.layout().unwrap().heights().shares(),
        [0.25, 1.0],
        "kept by undo and a viewport"
    );
    s.handle("preset-heights");
    assert_eq!(
        s.layout().unwrap().heights(),
        crate::Presets::heights(),
        "none: niri's own"
    );
    assert!(s.handle("preset-heights 0").starts_with("error preset-heights takes"));
}

#[test]
fn moving_past_the_end_goes_to_the_display_beside() {
    let mut s = Session::default();
    s.handle("displays 0 0 0 1200 800 12 1 1200 0 1200 800 12");
    s.handle("open 1");
    s.handle("open 2");
    s.handle("focus 1");
    assert!(
        s.handle("move-right-or-to-display-right").contains("column 1 2\n"),
        "moved within"
    );
    let moved = s.handle("move-right-or-to-display-right");
    assert!(
        moved.contains("column 0 1\n") && moved.contains("frame 1 1212"),
        "{moved}"
    );
    s.handle("move-left-or-to-display-left");
    assert_eq!(s.layout().unwrap().focused(), Some(WindowId(1)));
    assert!(
        s.handle("move-left-or-to-display-left").contains("column 0 2\n"),
        "back, then left within"
    );
    s.handle("undo");
    assert!(s.handle("move-left-or-to-display-left").contains("column 0 2\n"));
}

#[test]
fn asking_for_the_workspace_shown_goes_back_when_niri_would() {
    let mut s = Session::default();
    s.handle("viewport 0 0 1200 800 12");
    s.handle("open 1");
    s.handle("open 2");
    s.handle("move-to-workspace 2"); // 1 on the first, 2 on the second, shown
    assert!(s.handle("workspace 2").contains("workspace 1 2\n"), "off: it stays");
    s.handle("workspace-auto-back-and-forth on");
    assert!(s.handle("workspace 1").contains("workspace 0 2\n"));
    assert!(
        s.handle("workspace 1").contains("workspace 1 2\n"),
        "again: back to the second"
    );
    s.handle("workspace-names mail"); // an empty named one on top: mail, 1's, 2's
    assert!(s.handle("workspace mail").contains("workspace 0 3 mail\n"));
    assert!(s.handle("workspace mail").contains("workspace 2 3\n"), "by name too");
    s.handle("undo");
    s.handle("viewport 0 0 1200 800 12");
    assert!(
        s.layout().unwrap().options().back_and_forth,
        "kept by undo and a new viewport"
    );
    s.handle("workspace-auto-back-and-forth off");
    assert!(!s.layout().unwrap().options().back_and_forth);
    assert!(
        s.handle("workspace-auto-back-and-forth maybe")
            .starts_with("error workspace-auto-back-and-forth takes")
    );
}

#[test]
fn naming_workspaces_keeps_the_way_back() {
    // The previous workspace moves down with the rest.
    let mut s = Session::default();
    s.handle("viewport 0 0 1200 800 12");
    s.handle("open 1");
    s.handle("move-to-workspace 2");
    s.handle("open 2");
    s.handle("workspace 1");
    s.handle("workspace 2");
    s.handle("workspace-names mail");
    assert!(
        s.handle("workspace-previous").contains("workspace 1 2\n"),
        "back to 1's, now second"
    );
}

#[test]
fn the_workspace_line_counts_the_empty_one_only_while_it_shows() {
    let mut s = session();
    let place = |s: &mut Session, line: &str| {
        s.handle(line)
            .lines()
            .find(|l| l.starts_with("workspace "))
            .map(str::to_owned)
    };
    assert_eq!(place(&mut s, "open 1").as_deref(), Some("workspace 0 1"));
    assert_eq!(
        place(&mut s, "workspace-down").as_deref(),
        Some("workspace 1 2"),
        "the empty one, shown"
    );
    assert_eq!(
        place(&mut s, "open 2").as_deref(),
        Some("workspace 1 2"),
        "a new empty one, not shown"
    );
    assert_eq!(place(&mut s, "workspace-up").as_deref(), Some("workspace 0 2"));
}

/// The x of `id`'s frame line in a reply.
fn x_of(reply: &str, id: u32) -> f64 {
    let prefix = format!("frame {id} ");
    let line = reply.lines().find(|l| l.starts_with(&prefix)).expect("a frame line");
    line.split(' ').nth(2).and_then(|x| x.parse().ok()).expect("a number")
}

#[test]
fn a_window_put_on_another_columns_place_moves_its_column_there() {
    // macOS's own tiling (Control-Globe-Shift-arrow) or a drag puts a
    // window where another column is: the columns trade places, as the
    // person meant, instead of the window being put back.
    let mut s = session();
    s.handle("open 1");
    let both = s.handle("open 2").to_owned();
    let (left, right) = (x_of(&both, 1), x_of(&both, 2));
    assert!(left < right);
    // A window moved where no other column is, is still put back once.
    assert!(s.handle("seen 1 12 300 582 776").contains("snap 1"));
    let moved = s.handle(&format!("seen 1 {right} 12 582 776")).to_owned();
    assert!(
        (x_of(&moved, 2) - left).abs() < 1.0 && (x_of(&moved, 1) - right).abs() < 1.0,
        "{moved}"
    );
    // The other window, read back where it was put now, is fine.
    let settled = s.handle(&format!("seen 2 {left} 12 582 776")).to_owned();
    assert!(
        !settled.contains("snap") && (x_of(&settled, 2) - left).abs() < 1.0,
        "{settled}"
    );
    // Unknown windows change nothing; a missing one is an error.
    for line in ["move-onto 99 1", "move-onto 1 99"] {
        let same = s.handle(line).to_owned();
        assert!(
            (x_of(&same, 2) - left).abs() < 1.0 && (x_of(&same, 1) - right).abs() < 1.0,
            "{line}: {same}"
        );
    }
    assert!(s.handle("move-onto 1").starts_with("error"));
    s.handle("move-onto 2 1"); // back as it was swapped, for the undo below
    s.handle("move-onto 1 2");
    // One undo puts the columns back.
    let undone = s.handle("undo").to_owned();
    assert!(
        (x_of(&undone, 1) - left).abs() < 1.0 && (x_of(&undone, 2) - right).abs() < 1.0,
        "{undone}"
    );
}

#[test]
fn a_window_made_to_fill_the_screen_keeps_it() {
    // macOS's Fill puts a window over the whole screen: its column goes to
    // the edges, never taken for a move onto the column under its centre.
    let mut s = session();
    s.handle("open 1");
    s.handle("open 2");
    let filled = s.handle("seen 1 0 0 1200 800").to_owned();
    assert!(filled.contains("frame 1 0 0 1200 800"), "{filled}");
    assert!(!filled.contains("snap") && !filled.contains("frame 2 0 "), "{filled}");
    // Opened filling the screen: the same.
    s.handle("open 3");
    assert!(s.handle("fill 3").contains("frame 3 0 0 1200 800"));
    assert!(s.handle("fill").starts_with("error"));
    let same = s.handle("focus 3").to_owned();
    let unknown = s.handle("fill 99").to_owned();
    let frames = |r: &str| {
        r.lines()
            .filter(|l| l.starts_with("frame "))
            .collect::<Vec<_>>()
            .join("\n")
    };
    assert_eq!(frames(&unknown), frames(&same), "an unknown window changes nothing");
}

#[test]
fn a_swap_by_macos_keeps_the_columns_sizes() {
    // macOS's Arrange Left and Right puts both windows at its own halves
    // (692 wide here, not the strip's 582): after the swap both go back
    // to their columns' sizes, however often macOS's animation moves
    // them, for a second; after that a width is the person's again.
    let mut s = session();
    s.handle("tick 1000000000");
    s.handle("open 1");
    let both = s.handle("open 2").to_owned();
    let (left, right) = (x_of(&both, 1), x_of(&both, 2));
    let swapped = s.handle(&format!("seen 1 {right} 12 594 776")).to_owned();
    assert!(
        swapped.contains("snap 1") && swapped.contains("snap 2"),
        "both put to their columns: {swapped}"
    );
    for line in [
        format!("seen 2 {left} 12 594 776"),
        format!("seen 1 {right} 12 594 776"),
    ] {
        let again = s.handle(&line).to_owned();
        assert!(!again.contains(" 594 ") && again.contains("snap"), "{line}: {again}");
    }
    s.handle("tick 2500000000");
    let later = s.handle(&format!("seen 2 {left} 12 594 776")).to_owned();
    let line = later.lines().find(|l| l.starts_with("frame 2 ")).unwrap_or_default();
    assert!(line.ends_with(" 594 776"), "the person's width: {later}");
}
