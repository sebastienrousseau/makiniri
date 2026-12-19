<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Keyboard-only walkthrough (plan P1.10, scorecard Product)

Makiniri must be usable without a pointer, start to finish: start,
try, learn, recover and leave. This is the protocol the owner walks on
the release build with the trackpad and mouse untouched. No result is
recorded here until a walk has happened.

## Setup

- Makiniri 0.0.2, the notarised build, Accessibility allowed.
- Synthetic windows only: three TextEdit windows and two Notes windows.
- System Settings > Keyboard > Keyboard navigation on, so Tab reaches
  every control in Makiniri's windows.
- Hands on the keyboard from here on; a step that needs the pointer is
  a failure, written down with what was missing.

## Steps

The menu bar's status menus are reached with Control-F8 (macOS's
"Move focus to status menus"); the arrow keys then reach Makiniri's
icon, Return opens its menu, and each item is chosen with the arrow
keys and Return, or with its letter while the menu is open.

| # | Do | Expect |
| :--- | :--- | :--- |
| 1 | First launch: the welcome window is key; press Return | Tiling starts (Start Tiling is the default button) |
| 2 | Option-Command-Q | Every window back where it was |
| 3 | Control-F8, open Makiniri's menu, Try Layout With, tick TextEdit, Try Layout | Only TextEdit's windows tile; Notes stays put |
| 4 | Option-Command-Left and Right | Focus moves between the TextEdit columns, and the strip scrolls |
| 5 | Option-Command-/ | The key guide shows, and goes on its own |
| 6 | Option-Command-Down, then Option-Command-Z | Full width, then undone |
| 7 | Control-F8, the menu, Tile Every App | Notes joins the strip; TextEdit stays laid out |
| 8 | Option-Command-` then the arrow keys and Return | The overview opens, picks a window, and closes |
| 9 | Control-F8, the menu, Find Window, a window | That window comes into view and is focused |
| 10 | Control-F8, the menu, Pause Tiling (P), then again | Windows stay put while paused; the keys come back |
| 11 | Control-F8, the menu, Release All Windows | Tiling ends with every window where it is |
| 12 | Control-F8, the menu, Start Tiling (T), then Quit Makiniri (Q) | Every window back where it was |
| 13 | VoiceOver on (Command-F5), repeat 8 | Each overview item is read as its app and position |

## Results

| Date | Build | Steps passed | Failures (step: what needed the pointer) |
| :--- | :--- | :--- | :--- |
