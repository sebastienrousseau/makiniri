// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Random sequences of what a person does across macOS Desktops, driven
//! through the strip protocol as the app drives it: windows open and
//! close, the focus moves, a Desktop is left (each of its windows set
//! aside) and another shown (its windows brought back in any order, then
//! macOS focuses its front window), and the displays change size. After
//! every step: the model's invariants hold, and every window is in
//! exactly one place, none lost and none doubled. A Desktop shown again
//! has every window at the frame it had when it was left, and the same
//! focus, unless one of its windows closed while it was away or a display
//! changed meanwhile. The generator is in-house (xorshift), so a failing
//! seed replays exactly; the failure prints the seed and every line sent.

use std::collections::{BTreeMap, BTreeSet};

use makiniri_layout::protocol::Session;
use makiniri_layout::{Rect, WindowId};

const DESKTOPS: usize = 3;
const SEEDS: u64 = 400;
const STEPS: usize = 160;

/// xorshift64*: small, fast and the same on every machine.
struct Random(u64);

impl Random {
    fn next(&mut self) -> u64 {
        self.0 ^= self.0 >> 12;
        self.0 ^= self.0 << 25;
        self.0 ^= self.0 >> 27;
        self.0.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }

    fn below(&mut self, n: usize) -> usize {
        let n = u64::try_from(n).unwrap_or(u64::MAX);
        usize::try_from(self.next() % n).unwrap_or_default()
    }

    fn pick<T: Copy>(&mut self, from: &[T]) -> Option<T> {
        (!from.is_empty()).then(|| from[self.below(from.len())])
    }
}

/// What the test knows of the world: which Desktop each window lives on,
/// which is shown, and how each Desktop was left.
struct World {
    session: Session,
    random: Random,
    log: Vec<String>,
    next_id: u32,
    home: BTreeMap<u32, usize>,
    shown: usize,
    /// Per Desktop left untouched since: its frames and focus then.
    left: BTreeMap<usize, (BTreeMap<u32, Rect>, Option<u32>)>,
    /// The focus each Desktop had when left, for macOS to restore.
    front: BTreeMap<usize, u32>,
}

impl World {
    fn new(seed: u64) -> Self {
        let mut world = Self {
            session: Session::default(),
            random: Random(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1),
            log: Vec::new(),
            next_id: 1,
            home: BTreeMap::new(),
            shown: 0,
            left: BTreeMap::new(),
            front: BTreeMap::new(),
        };
        world.send("displays 4 0 0 1440 900 12 9 1440 0 1920 1080 12");
        world
    }

    fn send(&mut self, line: &str) {
        self.log.push(line.to_owned());
        self.session.handle(line);
    }

    fn on_shown(&self) -> Vec<u32> {
        self.home
            .iter()
            .filter(|(_, d)| **d == self.shown)
            .map(|(w, _)| *w)
            .collect()
    }

    fn frames(&self) -> BTreeMap<u32, Rect> {
        let mut frames = BTreeMap::new();
        if let Some(layout) = self.session.layout() {
            layout.each_shown(|window, rect| {
                frames.insert(window.0, rect);
            });
        }
        frames
    }

    fn focused(&self) -> Option<u32> {
        self.session
            .layout()
            .and_then(makiniri_layout::Layout::focused)
            .map(|w| w.0)
    }

    fn step(&mut self) {
        match self.random.below(10) {
            0..=2 => self.open(),
            3 => self.close(),
            4 | 5 => self.focus(),
            6..=8 => self.switch(),
            _ => self.resize(),
        }
    }

    fn open(&mut self) {
        let id = self.next_id;
        self.next_id += 1;
        let display = self.random.below(2);
        self.send(&format!("open {id} {display}"));
        self.home.insert(id, self.shown);
    }

    fn close(&mut self) {
        let all: Vec<u32> = self.home.keys().copied().collect();
        let picked = self.random.pick(&all);
        if let Some((id, desktop)) = picked.and_then(|id| self.home.remove(&id).map(|d| (id, d))) {
            self.send(&format!("close {id}"));
            // A Desktop that lost a window while away comes back changed.
            self.left.remove(&desktop);
        }
    }

    fn focus(&mut self) {
        if let Some(id) = self.random.pick(&self.on_shown()) {
            self.send(&format!("focus {id}"));
        }
    }

    /// Leave the shown Desktop for another, as macOS does.
    fn switch(&mut self) {
        let to = (self.shown + 1 + self.random.below(DESKTOPS - 1)) % DESKTOPS;
        let leaving = self.on_shown();
        let frames = self.frames();
        let focus = self.focused();
        let kept = leaving.iter().map(|w| (*w, frames[w])).collect();
        self.left.insert(self.shown, (kept, focus));
        match focus {
            Some(focus) => self.front.insert(self.shown, focus),
            None => self.front.remove(&self.shown),
        };
        let mut away = leaving;
        self.shuffle(&mut away);
        for id in away {
            self.send(&format!("away {id}"));
        }
        self.shown = to;
        let mut back = self.on_shown();
        self.shuffle(&mut back);
        for id in back {
            self.send(&format!("back {id}"));
        }
        if let Some(front) = self.front.get(&to).copied().filter(|w| self.home.contains_key(w)) {
            self.send(&format!("focus {front}"));
        }
    }

    fn resize(&mut self) {
        let (w, h) = [(1440, 900), (1280, 800), (1920, 1080)][self.random.below(3)];
        self.send(&format!("displays 4 0 0 {w} {h} 12 9 {w} 0 1920 1080 12"));
        // Every Desktop's frames may change with a display.
        self.left.clear();
    }

    fn shuffle(&mut self, items: &mut [u32]) {
        for i in (1..items.len()).rev() {
            items.swap(i, self.random.below(i + 1));
        }
    }

    /// Every window once, where it belongs: those of the shown Desktop in
    /// the layout, the others set aside.
    fn check_places(&self) -> Result<(), String> {
        let Some(layout) = self.session.layout() else {
            return Ok(());
        };
        layout.check()?;
        let placed: Vec<u32> = layout.ids().map(|w| w.0).collect();
        let unique: BTreeSet<u32> = placed.iter().copied().collect();
        if unique.len() != placed.len() {
            return Err(format!("a window is in two places: {placed:?}"));
        }
        let shown: BTreeSet<u32> = self.on_shown().into_iter().collect();
        if unique != shown {
            return Err(format!("placed {unique:?}, the shown Desktop has {shown:?}"));
        }
        for (id, _) in self.home.iter().filter(|(_, d)| **d != self.shown) {
            if !layout.is_aside(WindowId(*id)) {
                return Err(format!("window {id} of a Desktop not shown is lost"));
            }
        }
        if layout.windows() != self.home.len() {
            return Err(format!("{} windows held, {} alive", layout.windows(), self.home.len()));
        }
        Ok(())
    }

    /// The Desktop just shown again is as it was left.
    fn check_return(&self) -> Result<(), String> {
        let Some((frames, focus)) = self.left.get(&self.shown) else {
            return Ok(());
        };
        let now = self.frames();
        for (id, then) in frames {
            if now.get(id) != Some(then) {
                return Err(format!("window {id} came back at {:?}, left at {then:?}", now.get(id)));
            }
        }
        // A Desktop left with nothing focused has no focus to restore.
        if focus.is_some() && self.focused() != *focus {
            return Err(format!("focus {:?} on return, {focus:?} when left", self.focused()));
        }
        Ok(())
    }
}

#[test]
fn desktops_come_back_as_left_and_no_window_is_lost() {
    for seed in 1..=SEEDS {
        let mut world = World::new(seed);
        for _ in 0..STEPS {
            let before = world.shown;
            world.step();
            let returned = world.shown != before;
            let checked = world
                .check_places()
                .and_then(|()| if returned { world.check_return() } else { Ok(()) });
            if let Err(why) = checked {
                panic!("seed {seed}: {why}\n--- lines sent ---\n{}", world.log.join("\n"));
            }
        }
    }
}

#[test]
fn the_generator_is_the_same_everywhere() {
    let mut random = Random(1);
    let first: Vec<u64> = (0..3).map(|_| random.next()).collect();
    assert_eq!(
        first,
        [
            5_180_492_295_206_395_165,
            12_380_297_144_915_551_517,
            13_389_498_078_930_870_103
        ]
    );
    assert_eq!(Random(7).pick::<u32>(&[]), None);
}
