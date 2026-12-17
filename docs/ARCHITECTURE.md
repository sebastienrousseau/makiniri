<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Architecture

This describes what exists in 0.0.1. The target design is in
`docs/IMPLEMENTATION-PLAN.md` sections 3 and 7 (the reducer, the C ABI
and the core crates arrive from 0.0.4).

## Processes

- **Makiniri.app** (`app/Sources/MakiHost`): a menu-bar agent with no
  Dock icon. Its menu starts and stops observation and shows the
  capability report. `Makiniri --report` prints the report and exits.
- **Fixture apps** (`MakiFixtureA` to `MakiFixtureD`): ordinary windowed
  apps that hold no user data. Each listens on a Unix socket in the
  user's private temporary folder, mode 0600, for one-line commands:
  `ping`, `pid`, `generation`, `redraw`, `frame`, `quit`, and
  `stall <ms>`, which replies and then blocks the app's main thread as a
  hung app does, so AX calls to it time out (at most 10 s).
- **maki-fixture-driver**: a command-line tool that asks a fixture for
  its pid over that socket and moves the fixture's window through AX. It
  cannot address any other app.

## Data

- `AppCapability`: pid, app name, bundle id, access (allowed, denied,
  unknown, unavailable), window count and the raw `AXError`. Built fresh
  on each survey; nothing is stored. No window title is read.
- `SurfaceState`: the state of each private symbol, found by lookup and
  never called. `compiledOut` in the build without private symbols.
- `FixtureState`: a fixture's name and redraw generation.

## Boundaries

- Reads only: `MakiPlatform`, `MakiHost` and `Makiniri` contain no call that changes
  another app; `cargo xtask source` refuses one.
- Every AX read sets a 0.25 s messaging timeout on the element it uses.
- Accessibility access is requested only after the person chooses
  Observe or Capability Report.
