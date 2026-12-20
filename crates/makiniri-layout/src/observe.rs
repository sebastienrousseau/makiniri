// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! What the model last asked of each shown window, to judge a frame the
//! platform reads back (plan P1.4, F18). An app that lays itself out
//! first takes a new frame late (P0.7), so a frame read back at the size
//! the window had before the write is not yet the person's choice: it is
//! waited on for [`SETTLE_NS`] from when it is first read back so, then
//! taken as theirs (an app that will not take the size). Any other size
//! is theirs at once: a drag, or an app's own limit.
//!
//! The data: the clock, in nanoseconds from `tick` (sent with frames
//! read back), and per shown window the frame planned, the size it had
//! before that plan until it is seen taken, when it was first read back
//! at that old size, and whether it was put back once. Updated after
//! every command from the frames the reply carries.

use crate::{Rect, WindowId};
use std::collections::HashMap;
use std::hash::{BuildHasherDefault, Hasher};

/// Window ids are the platform's own counters, not an attacker's keys,
/// and a reply that reorders many windows looks each one up: a multiply
/// hashes them, where the standard hasher costs most of such a command.
#[derive(Default)]
struct IdHasher(u64);

impl Hasher for IdHasher {
    fn finish(&self) -> u64 {
        self.0
    }

    fn write(&mut self, bytes: &[u8]) {
        for &byte in bytes {
            self.write_u64(u64::from(byte));
        }
    }

    fn write_u32(&mut self, id: u32) {
        self.write_u64(u64::from(id));
    }

    fn write_u64(&mut self, n: u64) {
        self.0 = (self.0.rotate_left(5) ^ n).wrapping_mul(0x9E37_79B9_7F4A_7C15);
    }
}

type Ids<V> = HashMap<u32, V, BuildHasherDefault<IdHasher>>;

/// How long a window may keep its old size after a new one is planned
/// before that size counts as its own.
pub const SETTLE_NS: u64 = 1_000_000_000;

/// How far a frame read back may be from the one planned and still be it.
const NEAR: f64 = 2.0;

#[derive(Clone, Copy, Debug)]
struct Planned {
    rect: Rect,
    /// The width and height it had before `rect` was planned, until seen
    /// to take it; [`NONE`] when there is none (NaN matches no size).
    before: [f64; 2],
    /// When it was first read back at the size `before`; [`NOT_WAITING`]
    /// when it is not waited on.
    waiting: u64,
    snapped: bool,
    /// Until when (the platform's clock) a size read back is put right,
    /// not taken: after a swap by macOS's own tiling, whose animation
    /// moves the windows to its sizes for a moment.
    keep_until: u64,
    /// The reply that planned `rect`: a frame read back under an earlier
    /// one answers a plan that is gone (plan P1.4, F18).
    revision: u64,
}

/// A reply's shown windows being taken (see [`Watch::sync`]).
pub(crate) struct Plan<'a> {
    ids: &'a [u32],
    plans: &'a mut [Planned],
    shown: &'a mut Vec<(u32, Rect)>,
    same: usize,
    /// The revision a change in this reply makes.
    revision: u64,
    changed: bool,
}

impl Plan<'_> {
    /// Window `id` is asked to be at `rect`.
    #[inline]
    pub(crate) fn plan(&mut self, id: WindowId, rect: Rect) {
        if self.shown.is_empty() && self.ids.get(self.same) == Some(&id.0) {
            self.changed |= replan(&mut self.plans[self.same], rect, self.revision);
            self.same += 1;
        } else {
            self.shown.push((id.0, rect));
        }
    }
}

/// No size before: NaN, which no size read back is near.
const NONE: [f64; 2] = [f64::NAN; 2];

/// Not waited on.
const NOT_WAITING: u64 = u64::MAX;

impl Planned {
    /// A window not shown in the last reply, planned by reply
    /// `revision`: nothing before.
    fn new(rect: Rect, revision: u64) -> Self {
        Self {
            rect,
            before: NONE,
            waiting: NOT_WAITING,
            snapped: false,
            keep_until: 0,
            revision,
        }
    }
}

/// What a frame read back means.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) enum Verdict {
    /// It is the frame planned, or one already put back once: nothing.
    Fine,
    /// Not taken yet: wait.
    Wait,
    /// The person's width, or one the app keeps: the column takes it.
    Width(f64),
    /// A stacked window's height the person or app chose.
    Height(f64),
    /// Moved onto another column's place (macOS's own tiling, a drag):
    /// its column goes there.
    Onto(WindowId),
    /// Moved off its place: put it back, once per plan.
    Snap,
}

/// How many windows out of place one reply may put right where they
/// are (a swap, a close, an open) before the rest are rebuilt by id: a
/// reply that shows other windows (another workspace) stays linear.
const EDITS: usize = 8;

/// The last reply's shown windows, in its order, with what each was
/// asked to be. A reply is taken where each window stands: most show
/// the same windows in the same order, and the rest move a window or
/// two, so nothing is hashed or copied whole.
#[derive(Debug, Default)]
pub(crate) struct Watch {
    now: u64,
    ids: Vec<u32>,
    plans: Vec<Planned>,
    /// The reply's shown windows and frames, gathered as it is written.
    shown: Vec<(u32, Rect)>,
    /// Where each window stands, for a reply rebuilt by id.
    index: Ids<usize>,
    /// The last reply's revision.
    revision: u64,
}

impl Watch {
    /// The platform's clock, in nanoseconds; it never goes back.
    pub(crate) fn tick(&mut self, now: u64) {
        self.now = self.now.max(now);
    }

    /// Forget every plan, as on a display change: the next reply plans
    /// every window it shows again, at a new revision, so a frame read
    /// back before it is stamped older than its window's plan.
    pub(crate) fn renew(&mut self) {
        self.ids.clear();
        self.plans.clear();
    }

    /// Take a reply's shown windows as what each is asked to be: `each`
    /// gives every shown window and frame, in order, to [`Plan::plan`].
    /// Those where they stood in the last reply are updated there as
    /// they come; from the first that is not, the rest are gathered and
    /// put in place after. Those the reply did not show are forgotten.
    pub(crate) fn sync(&mut self, each: impl FnOnce(&mut Plan<'_>)) {
        let next = self.revision + 1;
        self.shown.clear();
        let mut plan = Plan {
            ids: &self.ids,
            plans: &mut self.plans,
            shown: &mut self.shown,
            same: 0,
            revision: next,
            changed: false,
        };
        each(&mut plan);
        let (same, mut changed) = (plan.same, plan.changed);
        let shown = std::mem::take(&mut self.shown);
        let mut edits = 0;
        for (n, &(id, rect)) in shown.iter().enumerate() {
            let at = same + n;
            if self.ids.get(at) != Some(&id) {
                edits += 1;
                if edits > EDITS {
                    self.rebuild(at, &shown[n..]);
                    break;
                }
                self.stand(at, &shown[n..]);
            }
            changed |= replan(&mut self.plans[at], rect, next);
        }
        let len = same + shown.len();
        if changed || !shown.is_empty() || len != self.ids.len() {
            self.revision = next;
        }
        self.ids.truncate(len);
        self.plans.truncate(len);
        self.shown = shown;
    }

    /// Put the first of `rest`, the reply's windows from `at` on, at
    /// `at`, where another stands: the one there is gone (the reply does
    /// not show it later), or the first of `rest` comes from later (a swap
    /// or a move), or it is new.
    fn stand(&mut self, at: usize, rest: &[(u32, Rect)]) {
        let (id, frame) = rest[0];
        let there = self.ids.get(at).copied();
        if self.ids.get(at + 1) == Some(&id) && !rest.iter().any(|s| Some(s.0) == there) {
            self.ids.remove(at);
            self.plans.remove(at);
        } else if let Some(off) = self.ids[at..].iter().position(|&i| i == id) {
            self.ids[at..=at + off].rotate_right(1);
            self.plans[at..=at + off].rotate_right(1);
        } else {
            self.ids.insert(at, id);
            self.plans.insert(at, Planned::new(frame, self.revision + 1));
        }
    }

    /// Take `rest`, the reply's windows from `at` on, by id.
    fn rebuild(&mut self, at: usize, rest: &[(u32, Rect)]) {
        self.index.clear();
        self.index
            .extend(self.ids.iter().enumerate().skip(at).map(|(n, &i)| (i, n)));
        let mut plans: Vec<Planned> = rest
            .iter()
            .map(|&(id, rect)| {
                let mut plan = self
                    .index
                    .get(&id)
                    .map_or_else(|| Planned::new(rect, self.revision + 1), |&n| self.plans[n]);
                replan(&mut plan, rect, self.revision + 1);
                plan
            })
            .collect();
        self.ids.truncate(at);
        self.ids.extend(rest.iter().map(|s| s.0));
        self.plans.truncate(at);
        self.plans.append(&mut plans);
    }

    /// The plan's revision: a reply that changes any window's frame, or
    /// which windows are shown, has the next; one that changes nothing
    /// keeps it.
    pub(crate) fn revision(&self) -> u64 {
        self.revision
    }

    /// Judge `frame`, read back from window `id` after the platform
    /// wrote reply `stamp`'s frames (the newest, when none is given). A
    /// frame read back before this window's plan was made answers a plan
    /// that is gone: it is not judged at all.
    pub(crate) fn seen(&mut self, id: WindowId, frame: Rect, stamp: Option<u64>) -> Verdict {
        let Some(at) = self.ids.iter().position(|&i| i == id.0) else {
            return Verdict::Fine;
        };
        let p = self.plans[at];
        if stamp.is_some_and(|stamp| stamp < p.revision) {
            return Verdict::Fine;
        }
        let unchanged = (frame.w - p.before[0]).abs() <= NEAR && (frame.h - p.before[1]).abs() <= NEAR;
        let since = if p.waiting == NOT_WAITING { self.now } else { p.waiting };
        let verdict = if near(frame, p.rect) {
            Verdict::Fine
        } else if unchanged && self.now < since.saturating_add(SETTLE_NS) {
            Verdict::Wait
        } else if let Some(other) = self.under(id, frame, p.rect) {
            Verdict::Onto(other)
        } else if self.now < p.keep_until {
            Verdict::Snap
        } else if (frame.w - p.rect.w).abs() > NEAR {
            Verdict::Width(frame.w)
        } else if (frame.h - p.rect.h).abs() > NEAR && self.stacked(id, p.rect) {
            Verdict::Height(frame.h)
        } else if p.snapped {
            Verdict::Fine
        } else {
            Verdict::Snap
        };
        let p = &mut self.plans[at];
        if verdict == Verdict::Wait {
            p.waiting = since;
        } else {
            p.before = NONE;
            p.snapped |= verdict == Verdict::Snap;
        }
        verdict
    }

    /// Put window `id` back to its plan, size and all, whenever read back
    /// otherwise, for [`SETTLE_NS`] from now.
    pub(crate) fn keep(&mut self, id: WindowId) {
        let until = self.now.saturating_add(SETTLE_NS);
        for (_, plan) in self.ids.iter().zip(&mut self.plans).filter(|(i, _)| **i == id.0) {
            plan.keep_until = until;
        }
    }

    /// The shown window of another column whose place holds the centre
    /// of `frame`, window `id`'s frame read back (its place `own`).
    fn under(&self, id: WindowId, frame: Rect, own: Rect) -> Option<WindowId> {
        let (x, y) = (frame.x + frame.w / 2.0, frame.y + frame.h / 2.0);
        self.ids
            .iter()
            .zip(&self.plans)
            .find(|&(&other, p)| {
                let r = p.rect;
                other != id.0
                    && (r.x - own.x).abs() >= NEAR
                    && (r.x..r.x + r.w).contains(&x)
                    && (r.y..r.y + r.h).contains(&y)
            })
            .map(|(&other, _)| WindowId(other))
    }

    /// Whether another shown window shares `rect`'s column.
    fn stacked(&self, id: WindowId, rect: Rect) -> bool {
        self.ids
            .iter()
            .zip(&self.plans)
            .any(|(&other, p)| other != id.0 && (p.rect.x - rect.x).abs() < NEAR)
    }
}

/// A window asked to move to `rect`: what it had before is kept until
/// it is seen to take the new frame.
fn replan(p: &mut Planned, rect: Rect, revision: u64) -> bool {
    let changed = p.rect != rect;
    if changed {
        p.revision = revision;
        if p.before[0].is_nan() {
            p.before = [p.rect.w, p.rect.h];
        }
        p.rect = rect;
        p.waiting = NOT_WAITING;
        p.snapped = false;
    }
    changed
}

fn near(a: Rect, b: Rect) -> bool {
    (a.x - b.x).abs() <= NEAR && (a.y - b.y).abs() <= NEAR && same_size(a, b)
}

fn same_size(a: Rect, b: Rect) -> bool {
    (a.w - b.w).abs() <= NEAR && (a.h - b.h).abs() <= NEAR
}

#[cfg(test)]
#[path = "observe_tests.rs"]
mod tests;
