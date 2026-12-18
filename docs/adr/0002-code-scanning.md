<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# ADR 0002: Code scanning with CodeQL

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** Sebastien Rousseau, who asked for code scanning to be
  set up for 0.0.2.

## Context

The workspace standard (`~/Code/AGENTS.md` 0.1) counts a disabled
scanner as a finding, and code scanning was the one open hygiene finding
in the plan since 0.0.1. No code scanner could be built in the
repository: it needs GitHub's analysis service to show results.

## Decision

`.github/workflows/codeql.yml` runs GitHub's CodeQL action
(`github/codeql-action` `init` and `analyze`, pinned to a full commit)
over Rust, Swift and the workflows, on pull requests into `main`, on
`main` and weekly, with `security-events: write` only on the analysis
job.

## Dependency

This adds one CI action, `github/codeql-action`, published by GitHub,
approved by the owner on 2026-12-18. It is a CI-only dependency: nothing
from it ships in Makiniri, and `Cargo.lock` and `Package.swift` gain
nothing (`.dependency-baseline` is unchanged). Dependabot keeps its pin
current with the other actions.
