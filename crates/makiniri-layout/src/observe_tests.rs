// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Frames read back, judged: through the protocol, as the app sends them.

use super::IdHasher;
use crate::protocol::Session;
use std::hash::Hasher;

const SECOND: u64 = 1_000_000_000;

/// One window on a 1200 by 800 screen, then a second, at `tick 0`.
fn two() -> Session {
    let mut s = Session::default();
    for line in ["viewport 0 0 1200 800 12", "tick 0", "open 1", "open 2", "focus 1"] {
        s.handle(line);
    }
    s
}

fn frame(s: &mut Session, id: u32) -> String {
    let reply = s.handle("overview").to_owned();
    let prefix = format!("frame {id} ");
    reply
        .lines()
        .find(|l| l.starts_with(&prefix))
        .unwrap_or_default()
        .to_owned()
}

#[test]
fn the_old_size_read_back_after_a_new_width_waits_then_is_kept() {
    let mut s = two();
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 582 776");
    s.handle("share 0.75");
    let planned = frame(&mut s, 1);
    assert_eq!(planned, "frame 1 12 12 879 776");
    // Not taken yet: the app is still at 582.
    s.handle(&format!("tick {}", SECOND / 2));
    s.handle("seen 1 12 12 582 776");
    assert_eq!(frame(&mut s, 1), planned);
    // Taken late: nothing to do, and the plan is settled.
    s.handle("seen 1 12 12 879 776");
    assert_eq!(frame(&mut s, 1), planned);
    // An app that never takes it: waited on from the first read back,
    // then, a second on, its width is kept.
    s.handle("share 0.5");
    s.handle(&format!("tick {}", 2 * SECOND));
    s.handle("seen 1 12 12 879 776");
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 582 776");
    s.handle(&format!("tick {}", 2 * SECOND + SECOND / 2));
    s.handle("seen 1 12 12 879 776");
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 582 776");
    s.handle(&format!("tick {}", 3 * SECOND));
    s.handle("seen 1 12 12 879 776");
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 879 776");
}

#[test]
fn a_width_the_person_drags_is_kept_at_once_and_undone() {
    let mut s = two();
    s.handle("share 0.75");
    s.handle("seen 1 12 12 300 776");
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 300 776");
    assert!(frame(&mut s, 2).starts_with("frame 2 324 "));
    s.handle("undo");
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 879 776");
}

#[test]
fn a_stray_is_put_back_once_and_a_stacked_height_is_kept() {
    let mut s = two();
    let expected = format!("{}snap 1\nend\n", body(&mut s));
    assert_eq!(s.handle("seen 1 40 40 582 776"), expected);
    assert!(!s.handle("seen 1 40 40 582 776").contains("snap"));
    s.handle("consume-or-expel-right");
    let stacked = frame(&mut s, 1);
    let words: Vec<&str> = stacked.split(' ').collect();
    s.handle(&format!("seen 1 {} {} {} 200", words[2], words[3], words[4]));
    assert!(frame(&mut s, 1).ends_with(" 200"), "{}", frame(&mut s, 1));
    // A single window's height is the column's: a stray, put back.
    let mut one = Session::default();
    one.handle("viewport 0 0 1200 800 12");
    one.handle("open 1");
    assert!(one.handle("seen 1 12 12 582 300").contains("snap 1\n"));
}

/// The reply's lines before `end`, as a command that changes nothing
/// gets them.
fn body(s: &mut Session) -> String {
    s.handle("tick 0").trim_end_matches("end\n").to_owned()
}

#[test]
fn what_is_not_shown_or_not_a_frame_is_refused_or_ignored() {
    // The clock is taken before any viewport, and answers with nothing.
    assert_eq!(Session::default().handle("tick 5"), "end\n");
    let mut s = two();
    let quiet = body(&mut s) + "end\n";
    assert_eq!(s.handle("seen 9 0 0 100 100"), quiet);
    for line in [
        "tick",
        "tick soon",
        "seen 1 0 0 0 100",
        "seen 1 x 0 10 10",
        "seen 1 0 0 10",
    ] {
        assert!(s.handle(line).starts_with("error "), "{line}");
    }
    // The clock never goes back: an old tick changes nothing.
    s.handle(&format!("tick {}", 5 * SECOND));
    s.handle("share 0.75");
    s.handle("tick 0");
    s.handle("seen 1 12 12 582 776");
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 879 776");
    // A window no longer shown is forgotten.
    s.handle("move-to-workspace-down");
    assert_eq!(s.handle("seen 1 12 12 300 776").matches("snap").count(), 0);
}

#[test]
fn ids_hash_apart_and_bytes_hash_as_their_values() {
    let hash = |id: u32| {
        let mut h = IdHasher::default();
        h.write_u32(id);
        h.finish()
    };
    assert_ne!(hash(1), hash(2));
    let (mut bytes, mut words) = (IdHasher::default(), IdHasher::default());
    bytes.write(&[1, 2]);
    words.write_u64(1);
    words.write_u64(2);
    assert_eq!(bytes.finish(), words.finish());
}

#[test]
fn a_frame_read_back_must_name_a_window_and_four_numbers() {
    let mut s = two();
    for line in ["seen x 0 0 10 10", "seen 1 0 y 10 10", "seen 1 0 0 10 nan"] {
        assert!(s.handle(line).starts_with("error "), "{line}");
    }
}
