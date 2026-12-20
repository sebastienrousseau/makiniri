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

## Real apps, release build, 2026-12-20

MacBook Neo (`Mac17,5`), macOS 27.3 (26C62), kitty and System Settings
on one display, animations on unless said. Each run tiles with the
release build from the terminal (`--tile --latency`) and drives 20
rounds of six focus moves, a column swap there and back, and a width
change there and back through `Makiniri msg`, 0.35 s apart (0.5 s after
a width change); every window goes back at the end. Run by Claude on
the owner's instruction; the scripts and logs were kept outside the
repository. Times are the Accessibility call, from the request to the
app's answer.

| Build | Windows | App | Whole frames: n, p50, p95, worst | Moves alone: n, p50, p95, worst |
| --- | --- | --- | --- | --- |
| `8ff1b37` (before) | 2 kitty | kitty | 164, 1.8 to 2.3 ms, 11.6 to 12.8 ms, 19 to 42 ms | not timed |
| `a35ddf3` | 2 kitty | kitty | 164, 1.5 to 2.1 ms, 11.8 to 13.0 ms, 18 to 33 ms | none sent |
| size fix, glide on the main thread | 2 kitty | kitty | 44, 8.5 to 9.5 ms, 13.7 to 16.1 ms, 18 to 29 ms | 280, 0.5 ms, 3.0 to 3.8 ms, 6 to 8 ms |
| `8ff1b37` (before) | 2 kitty, System Settings | kitty | 317 to 319, 0.9 to 1.0 ms, 19.4 to 19.6 ms, 28 to 36 ms | not timed |
| `8ff1b37` (before) | 2 kitty, System Settings | System Settings | 185 to 186, 1.3 ms, 51.6 to 52.5 ms, 64 to 103 ms | not timed |
| this change | 2 kitty, System Settings | kitty | 44, 9.7 ms, 22.9 to 30.8 ms, 26 to 34 ms | 861 to 875, 0.4 ms, 4.6 to 6.2 ms, 30 to 40 ms |
| this change | 2 kitty, System Settings | System Settings | 25, 0.8 to 0.9 ms, 6.0 to 7.2 ms, 8 to 10 ms | 426 to 432, 2.1 to 2.2 ms, 14.0 to 31.9 ms, 96 to 105 ms |
| size fix, animations off | 2 kitty, System Settings | System Settings | 27, 0.8 ms, 8.0 ms, 8.5 ms | 100, 2.3 ms, 3.9 ms, 10.4 ms |

Each row is two passes, given as a range, except the last (one pass).

What it shows:

- `a35ddf3` changed nothing with animations on: a glide still sent a
  move and a resize at its first write. Of the old build's 164 kitty
  writes, 120 were resizes to the size the window already had.
- The 44 whole frames left on kitty are the width changes, real
  resizes that kitty answers by reflowing its grid (p50 9.7 ms). That
  cost is the app's.
- A move alone is cheap until it comes every refresh: System Settings
  takes 3.9 ms at p95 for one move at a time and 14 to 32 ms when
  glided. An app that redraws for each move falls behind.
- Where the time is spent changed. `sample` on Makiniri's main thread
  over 45 s of the same glides: the old build blocked in
  `AXUIElementSetAttributeValue` for 815 of 29,562 samples (2.8%), this
  build for 0. A slow app no longer holds up the keys or other apps'
  windows; it gets the newest point once free.

Still over the 10 ms p95 budget: System Settings' moves while glided
and kitty's real resizes, both the apps' own time, now off the main
thread. Whether a person sees the glide stutter in those apps is
unmeasured (pixels, below).

## What this does not measure yet

- Real apps beyond kitty and System Settings: the 20-app pilot, the app
  kinds (browser, Electron, Java, custom toolkits) and 4 or 12 windows
  at once. Tests move fixture windows only (AGENTS.md rule 1); real
  apps need the owner's session.
- Pixels: first changed pixel and first correct content need capture
  and a camera marker (P0.2 calibration); this stops at the app's own
  report of its frame.
- Background, loaded and freshly launched apps.
- 120 Hz and more than one display (D15).
- Two consecutive candidates: these are one machine's runs, not yet a
  signed candidate's.
