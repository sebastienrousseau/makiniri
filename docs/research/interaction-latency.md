<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Interaction latency (plan P0.2, fixture stage)

What this measures: the time from asking for a move or resize to the app
itself reporting the new frame, on one monotonic clock
(`DispatchTime.uptimeNanoseconds`). The app's report comes over the
fixture's own socket (`frame`), so a write that Accessibility accepted
but the app has not applied is not counted as done. Refusals and
timeouts are counted apart and never enter the latency figures.

Source: `app/Tests/MakiniriPlatformTests/LatencyTests.swift`, run by
`make check` on every change; the statistics are
`app/Sources/Tiling/Latency.swift` (nearest rank, in integers: p99 of 200
samples is sample 198, F28).

## Setup

- MacBook Neo (`Mac17,5`), Apple A18 Pro, macOS 27.3 (26C62), the
  Accessibility grant of the terminal that ran the tests.
- Instrumented debug build (coverage on), as the gate runs it.
- Fixture D, one window, responsive. Targets alternate between two
  places and two sizes, so the window ends where it started. Modes run
  in 5 blocks of 80, their order shuffled by a fixed seed.
- `tile`: fixtures A and D tiled by the Tiler with no glide; the command
  is `toggle-full-width`, timed from the call to the focused app
  reporting the frame the layout gave it.

## Results, 2026-12-18

| Mode | Attempts | Success | Refused | Timeout | p50 | p95 | p99 | Worst |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| move | 400 | 400 | 0 | 0 | 84 µs | 107 µs | 163 µs | 1.8 ms |
| resize | 400 | 400 | 0 | 0 | 312 µs | 410 µs | 1.0 ms | 3.0 ms |
| move, then resize | 400 | 400 | 0 | 0 | 369 µs | 684 µs | 2.2 ms | 4.7 ms |
| resize, then move | 400 | 400 | 0 | 0 | 356 µs | 867 µs | 1.8 ms | 2.4 ms |
| refusing app (`reject on`) | 20 | 0 | 20 | 0 | - | - | - | - |
| tile (whole action) | 200 | 200 | 0 | 0 | 440 µs | 1.3 ms | 5.0 ms | 30.0 ms |

A first run the same evening gave the same shape (move p95 98 µs,
move-then-resize p95 552 µs). The gate holds every mode's p95 at or
under 10 ms: a 15 ms blocking move made the three modes that move and
the whole action fail it, and left resize alone passing.

## What this does not measure yet

- Real apps: the 20-app pilot, the app kinds (browser, Electron, Java,
  custom toolkits) and 4 or 12 windows at once. Tests move fixture
  windows only (AGENTS.md rule 1); real apps need the owner's session.
- Pixels: first changed pixel and first correct content need capture
  and a camera marker (P0.2 calibration); this stops at the app's own
  report of its frame.
- Background, loaded and freshly launched apps, and the release build.
- 120 Hz and more than one display (D15).
- Two consecutive candidates: these are one machine's runs, not yet a
  signed candidate's.
