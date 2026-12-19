// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Which hidden windows a reply names (plan P0.6). Makiniri parks a
//! window when a reply first names it hidden, and leaves it parked until
//! a frame brings it back, so a reply names a hidden window only when it
//! was not hidden on that display in the reply before. A long strip then
//! costs a reply the few windows near the screen, not one line each.
//!
//! **Data.** The hidden windows of the last reply, in reply order, as
//! (id, display), and the same for the reply being written; the order is
//! the strip's, so a window is looked for a few places ahead of where the
//! last match was, and a lookup costs a comparison or two. Both lists
//! are kept and swapped, so a reply allocates nothing once they have
//! grown.

/// How far ahead of the last match a window is looked for: enough for a
/// few columns opened, closed or moved between replies. A window not
/// found is named again, which is never wrong, only longer.
const AHEAD: usize = 8;

#[derive(Debug, Default)]
pub(crate) struct Parked {
    last: Vec<(u32, usize)>,
    next: Vec<(u32, usize)>,
    at: usize,
}

impl Parked {
    /// Start a reply.
    pub(crate) fn begin(&mut self) {
        self.next.clear();
        self.at = 0;
    }

    /// Record that window `id` is hidden on `display`; true when the
    /// reply must say so, as it was not hidden there in the last reply.
    pub(crate) fn name(&mut self, id: u32, display: usize) -> bool {
        self.next.push((id, display));
        let end = self.last.len().min(self.at + AHEAD);
        match self.last[self.at.min(end)..end]
            .iter()
            .position(|&p| p == (id, display))
        {
            Some(found) => {
                self.at += found + 1;
                false
            }
            None => true,
        }
    }

    /// End the reply: what it named hidden is what the next compares to.
    pub(crate) fn end(&mut self) {
        std::mem::swap(&mut self.last, &mut self.next);
    }

    /// Forget every window: the next reply names each hidden one again.
    pub(crate) fn forget(&mut self) {
        self.last.clear();
    }
}
