// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip model's line protocol, one command per line, as `makiniri-strip`
//! speaks it to the strip preview. A stopgap until the C ABI (plan D8,
//! P1.4): it keeps the model in Rust without deciding the bridge early.
//!
//! Commands: `viewport X Y W H GAP`, `open ID`, `close ID`, `focus ID`, `focus-left`,
//! `focus-right`, `move-left`, `move-right`, `cycle-width`, `toggle-full-width`,
//! `width ID POINTS` (a column's width in points), `share S` (the focused
//! column's share of the viewport, 0.05 to 1; `share S ID`, window ID's
//! column, for an app's width rule), `focus-up`, `focus-down`
//! (within the focused column), `height ID POINTS` (a stacked window's
//! row height), `consume-or-expel-left` and
//! `consume-or-expel-right` (stack a window into the next column, or take
//! it out into its own), and niri's `center-column`, `focus-first`,
//! `focus-last`, `move-first`, `move-last`, `width-by S` (add S, from
//! -1 to 1, to the focused column's share) and `toggle-tabbed` (the
//! focused column shows only its active window; the others are hidden),
//! `cycle-height` (the focused window's next preset height: a third, a
//! half, two thirds) and `reset-heights` (equal rows again).
//! Displays and workspaces: `display X Y W H GAP` adds a display right of
//! the viewport's (the viewport is display 0), `open ID D` opens a window
//! on display D (`open ID D SHARE` at SHARE of the viewport, 0.05 to 1,
//! for an app's width rule), `focus ID` also shows its workspace and display,
//! `workspace-up`, `workspace-down`, `move-to-workspace-up`,
//! `move-to-workspace-down`, `focus-display-left`, `focus-display-right`,
//! `move-to-display-left` and `move-to-display-right`, `workspace N` and
//! `move-to-workspace N` (counted from 1, as niri does); `focus-left` and
//! `focus-right` past a strip's end go on to the display beside.
//! Recovery (plan P1.14): `bring ID` moves a window to the focused
//! display's shown workspace and focuses it; `undo` takes back the last
//! command that changed the layout's shape (a move, a width, a stack, a
//! workspace or display move, a bring), up to [`MAX_UNDO`] of them,
//! keeping the windows there are now. Focus and view changes are not
//! undone, and `viewport` and `display` start the history again.
//! macOS Desktops: `away ID` sets a window on another Desktop aside,
//! with its column and that column's place, and `back ID` puts it back
//! there; a window aside has no line in the reply. Both start the
//! history again, so `undo` never brings back a window that is away.
//! Frames read back (plan P1.4): `tick NS` sets the platform's clock, in
//! nanoseconds, before `seen ID X Y W H [R]` lines, each a window's frame
//! read back after the platform wrote revision R's frames (a frame read
//! back under a revision older than the window's plan answers a plan
//! that is gone, and is not judged; a revision not yet given is refused),
//! that is not the one written. The model judges it (see `observe`): a size not
//! yet taken waits, a width (or a stacked window's height) the person or
//! app chose is kept, as `width` and `height` would, and any other stray
//! gets a `snap ID` line before `end`: put it back, once.
//! After each, the reply is one `frame ID X Y W H` line per window shown,
//! one `hidden ID D` line per window on a workspace not shown, in a
//! tabbed column out of sight, or in a column more than a screen beyond
//! either edge of its display (parked, P0.6; D its display), named only
//! when it was not hidden on that display in the reply before, as a
//! parked window stays parked until a frame brings it back, one `tabs ID COUNT INDEX`
//! line per tabbed column shown with more than one window (ID the window
//! showing, INDEX its place from 0), `column INDEX COUNT` for the
//! focused display's strip when it has a column (the focused column's
//! place from 0 and how many there are, as the strip is no longer all
//! framed), then `revision R` (the plan's
//! revision, which rises only when a frame or the windows shown change),
//! then `focus ID` (or `focus -`), then `end`; or after `overview`, which changes nothing, one `place D W C
//! ID` line per window on every workspace (display, workspace, column,
//! each from 0) before `end`; or
//! `error MESSAGE` then `end`.
//! Input comes from another process, so nothing it sends may panic the
//! model or make it report a frame that is not finite (fuzzed: P0.1).

use crate::actions;
use crate::layout::Outline;
use crate::observe::{Verdict, Watch};
use crate::parked::Parked;
use crate::strip::MAX_POINTS;
use crate::text::{Tail, Text};
use crate::{Layout, Rect, Strip, Width, WindowId};
use std::collections::VecDeque;

/// The most windows one strip holds; `open` past it is refused, so a
/// runaway client cannot grow the model without bound.
pub const MAX_WINDOWS: usize = 4096;

/// How many layout changes `undo` can take back.
pub const MAX_UNDO: usize = 32;

/// One client's state: the layout, once a viewport has been sent; the
/// shapes `undo` can go back to, oldest first; and spare buffers, so a
/// full history takes no allocation per command.
#[derive(Debug, Default)]
pub struct Session {
    layout: Option<Layout>,
    history: VecDeque<Outline>,
    spare: Vec<Outline>,
    reply: Text,
    /// What each shown window was last asked to be (plan P1.4).
    watch: Watch,
    /// Windows `seen` found off their place, for `snap` lines.
    snaps: Vec<WindowId>,
    /// The last frame line's end, kept from reply to reply: it is keyed
    /// on the frame's own numbers, and kept it allocates nothing.
    tail: Tail,
    /// The hidden windows the last reply named (P0.6).
    parked: Parked,
}

impl Session {
    /// Apply one command line and return the full reply, ending in `end`.
    /// The reply lives in a buffer the session reuses, so a command
    /// allocates nothing once the buffer has grown to the strip's size.
    pub fn handle(&mut self, line: &str) -> &str {
        self.respond(line);
        self.reply.as_str()
    }

    /// [`Session::handle`]'s reply as the bytes written to the client,
    /// without checking them as text again: every byte is ASCII or came
    /// from a `&str`. `makiniri-strip` serves with this.
    pub fn respond(&mut self, line: &str) -> &[u8] {
        let mut reply = std::mem::take(&mut self.reply);
        reply.clear();
        let overview = line.split_whitespace().next() == Some("overview");
        match self.apply(line) {
            Ok(()) => {
                if let Some(layout) = &self.layout {
                    render(layout, &mut reply, &mut self.tail, &mut self.watch, &mut self.parked);
                    if overview {
                        render_places(layout, &mut reply);
                    }
                }
                for id in self.snaps.drain(..) {
                    reply.push(b"snap ");
                    reply.whole(u64::from(id.0));
                    reply.put(b'\n');
                }
            }
            Err(message) => {
                reply.push(b"error ");
                reply.push(message.as_bytes());
                reply.put(b'\n');
            }
        }
        reply.push(b"end\n");
        self.reply = reply;
        self.reply.bytes()
    }

    /// The layout, once a viewport has been sent.
    #[must_use]
    pub fn layout(&self) -> Option<&Layout> {
        self.layout.as_ref()
    }

    fn apply(&mut self, line: &str) -> Result<(), String> {
        let mut words = line.split_whitespace();
        let command = words.next().unwrap_or_default();
        let args: Vec<&str> = words.collect();
        if command == "viewport" {
            self.spare.extend(self.history.drain(..));
            self.layout = Some(Layout::new(viewport(&args)?));
            self.parked.forget();
            return Ok(());
        }
        if command == "tick" {
            // The clock needs no layout: the platform may send it first.
            let now = args
                .first()
                .and_then(|n| n.parse().ok())
                .ok_or("tick takes nanoseconds")?;
            self.watch.tick(now);
            return Ok(());
        }
        let layout = self.layout.as_mut().ok_or("send viewport first")?;
        let action = actions::find(command).ok_or_else(|| format!("unknown command `{command}`"))?;
        let Some(run) = action.run else {
            if command == "undo" {
                undo(layout, &mut self.history, &mut self.spare);
                return Ok(());
            }
            return self.seen(&args);
        };
        if !action.undoable {
            run.call(layout, &args)?;
            if matches!(command, "display" | "away" | "back") {
                self.spare.extend(self.history.drain(..));
            }
            return Ok(());
        }
        let mut before = self.spare.pop().unwrap_or_default();
        layout.outline_into(&mut before);
        if let Err(message) = run.call(layout, &args) {
            self.spare.push(before);
            return Err(message);
        }
        remember(&mut self.history, &mut self.spare, before);
        Ok(())
    }

    /// `seen ID X Y W H`, a frame read back from a window, judged (see
    /// `observe`). The session's other commands are `viewport`, `undo`
    /// and `tick NS`, the platform's clock in nanoseconds.
    fn seen(&mut self, args: &[&str]) -> Result<(), String> {
        let window = id(args)?;
        let frame = observed(&args[1..])?;
        let newest = self.watch.revision();
        let stamp = args
            .get(5)
            .map(|r| r.parse::<u64>().ok().filter(|r| *r <= newest).ok_or("no such revision"))
            .transpose()?;
        match self.watch.seen(window, frame, stamp) {
            Verdict::Width(w) => self.apply(&format!("width {} {w}", window.0)),
            Verdict::Height(h) => self.apply(&format!("height {} {h}", window.0)),
            Verdict::Snap => {
                self.snaps.push(window);
                Ok(())
            }
            Verdict::Fine | Verdict::Wait => Ok(()),
        }
    }
}

/// Go back to the newest shape that differs from now; a command that
/// changed nothing (a move at the strip's end) left one equal to the next.
fn undo(layout: &mut Layout, history: &mut VecDeque<Outline>, spare: &mut Vec<Outline>) {
    let mut now = spare.pop().unwrap_or_default();
    layout.outline_into(&mut now);
    while let Some(earlier) = history.pop_back() {
        let differs = earlier != now;
        if differs {
            layout.restore(Layout::from_outline(&earlier));
        }
        spare.push(earlier);
        if differs {
            break;
        }
    }
    spare.push(now);
}

/// Keep `before` as the newest shape `undo` returns to, the oldest going
/// to the spare buffers once there are [`MAX_UNDO`].
fn remember(history: &mut VecDeque<Outline>, spare: &mut Vec<Outline>, before: Outline) {
    if history.len() == MAX_UNDO {
        spare.extend(history.pop_front());
    }
    history.push_back(before);
}

/// `open ID [D [SHARE]]`: open a window on display D, and a window not
/// held before at SHARE of the viewport, as an app's width rule asks
/// (niri's `default-column-width`); a bad share opens nothing.
pub(crate) fn open(layout: &mut Layout, args: &[&str]) -> Result<(), String> {
    if layout.windows() >= MAX_WINDOWS {
        return Err(format!("at most {MAX_WINDOWS} windows"));
    }
    let window = id(args)?;
    let on = display(args.get(1))?;
    let share = args.get(2).map(|a| number(Some(a), 0.05, 1.0)).transpose()?;
    let held = layout.ids().any(|w| w == window) || layout.is_aside(window);
    layout.open(window, on)?;
    if let (false, Some(share), Some(strip)) = (held, share, layout.strip_of(window)) {
        strip.set_width(window, Width::Proportion(share));
    }
    Ok(())
}

/// The display a window opens on: 0 when none is named.
fn display(arg: Option<&&str>) -> Result<usize, String> {
    arg.map_or(Ok(0), |a| {
        a.parse::<usize>().map_err(|_| "needs a display number".to_owned())
    })
}

/// A workspace number, counted from 1 as niri counts them.
pub(crate) fn ordinal(args: &[&str]) -> Result<usize, String> {
    args.first()
        .and_then(|a| a.parse::<usize>().ok())
        .filter(|n| (1..=MAX_WINDOWS).contains(n))
        .ok_or_else(|| format!("needs a number from 1 to {MAX_WINDOWS}"))
}

pub(crate) fn id(args: &[&str]) -> Result<WindowId, String> {
    args.first()
        .and_then(|a| a.parse::<u32>().ok())
        .map(WindowId)
        .ok_or_else(|| "needs a numeric ID".to_owned())
}

/// A finite number within `low..=high`.
pub(crate) fn number(arg: Option<&&str>, low: f64, high: f64) -> Result<f64, String> {
    arg.and_then(|a| a.parse::<f64>().ok())
        .filter(|v| (low..=high).contains(v))
        .ok_or_else(|| format!("needs a number from {low} to {high}"))
}

/// `X Y W H` read back from a window: anywhere a display can be, and
/// at least a point wide and high.
fn observed(args: &[&str]) -> Result<Rect, String> {
    let at = |n: usize| number(args.get(n), -MAX_POINTS, MAX_POINTS);
    let size = |n: usize| number(args.get(n), 1.0, MAX_POINTS);
    Ok(Rect {
        x: at(0)?,
        y: at(1)?,
        w: size(2)?,
        h: size(3)?,
    })
}

pub(crate) fn viewport(args: &[&str]) -> Result<Strip, String> {
    let numbers: Vec<f64> = args
        .iter()
        .map(|a| a.parse::<f64>())
        .collect::<Result<_, _>>()
        .map_err(|_| "bad number")?;
    let [x, y, w, h, gap] = numbers[..] else {
        return Err("viewport needs X Y W H GAP".into());
    };
    Strip::checked(Rect { x, y, w, h }, gap)
}

fn render(layout: &Layout, text: &mut Text, tail: &mut Tail, watch: &mut Watch, parked: &mut Parked) {
    parked.begin();
    watch.sync(|plan| {
        layout.each_placed(|display, id, r| match r {
            Some(r) => {
                text.frame(id, r, tail);
                plan.plan(id, r);
            }
            None => hidden(text, parked, id, display),
        });
    });
    for (id, display) in layout.hidden() {
        hidden(text, parked, id, display);
    }
    parked.end();
    for (id, count, index) in layout.tabs() {
        text.push(b"tabs ");
        text.whole(u64::from(id.0));
        for n in [count, index] {
            text.put(b' ');
            text.whole(u64::try_from(n).unwrap_or(u64::MAX));
        }
        text.put(b'\n');
    }
    let strip = layout.current();
    if let Some(at) = strip.focused_column() {
        text.push(b"column ");
        text.whole(u64::try_from(at).unwrap_or(u64::MAX));
        text.put(b' ');
        text.whole(u64::try_from(strip.len()).unwrap_or(u64::MAX));
        text.put(b'\n');
    }
    text.push(b"revision ");
    text.whole(watch.revision());
    text.put(b'\n');
    text.push(b"focus ");
    match layout.focused() {
        Some(id) => text.whole(u64::from(id.0)),
        None => text.put(b'-'),
    }
    text.put(b'\n');
}

/// A `hidden ID D` line, the window parked on display `display`, unless
/// the last reply already said so.
fn hidden(text: &mut Text, parked: &mut Parked, id: WindowId, display: usize) {
    if !parked.name(id.0, display) {
        return;
    }
    text.push(b"hidden ");
    text.whole(u64::from(id.0));
    text.put(b' ');
    text.whole(u64::try_from(display).unwrap_or(u64::MAX));
    text.put(b'\n');
}

/// One `place D W C ID` line per window, for the overview.
fn render_places(layout: &Layout, text: &mut Text) {
    for place in layout.places() {
        text.push(b"place");
        for n in place {
            text.put(b' ');
            text.whole(u64::try_from(n).unwrap_or(u64::MAX));
        }
        text.put(b'\n');
    }
}

/// Run a whole script through a fresh session and check the model's
/// invariants after every line: the fuzz target's body, and what the
/// gate replays every committed seed through.
///
/// # Errors
///
/// The first broken invariant; the input that reached it is the record.
pub fn run_script(input: &[u8]) -> Result<(), String> {
    let mut session = Session::default();
    String::from_utf8_lossy(input).lines().try_for_each(|line| {
        session.handle(line);
        session.layout().map_or(Ok(()), Layout::check)
    })
}

#[cfg(test)]
#[path = "protocol_tests.rs"]
mod tests;
