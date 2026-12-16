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
- Two fixture apps with a control socket, and a fixture driver that is
  the only code allowed to move a window.
- The repository gate, `cargo xtask ci`, with an observation-only
  check, a dependency baseline and a standards-version check.
- The macOS 27.2.1 capability baseline.
