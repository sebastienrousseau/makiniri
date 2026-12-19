<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Policies

## Supported platforms (plan D11)

| Platform | Status |
| :--- | :--- |
| macOS 27.3 (26C62), Apple silicon | primary qualification target |
| macOS 27.2.1 (26B131) | baseline and upgrade-path testing |
| macOS 26.x | secondary qualification after core stability |
| later macOS releases | untested until qualified |
| macOS betas | experimental compatibility testing only |
| Intel Macs | not supported |

The deployment target (macOS 26.0, `app/Package.swift`) and the
supported versions are separate decisions: the app may launch on a build
that is not supported.

## Minimum toolchains

- **Rust 1.85** (edition 2024), declared as `rust-version` and built by
  CI. It rises only for a language or standard-library feature the code
  uses, in a release whose CHANGELOG says so.
- **Swift 6.0** language mode, built with the Xcode that supports the
  newest qualified macOS.

## Dependencies

None at runtime (plan D13). `.dependency-baseline` lists every
third-party package `Cargo.lock` may hold, and is empty; the Swift
package declares no dependencies. Development tools (SwiftLint, reuse,
typos) are installed, never linked.

The fuzz targets are the one exception, and never reach a build anyone
runs: `fuzz/` is its own workspace with its own `Cargo.lock`, holding
`libfuzzer-sys` 0.4, the fuzz-only engine `~/Code/AGENTS.md` 6.1
approves, and what it pulls in (on 2026-12-16: arbitrary, cc, cfg-if,
find-msvc-tools, getrandom, jobserver, libc, r-efi, shlex). Dependabot
watches that lockfile and the pinned ClusterFuzzLite image.

CI actions are pinned to a full commit and never run on a build
anyone downloads, except in the release workflow:
`actions/attest-build-provenance` v4.2.2, which signs the provenance
of each release file, approved by the maintainer by name on
2026-12-19 (plan D26). It calls GitHub's own `actions/attest` v4.2.1,
pinned by GitHub; no advisory was published for either on that date.

## Quality gates

`cargo xtask ci` holds, on every change:

- **Coverage:** every Rust source file at 100% of regions, functions
  and lines, measured with rustc's instrumentation and the toolchain's
  `llvm-tools` (`cargo xtask coverage`). The one exemption is the gate's
  own driver, `crates/xtask/src/main.rs`, which runs the coverage run
  itself; its decisions live in tested modules.
- **Swift coverage:** every Swift source file at 100% of regions,
  functions and lines, executables included (`cargo xtask swift`). Each
  executable's `main.swift` is one call into a library target; window
  tests launch the executables, whose profiles join the test's. A source
  file missing from the report fails the gate. No file is exempt.
- **Speed:** the engine budget from the plan (0.2 ms p95 per command at
  200 windows), held with over sixteen times headroom: p95 at most
  12 µs on a
  release build (`cargo xtask bench`), also reported at 10, 50 and 500.
- **Fuzzing:** every committed seed in `fuzz/seeds/` replays through the
  fuzz target's own body. ClusterFuzzLite fuzzes the changed code of
  every pull request for five minutes, and every target for an hour
  weekly (`.github/workflows/fuzz.yml`).

## Standards

The repository follows sebastienrousseau/standards at the release in
`.standards-version`; `make standards` fails when a newer one exists.

## Stability

Nothing is stable before 0.1.0. The bundle identifiers are fixed from
0.0.1 (`docs/adr/0001-bundle-identity.md`).
