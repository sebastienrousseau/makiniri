<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Architecture

This describes what exists in 0.0.1. The target design is in
`docs/IMPLEMENTATION-PLAN.md` sections 3 and 7 (the reducer and the
core crates arrive later; D17 brought the alpha tiler into 0.0.1, and
D27 keeps the line protocol to `makiniri-strip` as the bridge, with no
C ABI).

## Processes

- **Makiniri.app** (`app/Sources/MakiniriHost`): a menu-bar agent with no
  Dock icon. Its menu starts and stops tiling, rescues windows and shows
  the capability report. `makiniri-strip` runs beside it in
  `Contents/MacOS`. `Makiniri --report` prints the report and exits,
  moving nothing; `--tile`, `--list` and `--rescue` run tiling from a
  terminal.
- **Fixture apps** (`MakiniriFixtureA` to `MakiniriFixtureD`): ordinary windowed
  apps that hold no user data. Each listens on a Unix socket in the
  user's private temporary folder, mode 0600, for one-line commands:
  `ping`, `pid`, `generation`, `redraw`, `frame`, `quit`, and
  `stall <ms>`, which replies and then blocks the app's main thread as a
  hung app does, so AX calls to it time out (at most 10 s).
- **makiniri-fixture-driver**: a command-line tool that asks a fixture for
  its pid over that socket and moves the fixture's window through AX. It
  cannot address any other app.
- **makiniri-strip** (`crates/makiniri-layout`): the layout model. It reads one
  command per line on stdin (`viewport X Y W H GAP`, `open ID`,
  `close ID`, `focus ID`, `focus-left`, `focus-right`, `move-left`,
  `move-right`, `cycle-width`, `toggle-full-width`) and answers with every window's frame,
  the focus and `end`. It never touches a window (plan D2). Each line
  is read into a typed input first (`input.rs`), then handed to
  `Session::step`, the one place the model's state changes (plan
  P1.4), so a line that cannot be read changes nothing.
  `displays KEY X Y W H GAP ...` gives every display at once, each by
  the system's number for it: a display kept keeps its workspaces, one
  gone lends them to the first display until it returns, and every
  window is planned again at a new revision, so a frame read back from
  before the change is never judged (plan P1.16, F19).
- **Tiling** (`app/Sources/Tiling`), run by Makiniri.app's Start Tiling
  or `Makiniri --tile` (plan D17). Twice
  a second it lists the standard, movable, resizable windows of the
  regular apps (or of `--pid`), tells `makiniri-strip` which opened, closed
  or took focus, and writes the frames it returns. A window already on
  screen glides there: its size is set once, then its position eases
  out over 0.16 s in ten steps; a step slower than 50 ms ends the glide
  at once, so a slow app never holds the strip. Global shortcuts
  (Carbon hot keys, no event tap) send the strip commands, and a global
  scroll monitor (no event tap, nothing consumed) turns a sideways swipe
  with Option-Command held into focus moves. A click-through window of
  Makiniri's own draws the focus ring; the menu-bar icon is redrawn
  from each layout. The key guide (a non-activating, click-through
  panel, and the welcome window) is written from the registered
  chords, so it cannot drift from them. `--list` only reads; `--rescue` moves back windows
  more than half off screen.
- **makiniri-strip-preview**: the same strip over the fixture apps only.

## Data

- `AppCapability`: pid, app name, bundle id, access (allowed, denied,
  unknown, unavailable), window count and the raw `AXError`. Built fresh
  on each survey; nothing is stored. No window title is read.
- `SurfaceState`: the state of each private symbol, found by lookup and
  never called. `compiledOut` in the build without private symbols.
- `FixtureState`: a fixture's name and redraw generation.
- `Tiler`: model ID to window (its `AXUIElement`, matched with
  `CFEqual`, and the frame it had when first seen), plus the last frame
  written to each, while tiling. Nothing is written to
  disk; `--rescue` needs no record.

## Boundaries

- `MakiniriPlatform`, `MakiniriHost` and `Makiniri` contain no call that
  changes another app; they move windows only through `Tiling`.
  `cargo xtask source` refuses one.
- Every AX read sets a 0.25 s messaging timeout on the element it uses.
- `Tiling` writes position and size only to windows it has recorded,
  raises the focused one, and restores every recorded frame when it
  ends. A window is tiled when first seen with its centre on the main
  display, and stays tiled wherever the strip scrolls it.
- Accessibility access is requested only after the person chooses
  Start Tiling or Capability Report.
