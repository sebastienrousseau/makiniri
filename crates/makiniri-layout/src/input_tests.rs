// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::protocol::Session;

#[test]
fn each_line_is_read_into_its_input() {
    assert!(matches!(
        Input::parse("viewport 0 0 1000 800 12"),
        Ok(Input::Viewport(_))
    ));
    assert!(matches!(Input::parse("tick 42"), Ok(Input::Tick(42))));
    assert!(matches!(Input::parse("undo"), Ok(Input::Undo)));
    assert!(matches!(
        Input::parse("seen 3 1 2 300 400 9"),
        Ok(Input::Seen(WindowId(3), Rect { w: 300.0, .. }, Some(9)))
    ));
    assert!(matches!(
        Input::parse("seen 3 1 2 300 400"),
        Ok(Input::Seen(_, _, None))
    ));
}

#[test]
fn a_registry_action_and_every_display_are_read_whole() {
    assert!(matches!(
        Input::parse("width 4 500"),
        Ok(Input::Act(action, _, ref args)) if action.name == "width" && args == &["4", "500"]
    ));
    assert!(matches!(
        Input::parse("displays 7 0 0 1000 800 12 9 1000 0 1200 900 12"),
        Ok(Input::Displays(ref d)) if d.iter().map(|(k, _)| *k).eq([7, 9]) && d[1].1.viewport().x > 999.0
    ));
}

#[test]
fn a_line_that_cannot_be_read_is_refused_whole() {
    for (line, error) in [
        ("frobnicate", "unknown command `frobnicate`"),
        ("tick soon", "tick takes nanoseconds"),
        ("seen 3 1 2 300 400 later", "no such revision"),
        ("displays", "displays needs KEY X Y W H GAP for each display"),
        (
            "displays 7 0 0 1000 800",
            "displays needs KEY X Y W H GAP for each display",
        ),
        ("displays x 0 0 1000 800 12", "a display key is a whole number"),
        ("displays 7 0 0 10 10 12", "viewport too small for its gaps"),
    ] {
        assert_eq!(Input::parse(line).err().as_deref(), Some(error), "{line}");
    }
}

/// `step` is public: input built in code, not read from a line, is
/// refused the same way.
#[test]
fn the_reducer_refuses_what_it_cannot_apply() {
    let mut s = Session::default();
    let frame = Rect {
        x: 0.0,
        y: 0.0,
        w: 10.0,
        h: 10.0,
    };
    assert_eq!(
        s.step(Input::Seen(WindowId(1), frame, None)),
        Err("send viewport first".into())
    );
    assert_eq!(
        s.step(Input::Displays(Vec::new())),
        Err("displays needs a display".into())
    );
    assert!(s.layout().is_none(), "nothing made");
    s.handle("displays 1 0 0 800 600 12");
    let strip = Strip::new(
        Rect {
            x: 0.0,
            y: 0.0,
            w: 800.0,
            h: 600.0,
        },
        12.0,
    );
    let twice = vec![(1, strip.clone()), (1, strip)];
    assert_eq!(s.step(Input::Displays(twice)), Err("display key 1 twice".into()));
    assert_eq!(
        s.layout().unwrap().keys().collect::<Vec<_>>(),
        [1],
        "the arrangement kept"
    );
}

/// The reducer takes typed input directly, as the protocol does after
/// reading a line, and a display change starts a new epoch: a frame read
/// back under the old arrangement is not judged.
#[test]
fn the_reducer_takes_input_and_a_display_change_is_a_new_epoch() {
    let mut s = Session::default();
    let both = "displays 7 0 0 1000 800 12 9 1000 0 1200 900 12";
    s.step(Input::parse(both).unwrap()).unwrap();
    s.step(Input::parse("open 1").unwrap()).unwrap();
    let reply = s.handle("open 2 1").to_owned();
    let revision: u64 = reply
        .lines()
        .find_map(|l| l.strip_prefix("revision "))
        .unwrap()
        .parse()
        .unwrap();
    // The right display goes: its workspace, window 2 in it, moves to the
    // left display as a workspace of its own, not shown.
    let reply = s.handle("displays 7 0 0 1000 800 12").to_owned();
    assert!(reply.contains("hidden 2 0\n") && reply.contains("frame 1 "), "{reply}");
    let after: u64 = reply
        .lines()
        .find_map(|l| l.strip_prefix("revision "))
        .unwrap()
        .parse()
        .unwrap();
    assert!(after > revision);
    // Past the second a size may take to arrive, read-backs stamped
    // before the change are not judged: a moved one gets no snap, and a
    // resized one's width is not taken.
    s.handle("tick 2000000000");
    for line in ["seen 1 500 500 482 776", "seen 1 12 12 300 776"] {
        let reply = s.handle(&format!("{line} {revision}")).to_owned();
        assert!(
            !reply.contains("snap") && reply.contains("frame 1 12 12 482 776\n"),
            "{reply}"
        );
    }
    // Stamped now, each is judged.
    assert!(s.handle(&format!("seen 1 500 500 482 776 {after}")).contains("snap 1"));
    let reply = s.handle(&format!("seen 1 12 12 300 776 {after}")).to_owned();
    assert!(reply.contains("frame 1 12 12 300 776\n"), "{reply}");
    assert_eq!(s.layout().unwrap().keys().collect::<Vec<_>>(), [7]);
}
