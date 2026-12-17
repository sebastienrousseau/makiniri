<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Changelog

All notable changes are recorded here, in the form of
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow
`~/Code/AGENTS.md` section 3.

## [0.0.1] - Unreleased (internal)

### Added

- The implementation plan, version 3.
- A signed menu-bar host that observes and can always stop: Observe,
  Stop, Capability Report, Quit. It changes no window.
- A per-app capability model with allowed, denied, unknown and
  unavailable states, and the raw AX error behind each.
- A read-only private API inventory, and a build without private symbols.
- Four fixture apps with a control socket, and a fixture driver that
  moves only their windows.
- A preview of the scrolling strip, brought forward from 0.0.4: the
  layout model in Rust (`makiniri-layout`, driven over a line protocol by
  `makiniri-strip`) and `makiniri-strip-preview`, which arranges the fixture
  apps with Control-Option shortcuts and restores them on quit.
- The repository gate, `cargo xtask ci`, with an observation-only
  check, a dependency baseline and a standards-version check.
- The macOS 27.2.1 capability baseline.
- The capability report names only Apple's apps and Makiniri's own;
  other apps are listed as "(other app)".
- Gates on Rust coverage (every file at 100%), engine speed (p95 at
  most 20 µs at 200 windows, ten times under the plan's budget) and
  fuzzing (seed replay in the gate, ClusterFuzzLite in CI).
- Swift coverage at 100% in the gate, executables included: their logic
  moved into library targets, and window tests launch the fixture apps,
  driver, preview and host from the test process.
- A fixture `stall <ms>` command, the first of the P0.7 controls: the
  app replies, then hangs, so tests see AX calls time out.
- `makiniri-tile`, the alpha tiler (plan D17): the standard windows on the
  main display in the scrolling strip, with the preview's shortcuts.
  New windows open right of the focus, a click moves the focus, and
  quitting, Control-C or an error puts every window back. `--list`
  shows what it would tile without moving anything, `--rescue` brings
  back windows more than half off screen, and `--exclude` leaves an app
  alone.
- `focus ID` in the strip protocol, so the model follows a click.

### Fixed

- The strip preview no longer crashes when `makiniri-strip` cannot start,
  and no longer ends on SIGPIPE when the model exits.
- The coverage gates fail when `llvm-cov report` fails. Before, the
  Rust gate read its empty output as no file below 100% and passed.
