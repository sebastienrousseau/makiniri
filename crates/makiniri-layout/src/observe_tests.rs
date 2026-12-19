// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Frames read back, judged: through the protocol, as the app sends them.

use super::{IdHasher, Planned, Watch, replan};
use crate::protocol::Session;
use crate::{Rect, WindowId};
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

/// What the watch held before it kept its windows in reply order: a
/// map, each window updated as the reply shows it, then every window
/// not shown dropped. The watch must hold exactly this after any reply.
fn reference(map: &mut std::collections::HashMap<u32, Planned>, shown: &[(u32, Rect)], revision: u64) {
    for &(id, rect) in shown {
        map.entry(id)
            .and_modify(|p| {
                replan(p, rect, revision);
            })
            .or_insert_with(|| Planned::new(rect, revision));
    }
    map.retain(|id, _| shown.iter().any(|s| s.0 == *id));
}

fn bits(p: &Planned) -> [u64; 9] {
    [
        p.rect.x.to_bits(),
        p.rect.y.to_bits(),
        p.rect.w.to_bits(),
        p.rect.h.to_bits(),
        p.before[0].to_bits(),
        p.before[1].to_bits(),
        p.waiting,
        u64::from(p.snapped),
        p.revision,
    ]
}

/// A seeded generator (xorshift), so a failure replays.
struct Seeded(u64);

impl Seeded {
    fn below(&mut self, n: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        usize::try_from(self.0 % n as u64).unwrap_or(0)
    }
}

/// The next reply's order: the last one with a window swapped, closed,
/// opened, moved to an end, or every window replaced (another
/// workspace), or unchanged; ids are drawn from 0 to 59.
fn reorder(order: &mut Vec<u32>, rng: &mut Seeded) {
    let len = order.len();
    let fresh = |order: &Vec<u32>, rng: &mut Seeded| loop {
        let id = u32::try_from(rng.below(60)).unwrap_or(0);
        if !order.contains(&id) {
            break id;
        }
    };
    match rng.below(8) {
        0 if len > 1 => {
            let at = rng.below(len - 1);
            order.swap(at, at + 1);
        }
        1 if len > 0 => {
            order.remove(rng.below(len));
        }
        2 if len < 40 => {
            let id = fresh(order, rng);
            order.insert(rng.below(len + 1), id);
        }
        3 if len > 0 => {
            let id = order.remove(rng.below(len));
            order.push(id);
        }
        4 if len > 0 => {
            let id = order.remove(rng.below(len));
            order.insert(0, id);
        }
        5 => {
            let count = rng.below(30);
            order.clear();
            for _ in 0..count {
                let id = fresh(order, rng);
                order.push(id);
            }
        }
        _ => {}
    }
}

#[test]
fn the_watch_holds_what_a_map_of_every_window_would() {
    let mut rng = Seeded(0x5EED_1234_ABCD_0001);
    let (mut watch, mut map) = (Watch::default(), std::collections::HashMap::new());
    let mut order: Vec<u32> = (0..12).collect();
    let mut rects = [Rect {
        x: 0.0,
        y: 0.0,
        w: 100.0,
        h: 100.0,
    }; 60];
    for step in 0..5000 {
        reorder(&mut order, &mut rng);
        // Scroll every window, or resize one, or leave them.
        match rng.below(3) {
            0 => rects.iter_mut().for_each(|r| r.x += 10.0),
            1 => rects[rng.below(60)].w += 50.0,
            _ => {}
        }
        let shown: Vec<(u32, Rect)> = order.iter().map(|&id| (id, rects[id as usize])).collect();
        watch.sync(|plan| shown.iter().for_each(|&(id, r)| plan.plan(WindowId(id), r)));
        reference(&mut map, &shown, watch.revision());
        assert_eq!(watch.ids, order, "step {step}");
        for (id, plan) in watch.ids.iter().zip(&watch.plans) {
            assert_eq!(bits(plan), bits(&map[id]), "step {step}, window {id}");
        }
        // A frame read back between replies: waited on, or put back.
        if let Some(&id) = order.get(rng.below(order.len().max(1))) {
            let at = watch.ids.iter().position(|&i| i == id).unwrap_or(0);
            let entry = map.get_mut(&id).map(|p| {
                p.waiting = step;
                p.snapped = true;
                bits(p)
            });
            watch.plans[at].waiting = step;
            watch.plans[at].snapped = true;
            assert_eq!(entry, Some(bits(&watch.plans[at])));
        }
    }
}

/// The revision a reply names on its `revision N` line.
fn revision(reply: &str) -> u64 {
    reply
        .lines()
        .find_map(|l| l.strip_prefix("revision "))
        .and_then(|n| n.parse().ok())
        .unwrap_or(u64::MAX)
}

#[test]
fn a_frame_read_back_under_an_older_revision_is_never_judged() {
    let mut s = two();
    let before = revision(s.handle("tick 0"));
    let after = revision(s.handle("share 0.75"));
    assert!(after > before, "{before} then {after}");
    // Read back under the old plan, delivered late: not the person's
    // width, not a stray, and not waited on.
    s.handle(&format!("tick {}", 5 * SECOND));
    let stale = s.handle(&format!("seen 1 12 12 300 776 {before}")).to_owned();
    assert!(!stale.contains("snap"), "{stale}");
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 879 776");
    assert!(!s.handle(&format!("seen 1 40 40 879 776 {before}")).contains("snap"));
    // The same frame under the plan it answers is judged as before.
    s.handle(&format!("seen 1 12 12 300 776 {after}"));
    assert_eq!(frame(&mut s, 1), "frame 1 12 12 300 776");
    // A revision the model never gave is refused.
    assert!(s.handle("seen 1 12 12 300 776 x").starts_with("error "));
    assert!(
        s.handle(&format!("seen 1 12 12 300 776 {}", u64::MAX))
            .starts_with("error ")
    );
}

#[test]
fn a_display_change_makes_every_earlier_frame_read_back_stale() {
    let mut s = two();
    let before = revision(s.handle("tick 0"));
    s.handle("viewport 0 0 1000 800 12");
    s.handle("open 1");
    s.handle("open 2");
    let stray = s.handle(&format!("seen 1 12 12 582 776 {before}")).to_owned();
    assert!(!stray.contains("snap"), "{stray}");
    assert!(!frame(&mut s, 1).contains(" 582 "));
}
