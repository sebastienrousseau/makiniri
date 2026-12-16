<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# ADR 0001: Permanent bundle identity

- **Status:** accepted, 2026-12-16
- **Decides:** the bundle identifiers and signing identity, fixed from 0.0.1

## Context

macOS records Accessibility and Screen Recording grants against an app's
bundle identifier and code signature. Changing either after people have
granted access makes the grants stale: the person must find and grant
the app again, and the app may silently lose control mid-session. The
review of plan 2 asked for the identity to be fixed before the first
baseline, so the 27.2.1 and 27.3 results compare the same app.

## Decision

| App | Bundle identifier |
| :--- | :--- |
| Makiniri | `com.makiniri.Makiniri` |
| Fixture A | `com.makiniri.fixture.A` |
| Fixture B | `com.makiniri.fixture.B` |

All are signed with "Developer ID Application: Sebastien Rousseau
(X46A93VJAG)" and the hardened runtime, with a secure timestamp. The
domain makiniri.com is owned by the maintainer (plan D4).

## Consequences

- A rename of the product (plan P0.5) after the first public candidate
  keeps these identifiers.
- Test machines sign ad hoc (`SIGN=- scripts/bundle.sh`), never with
  the Developer ID (plan D15), so their grants do not carry to release
  builds.
