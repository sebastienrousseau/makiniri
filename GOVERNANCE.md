<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Governance

Makiniri has one maintainer, Sebastien Rousseau, who decides what is
built, reviews and merges every change, and owns releases and signing.

- **Decisions** are recorded in `docs/IMPLEMENTATION-PLAN.md` section 2,
  with the options considered and the date. Architectural decisions that
  will be questioned later get an ADR in `docs/adr/`.
- **Release owner and escalation contact**: the maintainer, through the
  private reporting channel in `SECURITY.md`.
- **Compatibility owner**: the maintainer, who qualifies each macOS build
  before support for it is claimed (plan D11).
- **A second maintainer** is wanted; with one, the OpenSSF Code-Review
  check cannot pass (plan section 5).
