<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Makiniri msg

`Makiniri msg` talks to the running Makiniri the way `niri msg` talks
to niri: one request line over a Unix socket, answered with lines that
end in `end`. A status bar or a script uses it to run actions, list
windows and follow the layout. The protocol is versioned with the
release and is not stable before 0.1.0.

## Requests

| Request | Reply |
| :--- | :--- |
| `action NAME [ARGS]` | `ok`, after the action has been applied to the layout |
| `windows` | `window ID APP DISPLAY WORKSPACE COLUMN FOCUSED` per tiled window |
| `focused-window` | the focused window, the same way |
| `workspaces` | `workspace SHOWN COUNT [NAME]` on the focused display |
| `revision` | `revision R`: the layout's revision now |
| `event-stream` | the layout now, then a line at every change |

Displays, workspaces and columns are counted from 1. A window is named
by Makiniri's id and its app's bundle ID, never by its title.

An event-stream line is `layout FOCUSED WORKSPACE WORKSPACES COLUMN
COLUMNS REVISION`, with `-` where there is none. The first line is the
layout as it is when the stream opens, so nothing between subscribing
and the first change is missed.

## Options

Options come before the request:

- `id=N` (up to 64 characters): the reply starts with `id N`. A request
  sent again with the same N, after a lost reply say, is not run again:
  the first reply is repeated. A toggle or a relative move sent twice
  this way happens once. The last 64 ids of a tiling session are kept;
  the same id for a different request is refused.
- `if-revision=R`: run the request only if the layout is still at
  revision R, else `error superseded`. The revision rises when a frame
  or the windows shown change, not on a focus change alone.

```sh
Makiniri msg id=41 if-revision=12 action move-left
```

## Errors

An error reply is `error CODE TEXT`. The codes are stable; the text is
for people and may change.

| Code | Meaning |
| :--- | :--- |
| `unknown-request` | not one of the requests above |
| `bad-request` | a malformed option, an action with no name, or a reused id |
| `denied` | a command only Makiniri itself sends, such as `open` |
| `failed` | the layout model refused the action |
| `superseded` | `if-revision` named a revision the layout has left |
| `busy` | 16 event streams are already open |

## Exit status

| Status | Meaning |
| :--- | :--- |
| 0 | done |
| 1 | Makiniri said no (an `error` line) |
| 2 | no request given; the usage is printed |
| 3 | Makiniri is not tiling (no socket) |

## Limits and safety

- The socket is readable and writable by your user only (mode 0600, in
  Makiniri's private state folder, or at `MAKINIRI_SOCKET`), and a
  connection from another user is closed unread.
- A request is read with a 5 s bound and at most one line of 128 bytes.
- Makiniri never waits on a client: replies are sent off the thread that
  handles keys, and an event-stream client too far behind to take a
  line whole is dropped. It can connect again and starts from the
  layout as it is.
- At most 16 event streams are open at once.
- Only window-manager requests are offered: no raw Accessibility calls,
  no shell commands, and no window titles or screen contents.
