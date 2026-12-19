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
/// and every command looks each shown one up: a multiply hashes them,
/// where the standard hasher costs most of the command (the engine bench).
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
    /// The frame it had before `rect` was planned, until seen to take it.
    before: Option<Rect>,
    /// When it was first read back at the size `before`.
    waiting: Option<u64>,
    snapped: bool,
    /// Last command that showed it, to forget windows no longer shown.
    mark: u64,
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
    /// Moved off its place: put it back, once per plan.
    Snap,
}

#[derive(Debug, Default)]
pub(crate) struct Watch {
    now: u64,
    marks: u64,
    planned: Ids<Planned>,
}

impl Watch {
    /// The platform's clock moved on; it never goes back.
    pub(crate) fn tick(&mut self, now: u64) {
        self.now = self.now.max(now);
    }

    /// A command is answered: the frames it carries come next.
    pub(crate) fn begin(&mut self) {
        self.marks += 1;
    }

    /// Note one frame a reply carries: a changed one is a new plan.
    pub(crate) fn plan(&mut self, id: WindowId, rect: Rect) {
        let mark = self.marks;
        if let Some(p) = self.planned.get_mut(&id.0) {
            if p.rect != rect {
                *p = Planned {
                    rect,
                    before: p.before.or(Some(p.rect)),
                    waiting: None,
                    snapped: false,
                    mark,
                };
            }
            p.mark = mark;
        } else {
            self.planned.insert(
                id.0,
                Planned {
                    rect,
                    before: None,
                    waiting: None,
                    snapped: false,
                    mark,
                },
            );
        }
    }

    /// Forget the windows the reply did not show.
    pub(crate) fn end(&mut self) {
        let mark = self.marks;
        self.planned.retain(|_, p| p.mark == mark);
    }

    /// What `frame`, read back from window `id`, means. Anything but
    /// waiting settles the plan: the size before it is forgotten.
    pub(crate) fn seen(&mut self, id: WindowId, frame: Rect) -> Verdict {
        let Some(p) = self.planned.get(&id.0).copied() else {
            return Verdict::Fine;
        };
        let unchanged = matches!(p.before, Some(before) if same_size(frame, before));
        let since = p.waiting.unwrap_or(self.now);
        let verdict = if near(frame, p.rect) {
            Verdict::Fine
        } else if unchanged && self.now < since.saturating_add(SETTLE_NS) {
            Verdict::Wait
        } else if (frame.w - p.rect.w).abs() > NEAR {
            Verdict::Width(frame.w)
        } else if (frame.h - p.rect.h).abs() > NEAR && self.stacked(id, p.rect) {
            Verdict::Height(frame.h)
        } else if p.snapped {
            Verdict::Fine
        } else {
            Verdict::Snap
        };
        self.planned.entry(id.0).and_modify(|p| {
            if verdict == Verdict::Wait {
                p.waiting = Some(since);
            } else {
                p.before = None;
                p.snapped |= verdict == Verdict::Snap;
            }
        });
        verdict
    }

    /// Whether another shown window shares `rect`'s column.
    fn stacked(&self, id: WindowId, rect: Rect) -> bool {
        self.planned
            .iter()
            .any(|(other, p)| *other != id.0 && (p.rect.x - rect.x).abs() < NEAR)
    }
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
