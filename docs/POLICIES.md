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

## Standards

The repository follows sebastienrousseau/standards at the release in
`.standards-version`; `make standards` fails when a newer one exists.

## Stability

Nothing is stable before 0.1.0. The bundle identifiers are fixed from
0.0.1 (`docs/adr/0001-bundle-identity.md`).
