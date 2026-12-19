<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Developing Makiniri

## Toolchain

| Tool | Version | Why |
| :--- | :--- | :--- |
| macOS | 27.2.1 or 27.3, Apple silicon | the platform (plan D11) |
| Xcode | 27.3 | Swift 6.4 and the macOS SDK |
| Rust | 1.85 or later (MSRV), developed on 1.100 | the core and the gate |
| `llvm-tools` (`rustup component add llvm-tools`) | the toolchain's | coverage |
| Rust nightly and cargo-fuzz | current | fuzzing locally (optional) |
| SwiftLint | any current | the Swift ceilings |
| reuse, typos | any current | licences and spelling |

## Layout

```text
Cargo.toml, crates/xtask   the gate (cargo xtask ci)
crates/makiniri-layout         the layout model; makiniri-strip, its line protocol
fuzz/                      fuzz targets, seeds and dictionaries
.clusterfuzzlite/          ClusterFuzzLite's build
app/Package.swift          the macOS host and fixtures (no dependencies)
  Sources/MakiniriPlatform     capability model, observer, private inventory
  Sources/MakiniriHost         the menu-bar app's menu (moves no window itself)
  Sources/FixtureKit       fixture apps' window and control socket
  Sources/FixtureDriving   moves a fixture window
  Sources/Tiling           tiling real windows (menu and --tile) and the
                           strip preview (fixtures), both driven by makiniri-strip
  Sources/Makiniri, MakiniriFixtureA to D, MakiniriFixtureDriver,
  MakiniriStripPreview     executables: one call into the above
  Tests/MakiniriPlatformTests  unit tests, and window tests that launch
                           the executables
scripts/                   bundle.sh (sign), baseline.sh (record)
docs/                      plan, architecture, ADRs, research, legal
```

## Every gate

`make check` runs `cargo xtask ci`, the same command CI runs. Narrower:
`make source` (seconds, no build), `make swift`, `cargo xtask coverage`
and `cargo xtask bench`. What each holds is in `docs/POLICIES.md`.

The Swift window tests launch the fixture apps, the driver, the preview
and Makiniri, and read and move the fixtures' windows through
Accessibility. A process started from a terminal uses the terminal's
Accessibility access (plan F53), so grant it to the terminal that runs
`make check`. They move only fixture windows (`--tile --pid`), and put
them back; `Makiniri --list` reads your other windows' frames and moves
nothing.

## Fuzzing

```sh
cd fuzz
cargo +nightly fuzz run -O strip_protocol seeds/strip_protocol \
  -- -dict=dictionaries/strip_protocol.dict -max_total_time=120
```

An input that breaks a target goes into `fuzz/seeds/<target>/` with its
fix; the gate replays it from then on.

## Running it

```sh
make bundle          # signed build/Makiniri.app (with makiniri-strip) and four fixture apps
open build/Makiniri.app
```

The menu bar shows the Makiniri icon: Start Tiling (Stop Tiling while
tiling), Rescue Windows, Capability Report, Quit Makiniri. Makiniri asks
for Accessibility access only when you choose Start Tiling or Capability
Report.

To move a fixture window:

```sh
open "build/Makiniri Fixture A.app"
build/makiniri-fixture-driver move A 300 200    # prints: applied 300 200
```

To see the scrolling strip on the fixtures (from a terminal that has
Accessibility access):

```sh
for n in A B C D; do open -n "build/Makiniri Fixture $n.app"; done
build/makiniri-strip-preview
```

Control-Option-Left and Right focus left and right, with Shift they move the
column, Control-Option-Up cycles its width, and Control-Option-Q puts
every window back and quits.

## Recording a baseline

`make baseline` launches the signed app through LaunchServices and
writes its capability report to `docs/research/baseline/`. Running the
binary from a terminal instead reports the terminal's Accessibility
grant, not Makiniri's (plan F53).

## Releases

0.0.1 is a source release; 0.0.2 is the first public release, with a
signed installer (plan D23). Versions follow
`~/Code/AGENTS.md` section 3: work for the next version happens on
`feat/v<next>`.
