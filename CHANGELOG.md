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
- Four fixture apps with a control socket, and a fixture driver that,
  with the strip preview, is the only code allowed to move a window.
- A preview of the scrolling strip, brought forward from 0.0.4: the
  layout model in Rust (`maki-layout`, driven over a line protocol by
  `maki-strip`) and `maki-strip-preview`, which arranges the fixture
  apps with Control-Option shortcuts and restores them on quit.
- The repository gate, `cargo xtask ci`, with an observation-only
  check, a dependency baseline and a standards-version check.
- The macOS 27.2.1 capability baseline.
- The capability report names only Apple's apps and Makiniri's own;
  other apps are listed as "(other app)".
