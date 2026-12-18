<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Security Policy

Makiniri asks for Accessibility access, which lets it read and, in later
releases, move the windows of other apps. A flaw in it can send input to
the wrong window, hide a window from its owner or expose what is on
screen. This policy covers the `Makiniri` app, the fixture apps and every
script in this repository.

## Supported versions

0.0.1 to 0.0.6 are internal builds and are not supported. The first
public candidate and every later release are supported until the next
release ships.

## Reporting a vulnerability

Report security issues through GitHub's private vulnerability reporting
on the repository (Security, then "Report a vulnerability"). Do not open a
public issue.

You will receive an acknowledgement within **72 hours**. A confirmed
vulnerability is fixed and released within **90 days**, or sooner when
the fix is straightforward; if that cannot be met you are told why and
given a revised date.

## What counts

- Input delivered to a window other than the one Makiniri shows as focused.
- A window Makiniri moved that cannot be found or brought back.
- Window titles, contents or screenshots leaving the machine, or stored
  where the plan says they are not (plan F33, P1.17).
- A way for another local process to make Makiniri act without the
  person's request (plan P1.9).
- A signed artifact that does not match its published source.

## Posture

- No third-party runtime code; the Swift package uses only the macOS SDK.
- No private symbol is called; every build has a public-API baseline.
- No network access.
- Signed with a Developer ID and the hardened runtime.
