<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Contributing to Makiniri

Thank you for helping. Makiniri is early: until the first public
candidate, the plan in `docs/IMPLEMENTATION-PLAN.md` decides what is
built, so please open a discussion before starting a feature.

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
