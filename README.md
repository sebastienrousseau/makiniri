<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

<p align="center">
  <img src="https://cloudcdn.pro/makiniri/v1/logos/makiniri.svg" alt="Makiniri logo" width="128" />
</p>

<h1 align="center">Makiniri</h1>

<p align="center">
  A scrolling window manager for macOS, built so you can always get back to your work.
</p>

<p align="center">
  <a href="https://github.com/sebastienrousseau/makiniri/actions"><img src="https://img.shields.io/github/actions/workflow/status/sebastienrousseau/makiniri/ci.yml?style=for-the-badge&logo=github" alt="Build" height="28" /></a>
  <a href="https://github.com/sebastienrousseau/makiniri/releases"><img src="https://img.shields.io/github/v/release/sebastienrousseau/makiniri?style=for-the-badge&color=fc8d62&logo=apple" alt="Registry" height="28" /></a>
  <a href="https://github.com/sebastienrousseau/makiniri/tree/main/docs"><img src="https://img.shields.io/badge/docs-in%20repository-blue?style=for-the-badge&labelColor=555555&logo=markdown" alt="Docs" height="28" /></a>
  <a href="https://scorecard.dev/viewer/?uri=github.com/sebastienrousseau/makiniri"><img src="https://img.shields.io/ossf-scorecard/github.com/sebastienrousseau/makiniri?style=for-the-badge&label=OpenSSF%20Scorecard&logo=openssf" alt="OpenSSF Scorecard" height="28" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg?style=for-the-badge" alt="License: GPL-3.0-or-later" height="28" /></a>
  <a href="https://github.com/sebastienrousseau/makiniri/blob/main/docs/POLICIES.md"><img src="https://img.shields.io/badge/macOS-27.3%20%7C%20Rust%201.85-93450a.svg?style=for-the-badge&logo=apple" alt="macOS 27.3, Rust 1.85" height="28" /></a>
</p>

<p align="center">
  <img src="https://cloudcdn.pro/makiniri/v1/images/demo-0.0.1.gif" alt="The Makiniri menu: Observe, Stop and the capability report listing each app's access" width="100%" />
</p>

---

## Contents

**Getting started**

- [Install](#install): build from source; no release yet
- [Requirements](#requirements): toolchain floor, platforms
- [Quick Start](#quick-start): build, sign and run the observer

**The Makiniri ecosystem**

- [The Makiniri ecosystem](#the-makiniri-ecosystem): one repository: core, app, fixtures

**Library reference**

- [Capabilities at a glance](#capabilities-at-a-glance): the current surface by theme
- [Ecosystem comparison](#ecosystem-comparison): short matrix; full table at [`docs/COMPARISON.md`](docs/COMPARISON.md)
- [Benchmarks](#benchmarks): headline numbers; full table at [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md)
- [Features](#features): module-level capability list
- [Configuration](#configuration): core options
- [Examples](#examples): runnable example index

**Operational**

- [When not to use Makiniri](#when-not-to-use-makiniri): limitations
- [Development](#development): make targets, fuzzing, CI
- [Security](#security): guarantees and compliance
- [Documentation](#documentation): all reference docs
- [Stability guarantees](#stability-guarantees): SemVer axis, output stability, minimum toolchain discipline
- [License](#license)

---

## Install

### As a Swift library

```text
Not offered: Makiniri is an app. MakiPlatform is internal and unpublished.
```

Build the app from source:

```sh
git clone https://github.com/sebastienrousseau/makiniri && cd makiniri
make bundle   # builds and signs build/Makiniri.app
```

There is no release, Homebrew cask or download yet: builds 0.0.1 to
0.0.6 are internal (plan section 7). `scripts/bundle.sh` signs with the
maintainer's Developer ID; set `SIGN=-` for an ad hoc signature.

---

## Requirements

- An Apple silicon Mac. macOS 27.3 is the first qualification target;
  27.2.1 is the baseline (`docs/POLICIES.md`). Intel Macs are not supported.
- Xcode 27.3 (Swift 6.4), Rust 1.85 or later, SwiftLint, reuse and typos
  for `make check`.
- Accessibility access, asked for only when you choose Observe or
  Capability Report.

---

## Quick Start

```sh
make bundle
open build/Makiniri.app
```

A "Maki" item appears in the menu bar. Choose **Capability Report** to
see, for each running app, whether Makiniri may read its windows
(allowed, denied, unknown or unavailable) and the raw answer macOS gave.
**Observe** counts windows every two seconds; **Stop** ends it at once.
0.0.1 never moves, resizes or focuses a window.

---

## The Makiniri ecosystem

Everything lives in this repository until a split is justified: the Rust
gate and, from 0.0.4, the core; the Swift app; and the fixture apps used
to test it.

| Component | Purpose | Use case |
| :--- | :--- | :--- |
| `Makiniri.app` | menu-bar host, observation only in 0.0.1 | see what Makiniri could manage |
| `MakiFixtureA` to `MakiFixtureD` | test apps with a control socket | move and redraw windows safely in tests |
| `maki-fixture-driver` | the only tool that moves a window, and only a fixture's | write tests without touching real work |
| `xtask` | the repository gate | `make check` |

---

## Capabilities at a glance

| Area | Capability | Status |
| :--- | :--- | :--- |
| Observation | per-app capability report with raw AX errors | 0.0.1 |
| Safety | Stop, observation-only gate, no private calls | 0.0.1 |
| Layout | niri's scrolling strip of columns | planned, 0.0.4 |
| Recovery | journal, Reveal, Bring here, Release all, Undo layout | planned, 0.0.5 |

---

## Ecosystem comparison

No comparison is claimed yet. The plan measures Makiniri against OmniWM,
paneru, rift, AeroSpace, Nehir, Stay and Moom in five recorded workflows
(plan P1.18); until those run, there is nothing honest to show.

| Project | Scrolling strip | SIP on | Third-party runtime code |
| :--- | :---: | :---: | :---: |
| **Makiniri** | planned | yes | none |

See [`docs/COMPARISON.md`](docs/COMPARISON.md) for the evidence and complete matrix (written with P1.18).

---

## Benchmarks

Nothing is measured yet. The interaction latency study (plan P0.2) runs
on the fixture apps from 0.0.2.

| Scenario | Result | Environment |
| :--- | ---: | :--- |
| none yet | n/a | n/a |

See [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md) for methodology and full results (written with P0.2).

---

## Features

- `MakiPlatform`: the capability model, the read-only observer, the
  private API inventory and the report.
- `Makiniri`: the menu-bar host.
- `FixtureKit`: the fixture apps' window, state and control socket.

---

## Configuration

None in 0.0.1. The configuration language (KDL v2) arrives with the
layout (plan P1.3).

---

## Examples

- `make baseline`: record the signed app's capability report, launched
  as itself, into `docs/research/baseline/`.
- `build/maki-fixture-driver move A 300 200`: move fixture A's window.

---

## When not to use Makiniri

- Today, for anything but trying the observer: it manages no windows.
- If you need native Spaces control, sticky windows across Spaces or
  window animation by the window server: those need SIP off, and
  Makiniri keeps SIP on.
- On Intel Macs or macOS before 26.

---

## Development

```bash
make check      # every gate CI runs
make source     # source checks only, no build
make bundle     # signed app bundles in build/
```

`make check` runs `cargo xtask ci`: rustfmt, clippy at zero warnings,
Rust tests, the observation-only and dependency checks, the Swift build
and tests with and without private symbols, SwiftLint, reuse and typos.
See [`DEVELOPMENT.md`](DEVELOPMENT.md).

---

## Security

Makiniri runs no third-party code, calls no private symbol, makes no
network request and never reads window titles. The host cannot change
another app's windows in 0.0.1, which the gate enforces.

Report vulnerabilities according to [`SECURITY.md`](SECURITY.md).

---

## Documentation

- [Implementation plan](docs/IMPLEMENTATION-PLAN.md)
- [Architecture](docs/ARCHITECTURE.md) and [ADRs](docs/adr/)
- [Policies and supported platforms](docs/POLICIES.md)
- [Developer guide](DEVELOPMENT.md)
- [Provenance](docs/legal/PROVENANCE.md)

---

## Stability guarantees

Nothing is stable before 0.1.0: the menu, the report format and every
interface may change between internal builds. The bundle identifiers are
fixed from 0.0.1 so permission grants survive upgrades
([ADR 0001](docs/adr/0001-bundle-identity.md)). The Rust floor (1.85)
rises only for a feature the code uses, recorded in the CHANGELOG.

---

## License

Makiniri is licensed under the GNU General Public License, version 3 or
(at your option) any later version. See [`LICENSE`](LICENSE).
Makiniri is an independent project, not affiliated with niri.
