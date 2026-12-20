<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Config file

Makiniri reads `~/.config/makiniri/config.kdl` (or `config.kdl` in the
folder `MAKINIRI_CONFIG` names), written in niri's own format, and reads
it again within a second of a save. A file with an error changes
nothing: the last good one stands, and the menu shows the error and its
line. A setting the file does not name keeps the menu's choice.

```kdl
layout {
    gaps 12
    center-focused-column "on-overflow"   // never, always, on-overflow
    always-center-single-column
    preset-column-widths {
        proportion 0.33333
        proportion 0.5
        proportion 0.66667
    }
    default-column-width { proportion 0.5; }
}

input {
    focus-follows-mouse
    warp-mouse-to-focus
}

window-rule {
    match app-id="com.apple.Safari"        // a bundle ID
    default-column-width { proportion 0.66667; }
}
```

The same file can carry niri's `window-rule` options `open-floating`,
`open-maximized` and `open-on-workspace`, and `binds`; Makiniri reads
them, and they take effect as each lands.

## Named workspaces

```kdl
workspace "mail"
workspace "code"
```

As in niri, each `workspace` line names a workspace at the top of the
first display, in order, and a named workspace stays even while empty.
`Makiniri msg action workspace mail` shows it from any display,
`move-to-workspace mail` sends the focused column there, and a number
still counts from the top of the focused display. The menu bar says
"mail (1 of 3)", and `Makiniri msg workspaces` gives the name after the
place. Up to nine names, none a number.

## Checking a file, or a niri config

```sh
Makiniri --check-config                          # your config
Makiniri --check-config ~/.config/niri/config.kdl
```

prints each node with its line, `applied` or `ignored` and why (for
example, `ignored output: macOS sets each display's mode and scale`),
and changes nothing. Window rules match by bundle ID: niri's
`app-id` regular expression is taken when it names one app exactly
(`^com\.apple\.Safari$`), and window titles are never matched.

## What is read

| Section | Settings |
| :--- | :--- |
| `layout` | `gaps`, `center-focused-column`, `always-center-single-column`, `preset-column-widths` (proportions), `default-column-width` (a proportion) |
| `input` | `focus-follows-mouse`, `warp-mouse-to-focus` |
| `window-rule` | `match app-id=…`, `default-column-width`, `open-floating`, `open-maximized`, `open-on-workspace` |
| `workspace` | a name |
| `binds` | `Mod`, `Ctrl`, `Alt`, `Shift`, `Super` and a key; `Mod` is Option-Command |

The reader is Makiniri's own (`crates/makiniri-layout/src/kdl.rs`),
fuzzed by `fuzz/fuzz_targets/config_kdl.rs`; a file over 1 MiB or nested
more than 32 blocks deep is refused.
