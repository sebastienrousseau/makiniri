// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The engine budget (plan section 10: 0.2 ms p95 for a 200-window mix,
//! also run at 10, 50 and 500), held with over sixteen times headroom.
//! Each sample is one command through the
//! line protocol, reply included, timed on the monotonic clock; the
//! gate builds this in release, as the preview runs it, and keeps the
//! median of five runs.

use makiniri_layout::protocol::Session;
use std::fmt::Write as _;
use std::hint::black_box;
use std::time::{Duration, Instant};

/// The budget the gate holds: 12 µs, under a sixteenth of the plan's
/// 0.2 ms (owner's requirement, 2026-12-18; 20 µs from 2026-12-16).
pub const BUDGET: Duration = Duration::from_micros(12);
/// The window count the budget is held at.
pub const BUDGET_AT: usize = 200;
/// Every size measured.
pub const SIZES: [usize; 4] = [10, 50, 200, 500];

/// The repeating command mix: focus, move, resize, close and reopen.
const MIX: [&str; 7] = [
    "focus-left",
    "cycle-width",
    "move-right",
    "focus-right",
    "move-left",
    "close",
    "open",
];

/// One size's percentiles.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Stats {
    /// Windows in the strip.
    pub windows: usize,
    /// Nearest-rank percentiles.
    pub p50: Duration,
    /// 95th.
    pub p95: Duration,
    /// 99th.
    pub p99: Duration,
}

/// The nearest-rank percentile of sorted samples: rank ceil(p/100 x n).
pub fn nearest_rank(sorted: &[Duration], percent: usize) -> Duration {
    let rank = (percent * sorted.len()).div_ceil(100);
    sorted.get(rank.saturating_sub(1)).copied().unwrap_or_default()
}

/// Time `rounds` commands of the mix on a strip of `windows` windows.
pub fn measure(windows: usize, rounds: usize) -> Stats {
    let mut session = Session::default();
    session.handle("viewport 0 0 1512 945 12");
    for id in 0..windows {
        session.handle(&format!("open {id}"));
    }
    let mut samples: Vec<Duration> = (0..rounds)
        .map(|round| {
            let command = match MIX[round % MIX.len()] {
                verb @ ("close" | "open") => format!("{verb} {}", round % windows.max(1)),
                verb => verb.to_owned(),
            };
            let start = Instant::now();
            black_box(session.respond(black_box(&command)));
            start.elapsed()
        })
        .collect();
    samples.sort_unstable();
    Stats {
        windows,
        p50: nearest_rank(&samples, 50),
        p95: nearest_rank(&samples, 95),
        p99: nearest_rank(&samples, 99),
    }
}

/// Measure `runs` times and keep the run with the median p95, so one
/// run slowed by another process on a shared CI machine neither fails
/// nor flatters the gate.
pub fn steady(windows: usize, rounds: usize, runs: usize) -> Stats {
    let mut all: Vec<Stats> = (0..runs.max(1)).map(|_| measure(windows, rounds)).collect();
    all.sort_unstable_by_key(|s| s.p95);
    all[all.len() / 2]
}

/// A table of every size, then whether the budget held.
///
/// # Errors
///
/// When the p95 at [`BUDGET_AT`] windows is over [`BUDGET`]; the table
/// is in the message.
pub fn verdict(stats: &[Stats]) -> Result<String, String> {
    let mut table = String::from("windows        p50        p95        p99\n");
    for s in stats {
        let _ = writeln!(table, "{:>7} {:>10?} {:>10?} {:>10?}", s.windows, s.p50, s.p95, s.p99);
    }
    match stats.iter().find(|s| s.windows == BUDGET_AT) {
        Some(s) if s.p95 > BUDGET => Err(format!(
            "{table}p95 {:?} at {BUDGET_AT} windows is over {BUDGET:?}",
            s.p95
        )),
        Some(_) => Ok(format!("{table}p95 at {BUDGET_AT} windows within {BUDGET:?}")),
        None => Err(format!("{table}no run at {BUDGET_AT} windows")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn us(n: u64) -> Duration {
        Duration::from_micros(n)
    }

    #[test]
    fn nearest_rank_p99_of_200_is_sample_198() {
        let samples: Vec<Duration> = (1..=200).map(us).collect();
        assert_eq!(nearest_rank(&samples, 99), us(198));
        assert_eq!(nearest_rank(&samples, 50), us(100));
        assert_eq!(nearest_rank(&[], 95), Duration::ZERO);
    }

    #[test]
    fn measuring_runs_every_command_kind() {
        let s = measure(3, MIX.len() * 2);
        assert_eq!(s.windows, 3);
        assert!(s.p50 <= s.p95 && s.p95 <= s.p99);
        assert_eq!(measure(0, 7).windows, 0);
        assert_eq!(steady(3, 7, 3).windows, 3);
        assert_eq!(steady(3, 7, 0).windows, 3);
    }

    #[test]
    fn the_budget_holds_or_names_the_overrun() {
        let at = |p95| Stats {
            windows: BUDGET_AT,
            p50: us(1),
            p95,
            p99: p95,
        };
        assert!(verdict(&[at(us(12))]).unwrap().ends_with("within 12µs"));
        assert!(verdict(&[at(us(13))]).unwrap_err().ends_with("is over 12µs"));
        assert!(verdict(&[]).unwrap_err().ends_with("no run at 200 windows"));
    }
}
