<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Contributing to Makiniri

Thank you for helping. Makiniri is early: until the first public
candidate, the plan in `docs/IMPLEMENTATION-PLAN.md` decides what is
built, so please open a feature request before starting a feature.

## Try it first

```sh
make bundle
build/makiniri-tile --list   # what it would tile; changes nothing
build/makiniri-tile          # tile; Control-C puts every window back
```

The keys are in the README's Quick Start. If a window ends up somewhere
wrong, `build/makiniri-tile --rescue` brings it back. What it gets wrong on
your apps is the most useful first contribution: open a bug report with
the app, what you did and where the window went (never a window title
or a screenshot of private content).

## Where to start

Each task names its plan item, which says what done means.

| Task | Plan item | Needs |
| :--- | :--- | :--- |
| A fixture control: size limits, refused writes or a sheet, with a window test | P0.7 | a Mac; `app/Sources/FixtureKit` |
| Stacked columns: take a window into the focused column, or put it out | P1.1 | Rust only; `crates/makiniri-layout` |
| Property tests of the strip against a small reference model | P1.1 | Rust only |
| React to Accessibility notifications instead of polling twice a second | P1.4 | a Mac; `app/Sources/Tiling` |
| Several displays: one strip per display | P1.16 | a Mac with two displays |

The Rust tasks need only `cargo test -p makiniri-layout`; the layout is
decided there (plan D2), so most of the window manager's behaviour can
be built and tested without touching a window.

## Testing with windows

The Swift window tests launch the fixture apps and move only their
windows; `makiniri-tile` runs in them with `--pid`. A process started from
a terminal uses the terminal's Accessibility access, so allow your
terminal in System Settings > Privacy & Security > Accessibility before
`make check`.

## Before you open a pull request

1. Read `AGENTS.md`: its rules bind every contributor, human or agent.
2. Run `make check` and make sure it passes.
3. Sign off every commit (`git commit -s`), certifying the
   [Developer Certificate of Origin](https://developercertificate.org/).
4. Use conventional commit subjects (`feat:`, `fix:`, `docs:` ...) of at
   most 50 characters.

## What a change needs

- A test that fails before the change and passes after it.
- No new dependency: Makiniri builds what it needs (plan D13).
- No code copied from another project unless its licence allows it and
  it is listed in `docs/legal/PROVENANCE.md`.
- Functions within the complexity ceilings: cyclomatic 10, cognitive
  15, 60 lines.

## Licence

By contributing you agree that your contribution is licensed under
GPL-3.0-or-later, the licence of this repository.
