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

## One app per kind, `make perf`, 2026-12-20

The same Mac and build of macOS. `make perf` (`DEVELOPMENT.md`) tiles
fixture apps A and B with one real app at a time, on one display, and
drives 20 rounds of four focus moves, a column swap there and back, and
a width change there and back through `Makiniri msg`. It runs each app
twice, first with the glide (the default) for the writes and moves, then
with animations off for "shown": from the layout's decision to the
window server showing each moved window at its frame, read with
`CGWindowListCopyWindowInfo` (no permission, no titles) every 20 ms, so
a "shown" time is a bound in 20 ms steps: 20 ms means it was in place by
the first look. Two runs of the release build at `c9eef8c` plus this
change, by Claude on the owner's instruction; each cell gives both runs.
No Qt app was measured (the one installed is the owner's password
manager, left alone) and no Java app is installed.

{table}

What it shows:

- Every app answered: no refusal or timeout in 6,543 writes and moves.
- Moves alone are within the 10 ms target at p95 for kitty, VS Code and
  Finder. Chrome (13 to 18 ms), Safari (13 to 14 ms) and System
  Settings (29 to 30 ms) take longer to answer a move while glided, the
  apps' own time, off Makiniri's main thread.
- Whole frames (the width changes, a real resize) cost the apps most:
  kitty reflows its grid (p95 30 to 33 ms), Chrome relays its page out
  (39 to 47 ms).
- Shown: VS Code and System Settings had every moved window in place
  by the first look (worst 21 ms), Chrome all but once in 40 waits,
  Safari at p95 by the first look in one run and the second in the
  other; kitty's two windows and Finder take two or three looks at p95
  (42 to 59 ms).

Budgets: `.perf-budgets` holds each figure at the larger of the 10 ms
target and half again the worse run's p95. Between the two runs a small
p95 varied by up to four times (Finder's writes, 1.2 and 5.2 ms, 24
timed), so a ceiling closer than that would fail on noise; the target
floor keeps noise under it from failing. The gate names every app over
the target, whatever its budget.

How the probe was checked before it was trusted:

- Looking every 2 ms first gave kitty, Safari, Chrome and System
  Settings a "shown" worst near 505 ms. A debug log of the probe showed
  `CGWindowListCopyWindowInfo` itself taking 500 ms in those waits, and
  a control decided it: kitty, 12 rounds twice, had 13 of 122 waits
  over 400 ms at 2 ms between looks and 0 of 142 at 20 ms. Looking that
  often held the window server up; the probe now looks every 20 ms.
- Before that, the probe's looks ran on an ordinary timer, which macOS
  put off by up to half a second in an app in the background; they now
  use a strict timer.
- A window moved past a display's edge never shows there, as macOS
  keeps part of it on screen: its app's earlier wait now ends when it
  moves, uncounted, rather than running on to a false timeout.

Found on the way: the tiler puts back a window macOS keeps back from a
display's edge (planned at x 1408, held at 1368) with a whole frame, a
resize to the size it already has, once each time the layout plans it
there again; such a write can never land. 17 of 90 kitty writes in one
debug run were these. Plan item 13.

## What this does not measure yet

- Qt and Java apps, the 20-app pilot, and 4 or 12 windows of one app
  at once. Tests move fixture windows only (AGENTS.md rule 1); real
  apps need the owner's session, and `make perf` is run by hand.
- Pixels: first changed pixel and first correct content need capture
  and a camera marker (P0.2 calibration). "Shown" stops at the window
  server's frame, in 20 ms steps: where the window is, not that its
  content has redrawn.
- Background, loaded and freshly launched apps.
- 120 Hz and more than one display (D15).
- Two consecutive candidates: these are one machine's runs, not yet a
  signed candidate's.
