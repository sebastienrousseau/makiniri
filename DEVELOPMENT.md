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

`make perf` is the one gate that moves your own apps' windows, so CI
never runs it. Quit Makiniri, open a window of each app in
`.perf-budgets` on this Desktop, and run it. For each app in turn it
tiles fixture apps A and B with that app's windows (`--pid`), drives the
same actions through `Makiniri msg`, and puts every window back. It
does this twice: once with the glide, for the writes and moves timed,
and once without, for when each moved window is shown at its frame
(the glide's 0.16 s would otherwise count). It fails when an app's p95
is over its budget, fewer than 95% of its writes succeed, fewer than 20
are timed (a p95 of fewer is the worst one), more than a tenth of its
shown waits are cut short, or it is not measured; it names
any app whose own time is over the 10 ms target. `PERF_APPS` (comma
separated) narrows it, `PERF_ROUNDS` sets the rounds (20), and the
reports are in `target/perf/`. A budget only goes down, after two runs
show the new figure.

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

0.0.1 is the first public release, on GitHub, signed with Developer ID
and notarised, with a signed installer (plan D23). It is not in the App
Store (plan D32): the App Store requires the App Sandbox, and on macOS
27.3 a sandboxed app cannot move other apps' windows, even with
permission. It replaces a source-only 0.0.1
pre-release of 2026-12-18, withdrawn with its tag at the owner's
decision (2026-12-20). Versions follow
`~/Code/AGENTS.md` section 3: work for the next version happens on
`feat/v<next>`.

### Updates

Makiniri updates itself (Settings > General >
Updates, on unless turned off). Each release carries `update.json`: the
release's feed and an Ed25519 signature over its exact bytes, made with
the owner's key. The app believes a feed only when the signature is good
under the public key built into it, the channel is its own, the feed has
not expired, its sequence and version are past the installed ones, this
macOS is new enough and the download is on `github.com` or
`makiniri.com`. The download must have the size and SHA-256 the feed
names, and the app in it must be signed by the same team as the one
running. The new app goes in place when Makiniri quits; Restart to
Update in the menu does it at once. The code is
`app/Sources/MakiniriHost/Updates/`, on Apple's CryptoKit only.

The key is made once, and the private half never enters the repository:

```sh
.build/debug/makiniri-update keygen ~/.config/makiniri-release/update.key
```

prints the public key, which goes in `app/Support/update-key.pub` and is
built into every app from then on. Each release's feed is signed beside
its zip and attached to the release with it:

```sh
.build/debug/makiniri-update sign ~/.config/makiniri-release/update.key \
  build/dist/Makiniri-<version>.zip <version> \
  https://github.com/sebastienrousseau/makiniri/releases/download/v<version>/Makiniri-<version>.zip 26.0
```

The feed expires after 90 days unless a number of days follows; a
release older than that is not offered.
