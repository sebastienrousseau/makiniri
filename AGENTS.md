<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# AGENTS.md: Makiniri

Makiniri is a scrolling window manager and desktop shell for macOS: each
display gets niri's infinite strip of columns, with SIP left on. Its core
value is that a person can always get back to their work. A defect that
sends input to the wrong window, leaves a window unreachable or exposes
content outranks any feature.

The workspace rules in `~/Code/AGENTS.md` apply, at the version of
[sebastienrousseau/standards](https://github.com/sebastienrousseau/standards)
pinned in `.standards-version` (currently v0.0.23). `make standards`
fails when a newer release exists; move the pin up in the same change
that adopts it. This file adds what is specific here and wins where it is
stricter. The plan is `docs/IMPLEMENTATION-PLAN.md`.

## Rules

1. **Observation-only where the plan says so.** Code in
   `app/Sources/MakiniriPlatform`, `app/Sources/MakiniriHost` and
   `app/Sources/Makiniri` never changes another app: no
   `AXUIElementSetAttributeValue`, `AXUIElementPerformAction` or posted
   events. `cargo xtask source` enforces it. Three tools move windows:
   `makiniri-fixture-driver` and `makiniri-strip-preview`, only the fixture apps'
   (pids from the fixtures' own sockets), and `makiniri-tile`, the 0.0.1
   alpha (plan D17), which moves real windows only after recording where
   each was, and puts them back on quit, Control-C or error. Tests move
   fixture windows only: they run `makiniri-tile` with `--pid`.
2. **The layout is decided in Rust** (`crates/makiniri-layout`, plan D2).
   Swift sends commands and applies frames; it never computes a layout.
3. **No third-party runtime dependency** (plan D13, `~/Code/AGENTS.md` 11).
   The Swift package has no package dependencies; `Cargo.lock` holds only
   workspace members, held by `.dependency-baseline`.
4. **No private symbol is called.** The inventory may look one up, never
   call it. Every feature works when built with
   `-DMAKINIRI_NO_PRIVATE_SYMBOLS`, which CI builds.
5. **No window titles in state, reports or traces** (F33). Name apps,
   count windows.
6. **Copy no code from OmniWM, Nehir or other GPL-2.0 projects** (F47).
   Learn from their behaviour and documents. Any imported file is listed
   in `docs/legal/PROVENANCE.md` first.
7. **Never change the bundle identifiers** in `scripts/bundle.sh`:
   macOS keys permission grants on them (`docs/adr/0001-bundle-identity.md`).
8. **Never sign with the release identity on a test machine** (D15).
9. **A permission baseline is recorded from the app launched as itself**
   (`make baseline`), never from a terminal, which lends the app its own
   grants (F53).

## Validate

```sh
make check
```

It runs `cargo xtask ci`: rustfmt, clippy at zero warnings, Rust tests,
the source checks, the Swift build and tests with and without private
symbols, SwiftLint, `reuse lint` and `typos`.

## Leave alone

- `LICENSE`, `LICENSES/`, and the template comment at the top of
  `docs/IMPLEMENTATION-PLAN.md`.
- `docs/research/baseline/`: recorded observations, never edited.
- Merging, tagging, releasing, notarising and anything sent outside the
  machine: the maintainer's.
