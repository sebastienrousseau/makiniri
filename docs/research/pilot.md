<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Pilot protocol (plan P1.18, scorecard Product)

The 0.0.2 bar: at least 5 people (12 for the 10/10 bar) each try, find,
undo and leave within five minutes, with zero high-harm incidents. No
result is recorded here until a session has happened.

## Who

A mix, recorded per person without names: first-time tilers,
people coming from niri, AeroSpace or OmniWM, keyboard-first and
trackpad-first people, and at least one person who uses VoiceOver or
another assistive tool. Each gives explicit consent to the session and
to the notes below; no screen recording is kept.

## Setup

- Their own Mac on macOS 26 or later, Apple silicon, or the test
  account of `docs/research/` runs.
- Makiniri 0.0.2, notarised, downloaded from the release page.
- Synthetic documents only: three TextEdit windows titled "Draft",
  "Notes" and "Reference", and two Notes windows, so nothing personal
  is on screen.
- The order of the four tasks is rotated between people.

## Tasks (five minutes in all, first-run discovery, no coaching)

1. **Try:** open Makiniri, allow Accessibility, start tiling.
2. **Find:** bring "Reference" into view and make it the window you
   type in, then find "Notes" on another workspace.
3. **Undo:** give "Draft" the full width, then undo that.
4. **Leave:** quit Makiniri and confirm every window is back where it
   was.

## What is recorded per person and task

Success or not; seconds taken; help asked for; any harm incident, by
severity:

- **High:** typing went to a window the person did not choose, a window
  could not be found or brought back, or a hidden window's content was
  seen. Any one stops the release.
- **Medium:** the person needed help to recover.
- **Low:** confusion that resolved alone.

## Results

None yet.
