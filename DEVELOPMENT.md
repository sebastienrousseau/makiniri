<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Developing Makiniri

## Toolchain

| Tool | Version | Why |
| :--- | :--- | :--- |
| macOS | 27.2.1 or 27.3, Apple silicon | the platform (plan D11) |
| Xcode | 27.3 | Swift 6.4 and the macOS SDK |
| Rust | 1.85 or later (MSRV), developed on 1.100 | the core and the gate |
| SwiftLint | any current | the Swift ceilings |
| reuse, typos | any current | licences and spelling |

## Layout

```text
Cargo.toml, crates/xtask   the gate (cargo xtask ci)
app/Package.swift          the macOS host and fixtures (no dependencies)
  Sources/MakiPlatform     capability model, observer, private inventory
  Sources/Makiniri         the menu-bar host (observation only)
  Sources/FixtureKit       fixture apps' window and control socket
  Sources/MakiFixtureA, B  the two fixture apps
  Sources/MakiFixtureDriver  the only code that moves a window
scripts/                   bundle.sh (sign), baseline.sh (record)
docs/                      plan, architecture, ADRs, research, legal
```

## Every gate

`make check` runs `cargo xtask ci`, the same command CI runs. Narrower:
`make source` (seconds, no build) and `make swift`.

## Running it

```sh
make bundle          # signed build/Makiniri.app and two fixture apps
open build/Makiniri.app
```

The menu bar shows "Maki": Observe, Stop, Capability Report, Quit.
Makiniri asks for Accessibility access only when you choose Observe or
Capability Report.

To move a fixture window:

```sh
open "build/Makiniri Fixture A.app"
build/maki-fixture-driver move A 300 200    # prints: applied 300 200
```

## Recording a baseline

`make baseline` launches the signed app through LaunchServices and
writes its capability report to `docs/research/baseline/`. Running the
binary from a terminal instead reports the terminal's Accessibility
grant, not Makiniri's (plan F53).

## Releases

Builds 0.0.1 to 0.0.6 are internal and not released. Versions follow
`~/Code/AGENTS.md` section 3: work for the next version happens on
`feat/v<next>`.
