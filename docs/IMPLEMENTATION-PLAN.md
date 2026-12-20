<!--
Implementation plan template. Global rules: see ~/Code/AGENTS.md (section 13,
"Implementation Plans") and ~/Code/REPO-STANDARD.md (the rubric for the
Repository Standard table in section 8).

One plan per product family: a library and its satellites (sdk-*, -cli,
-lsp, -mcp, -wasm, loaders, writers), a site and the product it sells, the
*-config packages. The plan lives in the family's lead repository as
docs/IMPLEMENTATION-PLAN.md; every other member links to it from its README.
The claude.ai web artifact of the same title renders it with
docs/templates/implementation-plan.html and is updated in the same session as
the file. docs/PLANS.md lists every plan and every public repository, sorted
alphabetically.

Rules baked into this shape:
  - Keep every section, in this order, with these headings. A section that
    does not apply stays, with one line: "This section does not apply:
    <reason>." Never delete or reorder one.
  - Title: exactly "{{REPO}} - Plan", where {{REPO}} is the lead repository's
    name as GitHub spells it (draft, kyberlib, cloudcdn.pro), then a space, a
    hyphen-minus, a space and "Plan". The H1, the artifact title and the
    <title> element are the same string. No slogans, version numbers, "10/10",
    "&", arrows or em dashes in the title. The headline under it carries the
    finding.
  - Headings are Title Case and numbered ("## 5. Scored Audit"). Labels are
    one Title Case word or two, from the fixed vocabularies below, never
    invented per plan.
  - Dates are ISO 8601 (2026-12-09). Every number carries its source (a
    command, a file:line, a URL) and the date it was measured.
  - Rating: two scorecards, both 0 to 10 per category, whole numbers.
      1. The Engineering Scorecard (header and section 5): the same five
         categories in every plan, in this order:
           Architecture and Features
           Performance and Resources
           Security and Supply Chain
           Verification and Reliability
           Product, DX and Observability
         Shown as bars: the solid part is today's score, the hatched part is
         the gap to 10. The average is the mean of the scored categories,
         one decimal.
      2. The Repository Standard (section 5): the eight REPO-STANDARD.md
         categories, scored with its rubric.
    Unmeasured means excluded from the average and shown as "n/a", never a
    10. A score that rests on trust instead of a gate caps at 8. A 10 needs
    every bar condition met and its gate a required check on the default
    branch. Every score says who scored it and when ("Scored by Claude on
    2026-12-09; not re-scored by the maintainer"). A score carried over from
    an earlier plan without fresh evidence says "Carried over from
    YYYY-MM-DD, not re-scored".
  - Fixed vocabularies, Title Case, rendered as pills:
      Mark (against the previous plan): Kept, Modified, Added, Cut.
      State (every work item and phase): Done, Partial, Next, Open, Blocked,
        Dropped. Each state cites evidence (PR, tag, commit, command output)
        or says what blocks it.
      Severity (findings): Critical, High, Medium, Low.
      Provenance (claims and sources): Verified (reproduced by running it or
        reading the primary page), Read (confirmed in source or docs at the
        pinned commit), Claimed (stated by someone else, not checked),
        Inferred (a reasoned estimate, labelled so), Unverified (looked for,
        not found).
  - IDs are stable: D<n> decisions, F<n> findings, P0.<n>/P1.<n>/P2.<n> plan
    items (earlier WP-* IDs are kept in brackets). Never renumber; mark Cut or
    Dropped instead.
  - Status is a dated log, newest first. The plan is rewritten in place,
    never stacked as v1, v2, v3 on one page; earlier versions live in git
    history and in section 14.
  - Duplicates: one plan per family. A second plan for the same family is
    merged into this one; the other carries the superseded banner and a link
    here until the owner deletes it.
  - Tone (AGENTS.md 7.2): a sober engineering review. Conclusion first,
    active voice, every claim with its evidence, British spelling, no
    marketing, no filler adjectives, no fabricated metrics. Never use the em
    dash character; use commas, colons or parentheses.
  - Re-verify before acting on anything older than 30 days.
Fill every {{PLACEHOLDER}} from real evidence. Delete these instructions only
in the rendered artifact, never in the repository copy.
-->

# makiniri - Plan

**Build the first release around one question, "can I always get back to my
work?": confirmed focus, recoverable parking and safe behaviour under partial
permissions come before motion, and screenshot motion stays an experiment
measured against immediate placement.**

This is plan version 3. Version 2 absorbed the design review of version 1
(Makiniri Design Review, 36 pages); a second review of version 2 gave a go
for 0.0.1 with D5, D10, D11 and D15 confirmed and five planning
corrections (F48 to F52), all taken here. The first release anywhere,
on GitHub with Developer ID (not the App Store, D32), is 0.0.1 (D31),
built on `feat/v0.0.1`, release PR #5, merged on the owner's instruction
with the scores where section 5 shows them (D33, superseding D25).

| Field | Value |
| --- | --- |
| Status | Draft |
| As of | 2026-12-20 |
| Baseline | `sebastienrousseau/makiniri` (public, `feat/v0.0.2` after `c9eef8c`; release PR #5 for 0.0.1 merges by D33 once its CI passes), no tagged release yet (the 0.0.1 pre-release withdrawn, D31); standards v0.0.25 |
| Family | makiniri (lead; Rust core, Swift app and shell, CLI in one repository) |
| Owner | Sebastien Rousseau |
| Next review | 2027-01-15 |
| Plan version | 4 (history in section 14) |
| View | https://claude.ai/artifact/BB3XWosFzYSDPPFJrjgAn4 |

**Key Figures:**

| Figure | Value | Source |
| --- | --- | --- |
| Engineering average | 7.0 (all five scored; Performance re-scored 7 on 2026-12-20, late night); 8 in every category stays the target, no longer a merge condition (D33) | section 5, 2026-12-20 |
| Review findings taken | 36 (F15 to F45 from review 1, F48 to F52 from review 2); 2 positions kept against review 1 (D13, D14) | section 6; section 2 |
| 0.0.1 progress | PR #5 merges by D33 once green: its CI failed on one coverage region, fixed in `955797e`, waiting for the owner's signed push; of "Left to Do", item 13 is code, item 4 partial, and items 3, 5 to 9 and 11 the owner's | section 1, "Left to Do" |
| Main competitor | OmniWM v0.9.5, 3,914 stars, absorbing Nehir's maintainer | `gh`, Nehir README, 2026-12-16 |
| First public release | 0.0.1, on GitHub with Developer ID; not the App Store (D31, D32) | section 2 |

**Engineering Scorecard:**

| Category | Score | Gap to 10 |
| --- | --- | --- |
| Architecture and Features | 7 | 3 |
| Performance and Resources | 7 | 3 |
| Security and Supply Chain | 7 | 3 |
| Verification and Reliability | 7 | 3 |
| Product, DX and Observability | 7 | 3 |
| **Average** | **7.0** | |

Scored by Claude on 2026-12-20, late night (Performance re-scored 7 after
`make perf` and the per-kind baseline, on `feat/v0.0.2`); evening (Product re-scored after
Settings, editable shortcuts, the updater and Report a Problem, at
`0c43253`, gate passing locally; the rest re-checked and unchanged)
from gate evidence (section 5), with the target of 8 in every category
and what lifts each one in section 5, "Release 0.0.1 Scorecard". Not
re-scored by the maintainer.

## 1. Status

### Status on 2026-12-20, late night (plan 4)

**Where it stands.** Work for 0.0.2 has begun on `feat/v0.0.2`.
Release PR #5 (0.0.1) is not merged yet: its CI failed at `af412a9` on
one coverage region, the drop of a glide's write to a window let go
(`TilerWrites.glideWriter`), which a test reached by timing on this Mac
but not on the runner. A test now reaches it on every run (`955797e` on
`feat/v0.0.1`, `make check` passing); once the owner's signed push is
green on all seven required checks, PR #5 merges (D33). Performance
rises to 7 and Engineering to 7.0 (section 5); the Repository Standard
stays 6.9.

Tonight, on `feat/v0.0.2`, each through `make check`:

- "Shown": `--tile --latency` also times, per app, from the layout's
  decision to the window server showing each moved window at its frame
  (`OnScreen.swift`, `CGWindowListCopyWindowInfo`: no permission, no
  titles), looked at every 20 ms, with waits a newer layout cuts short
  counted apart. It is lift 8's measure of the window being there, in
  20 ms steps; it is not pixels.
- `make perf`, the real-app gate (lift 7): one app per kind, tiled with
  fixture apps A and B, 20 rounds of the same actions through
  `Makiniri msg`, with the glide (writes, moves) and without (shown);
  each app's p95 held to `.perf-budgets`, on at least 20 timed samples
  with 95% answered, and every app over the 10 ms target named. Its
  driver is tested against a stand-in Makiniri, every file at 100%. It
  moves the owner's windows, so it is run by hand on the test machine,
  never by CI (AGENTS.md rule 1).
- The per-kind baseline (lift 6), two runs, in
  `docs/research/interaction-latency.md`: kitty, Chrome, Safari,
  VS Code, Finder and System Settings; no refusal or timeout in 6,543
  writes and moves. Moves are within 10 ms at p95 for kitty, VS Code
  and Finder; Chrome takes 13 to 18 ms, Safari 13 to 14, System
  Settings 29 to 30, the apps' own time, off the main thread. Not
  measured: Qt (the one installed is the owner's password manager,
  left alone) and Java (none installed).
- The probe was checked before it was trusted: looking every 2 ms held
  the window server up for half a second now and then (13 of 122
  kitty waits, against 0 of 142 at 20 ms), and an ordinary timer was
  put off by up to half a second in a background app. Both are fixed
  and recorded in the study.
- Found on the way, item 13 below: a window macOS keeps back from a
  display's edge is put back with a whole frame, a resize to its own
  size, each time the layout plans it there again, and can never land.

Gate tonight, this Mac: `make check` passed ("xtask ci: all gates passed"): 192 Rust tests and 245 Swift tests, every file at 100% coverage in both, engine p95 1.9 µs at 200 windows. Its first two runs failed on three Swift coverage regions the new code left untested (a window server that gives no list, and the superseded-wait lines); each now has a test. `make perf` has not yet been run against the committed `.perf-budgets`: they come from the two baseline runs, and its first run against them is the owner's.

**Left to Do.** Every remaining functionality and lift for 0.0.1, with
who can do it:

| # | Left | Lifts | Who |
| --- | --- | --- | --- |
| 1 | Done: the fuzz fix (`4112998`) and the Desktop fixes (`9ae7724`) pushed signed; PR #5's CI green on all eight checks at `ec86eac`, ClusterFuzzLite included (run 50637325312, 2026-12-20) | Verification | done |
| 2 | Done (`9ae7724`): randomised Desktop switches, opens, closes, focus and display changes, 400 seeds of 160 steps in the gate (4,000 by hand); no window lost or doubled, a Desktop comes back with every frame and its focus. It found three model bugs and an ordering bug in the app, each fixed and shown failing first | Verification, Architecture | done |
| 3 | The display transaction run on a real second display (D15) | Architecture 8 | owner: a second display |
| 4 | Partial: real-app latency for one app per kind, held by `make perf` (2026-12-20, late night, above); a Qt and a Java app, the same figures on two consecutive candidates, and the keyboard-only walk (`docs/research/keyboard-walkthrough.md`) | Performance 8, Product | owner |
| 5 | The overnight soak on the release build | Verification 8 | owner: one night on this Mac |
| 6 | A pilot: five people try, find, undo and leave within five minutes | Product 8 | owner: recruiting |
| 7 | The update signing key (`makiniri-update keygen`), then the release pipeline's secrets and provenance (D26) | Security 8, C4 | owner |
| 8 | The manual on makiniri.com (Workers static assets) | C2 8 | owner: a Cloudflare token; then code |
| 9 | A fresh-account install, update and uninstall | C3, C5 8 | owner: a fresh account |
| 10 | Done, the answer is no: a sandboxed app cannot move other apps' windows on 27.3. The same probe code, granted "Control Your Entire Mac and All Apps" and trusted, was refused reading a fixture's windows (-25204) when sandboxed and moved it to 300, 200 when not (2026-12-20, `/tmp/makiniri/sandbox-probe/`). Ad-hoc signed; the sandbox profile does not depend on the signing identity (Inferred). It also found that 27.3 renamed the permission list (fixed, `8e9b334`). D32 leaves the App Store out | Product | done |
| 11 | 27.3 comparison (P0.11) and the trademark search (P0.5) | Security, C7 | owner |
| 12 | The gate's Swift coverage twice missed `Control.admitted`'s nil branch, which a test calls, and passed on rerun. Cause (Inferred): plain coverage counters lose increments when that function runs on several threads in parallel tests; the gate now counts atomically (`-instrprof-atomic-counter-update-all`). A second cause, Verified 2026-12-20: `aStreamThatCannotTakeItsFirstLineIsClosed` passed before Makiniri served its request, so `Control.swift:100` sometimes ran after the count; it now waits for the close, and fails without it. Done when the gate has held for a week of runs | Verification | code done; watching |
| 13 | Open: a window macOS keeps back from a display's edge (planned at x 1408, held at 1368) is put back (`snap`) with a whole frame each time the layout plans it there, a resize to its own size that cannot land (17 of 90 kitty writes in one debug run, `docs/research/interaction-latency.md`). Done when a snap whose size is right is a move and a frame macOS clamps at an edge is not put back, each with a test that fails today; `Tiler.swift` is at SwiftLint's 500 lines, so it splits first | Performance | code |

Not possible, and recorded so nobody tries again: hiding other apps'
title bars needs private SkyLight calls with SIP off (D3); no public
setting for Liquid Glass exists, so the ring follows the accent and
appearance instead.

Earlier status, one line a day:

- 2026-12-20, night: the glide sends a size only when it changes and
  writes off the main thread, measured on kitty and System Settings;
  D33 merges 0.0.1.
- 2026-12-20, evening: niri's keys with Option-Command as Mod and every
  shortcut editable; Settings without a config file; the in-house
  updater; the focus ring following the accent; Report a Problem; the
  fuzz fix; re-scored 6.6.
- 2026-12-20, morning: the config file in niri's format, `Makiniri msg`, window
  rules, named workspaces, binds, the workspace indicator, the scratchpad
  and hot corners; re-scored 6.4.
- 2026-12-19: one action registry; the reducer and the display
  transaction (D29); the bounded AX executor; process-aware identity;
  P0.6 parking (D28); nine more niri actions; the beonux icons; the
  release pipeline (D26), waiting for the owner's secrets.
- 2026-12-18: 0.0.1 released (source only); the recovery journal and
  its menu (P1.14); CodeQL; niri's column actions, tabbed columns,
  height presets and a first overview; 0.0.1 and 0.0.2 notarised.
- 2026-12-17: the owner ran the alpha on their own apps; every chord
  moved to Option-Command (D21).
- 2026-12-16: the second review's go for 0.0.1; the gate, signed host,
  fixture apps and strip preview.

| Measure | Value | How It Was Measured |
| --- | --- | --- |
| Release | 0.0.1, a source release (`v0.0.1`, signed tag, source tarball) | GitHub release, 2026-12-18 |
| Gate | `make check` passes | run at `0c43253`, 2026-12-20 |
| Tests | 176 Rust (the crates and `xtask`), 234 Swift, all passing | `make check`, 2026-12-20 |
| Rust coverage | 100% of regions, functions and lines in every file but the gate's driver | `cargo xtask coverage`, in CI |
| Swift coverage | 100% of regions, functions and lines, executables included, no exemption | `cargo xtask swift` at `0c43253`, 2026-12-20 |
| Engine speed | p95 1.8 µs at 200 windows locally on 2026-12-20 (2.3 µs on 2026-12-18 and 5.9 µs before its speed-up); CI's runners have measured 1.3 to 3.6 times this Mac's figure (up to 21 µs before the speed-up), and the gate is now 12 µs (over sixteen times under the plan's 0.2 ms) | `cargo xtask bench`, median of five runs |
| Fuzzing | ClusterFuzzLite on PR #5 found a display-change bug (2026-12-20), fixed with its input kept as a seed; 288,701 local runs after the fix, nothing found; earlier 1.57 million runs | `cargo fuzz`, `.github/workflows/fuzz.yml` |
| CI on the release PR | 4 of 4 jobs pass on `aad0f1f` (gate 4 min 10 s on `macos-26`), after a width test that failed on the runner's macOS 26.7.3 was moved off the screen edge and every test wait was bounded | PR #1, 2026-12-18 |
| Open alerts, issues, PRs | 0 Dependabot alerts, 0 issues, 1 PR (#5, the 0.0.1 release PR; #4 closed by the rename); CodeQL on every PR from #4 on (ADR 0002) | `gh api`, 2026-12-18 |
| Third-party runtime packages | 0 | `.dependency-baseline`; `Package.swift` declares none |
| Standards | v0.0.25, the latest (2026-12-19): the bench judges its fastest run after a warm-up, and the plans index drops two repositories that left GitHub; neither touches this repository. v0.0.24 (2026-12-18): websites on Workers only, and release notes checksum every asset, `SHA256SUMS` included (applies to the 0.0.2 notes and the C2 manual) | `cargo xtask standards` |
| Current macOS | 27.3 (26C62) offered; this machine runs 27.2.1 (26B131) | `softwareupdate --list`, `sw_vers` |
| 27.2.1 baseline | without a grant, all 5 apps `denied`, AXError -25211 | `docs/research/baseline/27.2.1-26B131-launchservices.txt` |
| Dev machine | MacBook Neo (`Mac17,5`), A18 Pro, Xcode 27.3, Swift 6.4.4, rustc 1.100.0 | `system_profiler`, `xcodebuild -version` |

| Item | State | Evidence | What Is Left |
| --- | --- | --- | --- |
| P0.1 Repository bootstrap | Partial | gate passes locally and in CI; public at `sebastienrousseau/makiniri`, release PR #1; signed host; ADR 0001; CodeQL code scanning for Rust, Swift and workflows (ADR 0002, 2026-12-18) | 27.2.1 baseline with a grant; 27.3 comparison (P0.11) |
| P0.4 Private API inventory (read-only) | Partial | lookup without calls; build without private symbols passes | per-build verification arrives with first use |
| P0.5 Name, licence and provenance | Partial | `LICENSE`, `PROVENANCE.md`, `THIRD_PARTY_NOTICES.md` | trademark search; note to niri maintainers |
| P0.7 Fixture apps | Done | four apps, socket protocol, driver moved both live; `stall <ms>` (delayed replies) refuses AX writes in a window test; on 2026-12-18 `reject on` makes the driver's move and its new `width` command fail with AXError -25200 and leave the frame unchanged, and `minwidth`/`maxwidth` hold a driver resize to the limits (each test seen failing before its control existed; on 2026-12-18 `key` says whether the fixture app holds the keyboard and which window is key, as the app itself sees it) | none for 0.0.2. Done 2026-12-19: `late <ms>`, `step <pt>`, `nokey`, `sheet`, `redraw <ms>` and `confidential`, each with a self-test through the socket (the driver where a window moves) seen failing without its override; the sheet test pins that macOS keeps a sheet out of an app's AX windows |
| P0.9 OmniWM and Nehir study (documents) | Partial | `docs/research/omniwm.md` at OmniWM `40f96d9`, Nehir `4c7c391` | review by the maintainer; 11 open questions for P0.10 |
| P1.1 Layout model (strip preview) | Partial | `crates/makiniri-layout`: displays and workspaces (D22) over strips, stacked columns (D20), quarter and fixed widths, row heights; on 2026-12-18 niri's center-column, focus and move to first and last column, width steps of a tenth, workspaces by number (Control-Option-Command-1 to 9) tabbed columns (Option-Command-\\, the hidden tabs parked as hidden workspaces are, with niri's tab indicator) and window height presets (Option-Command-Shift-Up and Down), each test seen failing first; 45 tests; `makiniri-strip-preview` arranges four fixture apps with Option-Command shortcuts; focus, move, width cycling and restore on quit checked live by the owner on 2026-12-16 | property tests against a reference model (named workspaces done 2026-12-20) |
| P1.4, P1.8, P1.14 alpha slices (D17) | Partial | Tiling in Makiniri.app (menu and `--tile`): AX executor for real windows, standard-window filter, restore on Stop Tiling, quit, Control-C and error, Rescue Windows; 10 tests, 5 of them window tests on fixtures, plus the menu test; Swift coverage 100%; run on the owner's apps 2026-12-17 | a longer run on real apps; effects carrying session, window generation and display epoch (P1.4 proper); a run on real second displays (D15); the queue wait reported (`--latency`) and the rest of F29's responses per result (review p. 9); the mouse drag, recovery and teardown writes still run on the main thread (each with its own bound; the glide's moved to the executor on 2026-12-20). Later on 2026-12-19 the layout's frame writes, parking moves and focus raises go through a bounded executor off the main actor: one write at a time per app, the app served longest ago next, one slot of four kept for focus and recovery, a newer frame replacing one not started; a busy write is written again next poll, read-backs carry the revision the window's last answered write carried out, and macOS's focus report waits for a raise to be answered (11 tests; each rule shown failing: a key with one app stalled took 0.255 s, a stale read past the 1 s settle was taken as the person's, a busy resize was never resent, a glide dropped the focus raise). Earlier on 2026-12-19 every window handle carries the 0.25 s timeout where it is acquired (listed, under the pointer, focused), since an app's timeout does not reach its windows: a busy app held a write for 1.5 s on the main thread (F30, shown failing for each of the three); a write says done, busy, gone or refused, and a busy move is not followed by a resize (shown failing). Frames read back carry the plan revision they answer, and one older than the window's plan is never judged (048183c; both model tests failed before, and 6 checks fail with Swift's stamp left stale). On 2026-12-19 one action registry generates the protocol's dispatch, `--help` and `docs/PARITY.md` (drift and unknown keys fail the gate), and the model judges each frame read back (wait, keep, or put back once; F18 shown failing before, 349 pt off). On 2026-12-18 each tiled window's close is followed by notification, so a background close is let go within 0.5 s (test seen failing with notifications off), and the poll became a 2 s backstop |
| First-run slices (D18) | Partial | glide (0.16 s, ends at once past 50 ms a step), focus ring, strip menu-bar icon, Option-Command swipe, full width, instant refresh on app switch, welcome and key guide; checked on fixtures and synthetic events, the instant refresh shown to fail without its observers | the owner's run; AX notifications for new windows; the items' full contracts |
| Honouring the person (D19) | Partial | the focus is read from the app in front (never Makiniri), and the focused column's app is brought forward by cooperative activation (Makiniri activates, then yields to it), as macOS refuses a background app's `activate()` and, once the person is using the front app, Launch Services too (2026-12-17, shown failing 3 of 3 with kitty in front, passing after); AX notifications tile a new window in under 0.35 s (shown to fail without them); dragged and refused widths are kept and neighbours move; quarter widths; each fix shown to fail its test when undone | the owner's run; stacked columns, floating, fullscreen and minimise keys |
| P2.3 Overview (first slice, brought forward) | Partial | Option-Command-` lists every workspace's columns as app names and icons, no capture and no titles; a click focuses the window and shows its workspace (window test: fails with the pick disabled, passes with it), 2026-12-18 | live previews for eligible surfaces (keyboard navigation inside the overview done 2026-12-20) |
| Stacks, floating and mouse (D20) | Partial | Option-Command-drag moves a column along the strip (one place per neighbour's middle passed, measured from the strip's edge so the camera cannot carry it on) and Option-Command-Shift-drag sets its width; other windows move and resize freely; a column held at a screen edge travels a place every 0.3 s, the pointer then holding its middle (shown to bounce back without that); stacked rows take their own heights, by drag or by a window's own edge, every row kept at least a point tall; the tap claims only Option-Command clicks, defers every AX call to the run loop, re-enables after a timeout, and finds the window under the pointer from the window server, never Makiniri's own ring or guide; the model stacks windows in a column (niri's consume-or-expel, focus up and down, equal heights, never under a point tall); a window floats back to where it was and tiles again; an app on the "Always Float" list is never tiled, remembered across launches; each floating guard shown to fail its test when removed | the owner's run; floats kept above the strip |
| P1.14 Recovery journal (0.0.2) | Partial | `Journal.swift`, `Recovery.swift`: written before every move (never per animation frame), atomic replacement with the previous generation kept, schema version, a private 0700 folder; an `flock` held for the session refuses a second tiler and is released by the system if Makiniri dies; Start Tiling and Rescue Windows put back each window certain to be the one (same process and app, where it was left; never by title) and list the rest with a reason, then bring them on screen. Tests: a tiler killed with SIGKILL is undone by the next `--rescue`; an unwritable journal moves nothing; damaged, newer-schema and doubled journals; ambiguous and reused-pid matches; each recovery test seen failing with recovery switched off, 2026-12-18. Same day: `undo` (32 layout changes, flat snapshots so the engine budget holds) and `bring` in the Rust model; Pause, Undo Layout, Release All Windows, Find Window and Which Window Was It? in the menu (`RecoveryMenu.swift`), tested on fixtures and seen failing with each switched off | last arrangement after a display loss |
| P1.10 Onboarding and capabilities (0.0.2) | Partial | While tiling, the menu's Apps in This Layout says, per app, whether it is managed (with its window count), floats by the person's choice, or is outside the layout because its windows cannot be moved, macOS does not let Makiniri control it, or it is not answering; a timeout is never read as a refusal. Read only when the menu opens, never on a timer. Fixture test with one app refusing writes and one stalled; shown failing with the read stubbed. A tiled window that stays on screen but stops taking moves leaves the layout where it is, and the menu says "Management paused for" its app once; a minimised window leaves without a notice; shown failing without the check, 2026-12-18 | the rest of the first five minutes: a screen-reader check on the owner's Mac; the fresh-account run (review p. 26); the keyboard-only walk (`docs/research/keyboard-walkthrough.md`, the owner). Done 2026-12-19: the mock preview, five mock windows in the welcome laid out by the real model, moved by Previous, Next and the arrow keys (Shift moves the column), its place read by VoiceOver, no prompt, its model stopped when the welcome closes (each test seen failing: focus not drawn apart, place not refreshed, Shift ignored, preview left out, model kept after closing, a parked column shifting the focus); the trial, Try Layout With and Tile Every App (fixture test fails with the scope filter off, and with the discovery not widened); the position indicator on the menu-bar icon, for VoiceOver and on hover (fails with the app name left out); the before-and-after line (fails with the chosen windows not counted); the separate-Spaces line; Open at Login, off until ticked |
| P1.12 Distribution (0.0.2) | Partial | `make install` and `make uninstall` (uninstall refuses while a journal holds windows not yet put back); `cargo xtask sbom` writes an SPDX 2.3 bill of materials with no new tool; from a clean commit `scripts/bundle.sh` writes `build/dist/`: app zip, Corresponding Source, SBOM and `SHA256SUMS`, all verified, 2026-12-18. Same day, by the owner with `notarytool`: 0.0.2 (from `d10a3c9`) and 0.0.1 (rebuilt from the signed `v0.0.1` tag) both Accepted, stapled, and accepted by Gatekeeper as "Notarized Developer ID" after a quarantined unzip | the release pipeline (notarising is still a handover script); a fresh-account install and uninstall. Done the same day at the owner's request: the notarised 0.0.1 app attached to its release, with its checksum in the notes, and downloaded from GitHub it passes Gatekeeper |
| P1.13 Gate homes and metrics (0.0.2) | Partial | Idle cost is gated: `Makiniri --tile` on two fixture windows uses 0.2% of a core and 48 MB resident over six idle seconds (instrumented debug build, `make check` on this Mac, 2026-12-18), against a budget of 2% and 200 MB; a 5 ms poll (9.9%) fails it, seen | AX latency on real apps and the release build (P0.2; the fixture stage is gated since 2026-12-18; `Makiniri --tile --latency` prints per-app write times for the owner's run, 2026-12-19); the trigger table for long runs; release-build figures |
| P1.17 Privacy and presentation mode (0.0.2) | Partial | Makiniri reads no window title anywhere (rule 5, `cargo xtask source`). On 2026-12-18 **Presentation Mode**, one menu switch remembered across launches, makes the overview show icons only, so no app name is drawn on screen; VoiceOver labels still name each overview button, and the focus ring and tab bars are hidden from VoiceOver. Reduce Motion skips the glide, read at every move. Each test seen failing first (`OverviewTests`, `HostTests`, `MotionTests`) | The synthetic-marker test across proxies, traces and exports; clearing cached surfaces on lock and user switch (Makiniri keeps none today); `makiniri presentation on|off` (the setting is `defaults write com.sebastienrousseau.makiniri presenting -bool YES` until a CLI exists) |
| P1.11 Observation and replay (0.0.2) | Partial | A window missing from one listing is kept, with its id and where it goes back to; it is let go when seen gone (its app quit, its element dead, or no longer tileable) or after three listings in a row (`Tiler.patience`); a read that times out counts as no evidence. Shown failing first: one missed listing re-tiled the window with a new id and lost its original. `makiniri-strip --record FILE` writes each command the app sends, and `Makiniri --tile --record FILE` passes it on; `--replay FILE` gives the same replies byte for byte; `tests/traces/` is a corpus the gate replays (a changed reply fails it, seen), 2026-12-18. A window on another macOS Desktop is set aside with its place kept (`away`), at once on a Desktop switch, never moved while away, and put back in its column (`back`) when its Desktop shows again; before, it was let go after three listings and the layout lost (the owner's report, 2026-12-18) | observation replay: recording AX reads and notifications, not only model commands; a minimised failure trace from the owner's run |
| P0.11 27.2.1 to 27.3 comparison | Next | 27.2.1 recorded without a grant | grant, backup, upgrade, rerun, fresh account |

**Next:** PR #5's merge once the coverage fix is pushed and green,
item 13 (code), then the owner's items in this order: the signing key
(7), the second display (3), a Qt and a Java app and the keyboard walk
(4), the overnight soak (5).

### Earlier Status

- 2026-12-18 (plan 3): P1.14 recovery journal and controls, P1.4 notifications, CodeQL, the D24 latency gate; re-scored 5.6 and 6.8 at `ea5d068`.
- 2026-12-16 (plan 3): 0.0.1 gate, host, fixtures, strip preview, fuzzing and Rust coverage; Swift at 60% coverage, executables unmeasured.
- 2026-12-16 (plan 2): design review absorbed; recovery-first scope; six internal builds.
- 2026-12-16 (plan 1): research done, decisions D1 to D4 made, domains bought; plan committed as `54a962f`.

## 2. Decisions

### Open

| ID | Question | Options | Recommendation | Blocks |
| --- | --- | --- | --- | --- |
| D6 | Port niri code or write fresh? | port; fresh; mix | **Write the model fresh; port a small pure algorithm only when it buys behavioural fidelity**, with source path, commit and changes recorded. Compare command traces with niri's expected results and document intended differences | P1.1 |
| D7 | Config grammar | native KDL v2; niri-compatible KDL v1; TOML | **Versioned native KDL v2 plus a tested, non-executing niri import subset.** KDL v2 writes booleans as `#true` while niri writes `true` (F15), so paste-compatibility is not offered. The importer gives a line-by-line report and never runs spawn, environment or include | P1.3, P1.19 |
| D9 | Plugin runtime | none; JavaScriptCore; Luau; WASM | **None for the public pilot.** A script runtime gives no resource or authority boundary (F38). Revisit only when declarative widgets plus bounded IPC cannot express a real extension | P2.14 |
| D16 | Share primitives with SwiftCore? | depend on SwiftCore (first-party, Apache-2.0 OR MIT); copy nothing; contribute back only | **Depend on SwiftCore only when a release needs a type it has, pinned by commit, and first add a monotonic clock to SwiftCore** (F54). Candidates: `VersionedEnvelope` for the recovery journal (P1.14), `BackoffSchedule` for event-tap retry (P1.5), `RingBuffer` and `StateDigest` for traces and replay (P1.11), `SeededRandomNumberGenerator` for randomised study order (P0.2). To contribute: a bounded line socket (`FixtureKit/LineSocket.swift`) and a monotonic deadline. D13 covers third-party code; this records that SwiftCore counts as first-party | P1.5, P1.11, P1.14 |
| D12 | Funding | sponsors and support; none | **One donation channel when eligible; offer support only after measuring demand** (protects the sole maintainer's compatibility budget) | none |

### Made

| ID | Decision | Date | Effect on the Plan |
| --- | --- | --- | --- |
| D33 | Release PR #5 merges now, superseding D25: the owner, 2026-12-20, "merge PR #5", with Engineering at 6.6 and the Repository Standard at 6.9, Performance at 5 the lowest. 8 in every category stays the target for the next version, not a merge condition | 2026-12-20 | `feat/v0.0.1` is merged into `main` once its CI passes on the signed commits; "Left to Do" items 3 to 9 and 11 carry on for the next version, on `feat/v0.0.2`; tagging, notarising and publishing 0.0.1 stay the owner's |
| D32 | 0.0.1 is not in the App Store and amends D31: it ships on GitHub signed with Developer ID, notarised, with the in-house updater. The App Store requires the App Sandbox, and on macOS 27.3 a sandboxed app granted control is refused other apps' windows ("Left to Do", item 10). The code for an App Store copy (an Info.plist key that hid the updater) is removed. Revisit if Apple adds a sandbox entitlement for window control (the owner, 2026-12-20: "you have to fix D31") | 2026-12-20 | DEVELOPMENT, the changelog, the updater and this plan say so; 0.0.1 is still the first release anywhere |
| D31 | The release is 0.0.1 and supersedes D30: the first version released anywhere (the App Store left out by D32), so the source-only 0.0.1 pre-release of 2026-12-18 and its tag were deleted (the commit stays in history, `62e18ff`) and every 0.0.2 target in this plan now means 0.0.1; the branch became `feat/v0.0.1` and the release PR #5 (the owner, 2026-12-20: "the release MUST be v0.0.1 this is the first version that will be released in the Apple AppStore and everywhere else") | 2026-12-20 | Cargo, CITATION, the changelog and README say 0.0.1; D23 and D25 apply to 0.0.1; the logo's published file name keeps 0.0.2, as published images are immutable |
| D30 | Superseded by D31. 0.0.1 stays as shipped and 0.0.2 keeps its number; the v0.0.1 GitHub release is marked a pre-release, so 0.0.2 is the first release GitHub shows as Latest (the owner, 2026-12-19: "keep 0.0.2 and mark v0.0.1 as a pre-release"). Moving the v0.0.1 tag onto this work was declined: a published tag keeps its commit (AGENTS.md section 3), and two notarised builds would share one version | 2026-12-19 | None on the items: D23 already makes 0.0.2 the first public release. Done 2026-12-19 by the owner's script: `gh release view v0.0.1` shows it a pre-release, not a draft, titled "makiniri 0.0.1"; the signed tag still points at `62e18ff` |
| D29 | P1.16's first slice, at the owner's request (2026-12-19: "continue with the P1.4 reducer next and the display transaction (F19)"): one `displays` step names every display by the system's number for it (`NSScreenNumber`); a display kept keeps its workspaces, one gone lends its non-empty workspaces to the first display, unshown, until it returns, and the step re-plans every window at a new revision (the display epoch). Swift waits 0.5 s for the displays to stay put, drops any glide, and places every window at once; it restarts tiling only if the model refuses | 2026-12-19 | Overrides D22's "a display change forgets the workspaces". Simpler than P1.16's design: a lent workspace always goes home, even if the person changed it while it was lent; mirrors are not collapsed; matching is by display number alone, which may change when a display returns through another port; no Undo is offered. Each stays open in P1.16 |
| D28 | P0.6's first slice, at the owner's request (2026-12-19: "yes implement P0.6 parking"): a column wholly more than a screen beyond either edge of its display is parked in the corner hidden workspaces already use, and named hidden once, when it is parked; a window within a screen of the edge keeps its frame, so it glides in and out of view | 2026-12-19 | Before, every command re-sent a frame for every window and Swift moved each off-screen one over AX, to where macOS clamps it anyway. The engine's p95 at 200 windows falls from 3.9 to 2.1 µs on this Mac, after two CI runs measured 12.7 and 12.5 µs against the 12 µs budget on unchanged engine code (run 50475862859). Replies carry `column INDEX COUNT`, so the menu bar still counts every column. P0.6's pixel, input and recovery gates and the topology matrix stay open |
| D27 | D8 amended (the owner, 2026-12-19): Swift and Rust keep talking over the line protocol to a separate `makiniri-strip` process; no C ABI. The protocol carries what D8's contract asked for: plan revisions with stamped read-backs (P1.4, F18), an action registry, replay and fuzzing; a crash in the model cannot take the app with it, and the workspace keeps `unsafe_code = "forbid"` | 2026-12-19 | `makiniri-ffi` is cut. P1.4's bridge is the protocol: versioned by its commands and replies, held by the replay corpus, the fuzz target and the exact-reply tests. Revisit only if a measured round trip, not the model, misses a budget |
| D26 | The release pipeline (C4) and provenance (C7): the maintainer approved `actions/attest-build-provenance` by name and a release workflow under `.github/workflows`, for the release pipeline and the documentation deploy (2026-12-19: "approved") | 2026-12-19 | `.github/workflows/release.yml` and `scripts/notarise.sh`; the dry run and the secrets are the owner's (`/tmp/makiniri/release-pipeline.sh`); the documentation deploy still needs its deploy tool approved by name |
| D25 | Superseded by D33. 0.0.2 (0.0.1 since D31) is not merged until every category of both scorecards (section 5) is at 8 or more (the owner, 2026-12-19: "this release cannot be merged until all is at 8/10 in all categories") | 2026-12-19 | PR #4 stays open while any category is under 8, whatever CI shows; the items each category needs, and who carries them, are in section 5's "Release 0.0.1 Scorecard" |
| D24 | The window gates on a shared CI runner: the 10 ms latency budget is held on named hardware only (`Mac17,5`, this Mac); elsewhere every attempt still runs, is counted and printed. The exposed-content probe allows the system's 1-point jitter | 2026-12-18 | `LatencyTests.qualifiedHardware`; `ReleaseStopTests.exposed`. Both still fail here on a regression (15 ms per move; parking 200 points high), seen before commit. A qualified machine is added by name, with its own run |
| D1 | Licence: fully open, GPL-3.0 (variant in D5) | 2026-12-16 | No paid tier inside the product; provenance inventory in P0.5 |
| D2 | Pure-Rust core plus a Swift platform layer and shell; Go rejected | 2026-12-16 | Rust owns layout, placement policy, focus intent and revisions; Swift owns AX handles, event sources, permission UI, display conversion and overlays (P1.4) |
| D3 | SIP stays on; native Space mutation out of scope | 2026-12-16 | A private-symbols-off build runs in CI; features that need a private call are off when it is unavailable (P0.4). D3 does not rest on F2 being universal |
| D4 | Name Makiniri; makiniri.com and makiniri.app bought | 2026-12-16 | Kept provisionally until name diligence (P0.5) is done; original artwork only |
| D13 | Zero third-party runtime dependencies stays (`~/Code/AGENTS.md` §11) | 2026-12-16 | In-house KDL v2 parser and JSON codec, priced in P1.3 and P1.9; window matching uses exact and bounded wildcard patterns, no regex engine, until a need is proven (F37). Reviewed tools may serve as development-only differential oracles if the owner approves each by name |
| D5 | GPL-3.0-or-later, matching niri's `Cargo.toml`; SPDX headers, `LICENSE`, `PROVENANCE.md` and `THIRD_PARTY_NOTICES.md` from the first commit | 2026-12-16 | P0.5 provenance check; Corresponding Source beside every binary (P1.12) |
| D10 | The repository lives under the owner's personal account, `sebastienrousseau/makiniri`, as one monorepo (changed from a dedicated organisation on 2026-12-16, by the owner, before the organisation was created). A transfer to an organisation stays possible later; GitHub redirects the old URLs | 2026-12-16 | No organisation to create; the repository name was free on 2026-12-16 |
| D11 | Apple silicon. 27.3 (26C62) primary; 27.2.1 (26B131) baseline and upgrade path; 26.x after core stability; later builds and betas need explicit qualification; no Intel. Deployment target (26.0) is separate from support | 2026-12-16 | `docs/POLICIES.md`; P0.11 |
| D15 | A second test Mac with measured 120 Hz and three displays (a 14-inch MacBook Pro M4 or equivalent), isolated from signing. Access is enough; it must not block 0.0.1. Display matrix: one 60 Hz, one 120 Hz, mixed 60 and 120 Hz, three horizontal, portrait and landscape, mixed scaling, external above and below, dock, undock and clamshell | 2026-12-16 | P0.2, P0.3, P0.6, P0.10 |
| D14 | The shell is a committed phase, gated by an entry condition, not an option list | 2026-12-16 | Shell work (P2.8 to P2.13) starts after two consecutive qualified candidates, a passed recovery study and capacity for app quirks; the shell restarts independently of the window manager and is off during soaks (F44) |
| D17 | 0.0.1 ships a working alpha that tiles real windows on the main display, so contributors can try Makiniri from the first release (the owner, to attract contributors early). Tiling runs in Makiniri.app itself, from its menu, so 0.0.1 is one product under one name (the owner, 2026-12-17). It moves nothing until the person chooses Start Tiling, and `Makiniri --report` moves nothing, so P0.11 still compares a run that writes nothing | 2026-12-17 | Overrides the second review's "no production window manipulation in 0.0.1". First slices of P1.4 (AX executor), P1.5 (fixed Carbon shortcuts), P1.8 (standard, movable, resizable windows only) and P1.14 (restore on quit, Control-C and error; `--rescue`) move into 0.0.1. Polling at 2 Hz stands in for AX notifications until P1.4 |
| D18 | 0.0.1 feels like niri on first run (the owner, 2026-12-17: "a whoah factor"). First slices move in: a simple AX glide (P1.2; not the capture handoff P0.3 studies), a focus ring of Makiniri's own (P2.7), the strip as the menu-bar icon (P2.8), a Option-Command sideways swipe read by a global scroll monitor that consumes nothing (P0.8, P2.2), full width (P1.1), refresh on app switch, launch and quit (P1.4), and a welcome window with a key guide (P1.10, P2.10) | 2026-12-17 | Each slice is the smallest that a person sees; the items' full contracts and decision records stay open. In-app new windows still wait for the 0.5 s poll until AX notifications (P1.4) |
| D19 | What the person does wins (the owner, 2026-12-17: "resizing and focussed are not honoured"): the focused window, a new window, a dragged or refused width. Focus comes from the frontmost app; raising activates Makiniri and yields to the window's app; per-app AX observers replace waiting for the poll (P1.4) | 2026-12-17 | Shade, sticky windows across Spaces and native per-Space tiling need private API or SIP off, so they stay out (P0 rules). Mouse-modifier move and resize needs an event tap, against P1.5, and waits for the owner |
| D22 | Workspaces and every display, a first slice of P1.18 and P1.16 brought forward at the owner's request (2026-12-17): niri's dynamic workspaces per display, hidden windows parked in a corner no other display shows (as AeroSpace documents), focus that runs on past a strip's end to the next display, and a full retile when displays change | 2026-12-17 | Tested on fixture windows with two halves of one screen standing in for two displays: no second display was attached, so a real one is unverified (D15). A display change forgets the workspaces; keeping them home on reconnect stays P1.16 (D29 keeps them since 2026-12-19). Named workspaces and the overview are not in it |
| D23 | 0.0.2 is the first public release, held to the whole of section 10: the Definition of Done and every row of the release-decision table, Publish included (the owner, 2026-12-18: "this version must be production ready"). 0.0.1 is finished, merged and tagged first; 0.0.2 work starts on `feat/v0.0.2` after the tag. The arrow chords stay on Option-Command: Command-arrows would take every app's line and document jumps while tiling (the owner, 2026-12-18) | 2026-12-18 | The public candidate moves from 0.0.7 to 0.0.20 to 0.0.2, and the items its gate needs move with it (release map); the later rows are re-planned once 0.0.2 ships. Items only the owner can carry (notarisation credentials, the second test Mac under D15, the 27.3 upgrade, live competitor runs, the pilot) block the tag, not the work; until they are done 0.0.2 cannot ship |
| D21 | Every chord on Option-Command, at the owner's request (2026-12-17); the owner also had macOS's window tiling shortcuts (system shortcuts 240 to 247) turned off, which held Option-Command and the arrows | 2026-12-17 | A scan of the running apps' menus and the system shortcuts found no other clash among those apps; known defaults elsewhere still clash while tiling (browser and VS Code tab switching on Left/Right, VS Code and Xcode on Up/Down, brackets, Return and /) |
| D20 | Stacked columns and floating windows next (the owner, 2026-12-17), then mouse-modifier move and resize, which the owner accepted although it needs an event tap and the Input Monitoring grant; it lands with P1.5's tap-loss recovery and accessibility chords | 2026-12-17 | A floating window keeps macOS's own stacking: Makiniri does not hold it above tiled windows, which needs private API. Floating exceptions are per app (bundle ID); per-window rules wait for P1.8 |

## 3. Snapshot

**What it does.** Makiniri is a window manager and desktop shell for macOS
that gives each display niri's model:
- An infinite horizontal strip of columns, each holding one or more windows.
- Dynamic workspaces stacked vertically.

Opening a window never resizes another one, and the focused window keeps its
on-screen position when columns change around it. The first release is built
around recovery:
- Every window Makiniri moves can be found and brought back.
- Focus is shown only once it is confirmed.
- Partial permissions narrow what Makiniri manages instead of breaking it.

**Stack.**
- `core/`: a Cargo workspace (Rust 2024, MSRV set at P0.1) with these crates:
  - `makiniri-layout`: the model and the reducer.
  - `makiniri-anim`: springs and the clock.
  - `makiniri-config`: in-house KDL v2 and the schema.
  - `makiniri-ipc`: in-house JSON and the protocol.
  - `makiniri-rules`: disposition and quirks.
  - `makiniri-cli`.
- `app/`: a Swift 6 host with `MakiniriPlatform`, `MakiniriOverlay` and `MakiniriShell`.
- `fixtures/`: test apps.
- `site/`: makiniri.com on Cloudflare Workers static assets.

No code yet. No third-party runtime dependencies (D13).

**Family.** makiniri only; a tap repository is added if the Homebrew cask is
not accepted centrally (P1.12).

**The plan.** Version 1 (2026-12-16) was reviewed the same day. Nothing is
shipped. This version keeps the scrolling model, the Rust and Swift split, SIP
on, and the zero-dependency policy. It reorders delivery around recovery and
focus.

### Drift Between the Plan and the Code

This section does not apply: there is no code yet.

## 4. Commercial Lens

| Pillar | Answer |
| --- | --- |
| What | A scrolling window manager people leave running during a presentation, a deadline and a change of desk. The claim to earn: "scroll through your work, find any managed window and undo an arrangement without losing your place", qualified by tested OS builds, permissions and display setups. Fully GPL; no paid tier inside the product |
| Why us | Rust and Swift depth across the portfolio, a supply-chain discipline (zero third-party runtime dependencies, signed releases, provenance), and release tooling already in place |
| Why now | niri set the model (26.04, 2026-04-25); DMS made "niri plus a shell" a known pairing (2.0, 2026-10-20). macOS 27.3 (released 2026-12-14) adds per-app control (Ask First, At Any Time), which existing managers do not yet model as a partial capability (F16) |
| Why this investment | The first six builds each answer one decision with evidence before the next is funded; motion and parking can fail without sinking the product, because immediate placement is the baseline |
| Expected returns | Adoption first, measured by a recruited pilot (10 of 12 succeed within five minutes, zero high-harm incidents) and seven-day retention, not stars. Stars and installs count as discovery signals only. Revenue from one donation channel, and later support |

**Not in scope commercially:** telemetry, feature gating, paid builds of GPL
code, a SIP-off tier, background network requests without a disclosed policy.

### The 2027 Horizon

- **Per-app control in 27.3.** The settings pane once called Device Control
  and Data Access is now split, and users can grant control app by app
  (review sources 01 to 04, Claimed). Makiniri models control per operation
  and per target (P1.10).
- **Apple keeps closing private routes.** One family of bridged Space
  operations is restricted on 27.3 (F2). Every private surface needs a
  baseline that works without it (P0.4).
- **TCC churn.** The Screen Recording prompt failure reported on 27.3 beta 2
  was reported fixed in beta 3 (review, Claimed). Reproduce on the release
  build before teaching workarounds.

### Competitors

Stars from `gh` on 2026-12-16. These figures measure discovery, not
reliability. Comparative claims come only from the head-to-head workflows in
P1.18.

| Tool | Adoption | Best At | Where makiniri Stands |
| --- | --- | --- | --- |
| OmniWM v0.9.5 (Swift, GPL-2.0) | 3,914 stars, pushed 2026-12-16; Nehir's maintainer now contributes to it | Documents focus intent tracking, rule inspection and permission fallbacks; scrolling plus a shell; `docs/ARCHITECTURE.md`, `docs/IPC-CLI.md` and spikes are public | The bar. Studied in P0.9 to learn, match and outshine; ideas only, no code (F47); measured in every P1.18 workflow |
| rift v0.9.1 (Rust, Apache-2.0) | 2,820 stars | Per-app AX threads, parking covers, overview | Learn from covers; avoid opaque private-API crates (F8) |
| paneru v0.6.1 (Rust, Bevy, MIT) | 2,552 stars | Strip with tabs; read-after-write verification; documents sliver and display constraints | Learn from its documented parking limits |
| Nehir (`apphane-dev/nehir`) | 363 stars; README says it is not actively developed (last stable 0.5.1, June 2026) | An opinionated fork of OmniWM narrowed to niri-style scrolling; documents monitor caveats and recovery after a forced quit; treats motion as required, not optional | Added in plan 2. Its fork notes show which OmniWM choices a niri-focused user wanted changed (P0.9) |
| AeroSpace v0.22.2-Beta (Swift) | 24,133 stars | Virtual workspaces, documented corner parking | Reference for workspace switching (P1.18) |
| Stay, Moom (commercial) | n/a | Saved layouts per display combination | Reference for the change-desks workflow (P1.18) |
| niri 26.04 (Linux, GPL-3.0-or-later) | reference | The model | The behavioural specification |
| Dux Modular Shell v2.1.2 (MIT) | 9.4k stars | Breadth and coherence of a shell | The feature map for the shell phase (D14) |

**Table stakes makiniri lacks:** everything; there is no code.

**Advantages makiniri can own:**
- Confirmed focus with a visible pending state (P1.15).
- A recovery journal with Pause, Reveal, Bring here, Release all and Undo layout (P1.14).
- Per-app partial capability handling on 27.3 (P1.10).
- "Why here?" explanations for every placement (P1.8).
- A local "last arrangement" undo after a display loss or a bad rule (P1.14).
- A minimal, audited dependency graph (D13).

### Research Baseline

| Work | Idea | Use in makiniri | Mark |
| --- | --- | --- | --- |
| niri design principles (Read) | Stable sizes, focus position stable, actions apply immediately | Invariants tested in P1.1 | Kept |
| niri animation timing (Read) | One clock value per turn | Monotonic nanoseconds per reducer turn (P1.2) | Modified |
| niri layout tests (Read) | Random operation sequences with invariants | Plus a slow reference model, shrinking and rotating seeds (P1.1) | Modified |
| Damped oscillator, closed form | Spring from damping ratio and stiffness | Test retargeting with incoming velocity, not "never overshoots" (F21) | Modified |
| rift parking covers (Read) | Covers over parked slivers | One of three gated parking modes, never a privacy claim (P0.6) | Modified |
| rift and paneru `AXEnhancedUserInterface` toggle (Read) | Disable during writes | Excluded from production and the baseline; disposable fixtures only (F23) | Cut |
| Loop PR #1162 (Read) | Decide gesture owner at begin | Gesture contract (P0.8, P2.2) | Kept |
| Makiniri Design Review, 2026-12-16 | Recovery-first scope, focus as request and result, parking gates, staged motion | The basis of this version | Added |

## 5. Scored Audit

### Engineering Scorecard

| Category | Score | Primary Bottleneck | Key Unlock to 10 |
| --- | --- | --- | --- |
| Architecture and Features | 7 | One reducer, revisions and a display transaction work end to end on fixtures (P1.4, P1.16 first slice, D29), but AX writes still run on the main actor with no bounded executor or per-object timeouts (F23, F29, F30), and the transaction has run on halves of one screen only (D15) | Reducer, revisions and display transactions working end to end (P1.1, P1.4, P1.16) |
| Performance and Resources | 7 | Real-app latency measured for one app per kind (six kinds; no Qt or Java app) and held by `make perf`, on this Mac only, never in CI; Chrome, Safari and System Settings over 10 ms p95 for a move while glided (the apps' own time); "shown" is the window server's frame in 20 ms steps, not pixels; the fixture 10 ms gate fails on the CI runner (14.0 ms p95, run 50400414971) | The same figures on two consecutive candidates, and pixels (P0.2, P1.13) |
| Security and Supply Chain | 7 | No provenance attestation; notarising is a handover script, not a pipeline | Zero third-party runtime dependencies, provenance, verified artifacts (P0.1, P0.5, P1.12) |
| Verification and Reliability | 7 | No long soak yet; not run on the signed candidate; P0.7's remaining controls | Fixtures, replay, recovery and focus tests (P0.7, P1.11, P1.14, P1.15) |
| Product, DX and Observability | 7 | No pilot; keyboard-only use not walked through by the owner | Reversible first five minutes and a recruited pilot (P1.10, P1.18) |

The 10/10 bar for each category is in its row below and in section 10. A
category is scored only from gate evidence; one without it stays n/a.

#### Architecture and Features: 2 to 10

**Strong.** Re-scored 7 (2026-12-19, was 5): `Session::step(Input)` is the one place the model's state changes, every line read into a typed input before it (bar 1, for the model; Swift keeps platform state, D2); a display change is one `displays` step that keeps each display's workspaces by key and starts a new epoch, so a frame read back from before it is never judged (bar 2 for the model, F19, shown failing first; a glide in flight is dropped, shown failing first). Not 8: no real second display has run it (D15), and the drag, recovery and teardown writes still run on the main thread (the glide's moved to the executor on 2026-12-20, `sample` showing no Accessibility write on the main thread while gliding). Since 2026-12-19 the layout's writes go through the bounded executor (F23, F29, F30), and each write carries its window's id, never reused, while a window is told by its process instance (pid and start time), not its pid alone: a result for a window let go never reaches a new one, and recovery never puts a window back into a later process given the same pid (both shown failing first). Re-scored 5 (2026-12-19, was 4): one action registry in Rust drives the protocol, `--help` and a generated `docs/PARITY.md`, held by the gate (bar 3, but the key guide is checked against it, not generated from it); the model judges every frame read back, so a late or refused size is decided in one place in Rust (F18, shown failing first), half of bar 1. Bar 2 is unbuilt. Scored 4 (2026-12-18): real windows tile end to end over the Rust model (displays, workspaces, stacks, tabs, undo, bring), with a recovery journal written before every move and Accessibility notifications driving refresh; no reducer, revisions or display transactions yet, so a late AX completion is not tied to a window generation.

**Blockers.**
- F23, F29, F30: AX writes have no bounded executor, per-object timeouts or typed results (P1.4).
- F19 is fixed for fixtures only: D15's display matrix has not run (P1.16).

**Plan blind spots.** Version 1 had no stale-work contract, no display
transaction and no recovery path (review, pp. 8, 11, 17).

**The 10/10 bar.**
1. The reducer `step(state, input, tick_ns)` is the only place state changes.
2. Every effect carries a session, window generation and display epoch, and a stale completion never reaches a new window.
3. The action registry generates the CLI, the schema and `docs/PARITY.md`.

**Gate:** `make check`.

#### Performance and Resources: 3 to 10

**Strong.** Scored 5 (re-scored 2026-12-18, was 3): the strip engine's p95 is 2.3 µs at 200 windows against a gated 12 µs budget (`cargo xtask bench`); idle cost gated (0.2% of a core, 48 MB); AX latency measured on fixtures on this Mac, move p95 107 µs and a whole action p95 1.3 ms, gated at 10 ms (`docs/research/interaction-latency.md`). First real-app run, release build (owner, 2026-12-20, MacBook Neo, 27.3 26C62, 10 min, `/tmp/makiniri/perf-run.sh`): Makiniri 0.53% CPU mean, 46 MB peak, the model 1 MB, all within budget; frame writes p50 2.0 ms (kitty) and 4.3 ms (System Settings), but the slowest 57.6 ms and 39.8 ms, over the 10 ms p95 budget (20 writes in all, so p95 is the worst). Every write sent a resize even when the size stayed. Measured that night by Claude on the same Mac, driven runs of 20 rounds per build (`docs/research/interaction-latency.md`): with animations on, the glide resized at its first write and made every call on the main thread; now it sends a size only when it changes, from the executor, so kitty's moves run at p50 0.4 ms and the main thread spends 0 of 29,139 samples in Accessibility writes, against 2.8% before. Re-scored 7 (Claude, 2026-12-20, late night, was 5), on the two lifts section 5 set for 6 and 7: one app per kind measured, each p95 in `docs/research/interaction-latency.md` (kitty, Chrome, Safari, VS Code, Finder, System Settings, two 20-round runs, no refusal or timeout in 6,543 writes and moves), and held by `make perf` against `.perf-budgets`, with the stalled-app glide test in `make check`. Not 8: the figures have held on one machine on one night, not on two consecutive candidates; "shown" is where the window server puts the window, in 20 ms steps, not its pixels; Chrome, Safari and System Settings answer a move while glided in 13 to 30 ms at p95; no Qt or Java app is measured; `make perf` runs by hand, not in CI; and the fixture gate measured 14.0 ms on the macOS 26 CI runner.

**Blockers.**
- F1: no baseline.
- F28: a single speed score hides failures.

**Plan blind spots.** Version 1 timed AX calls, not the moment a person can
act on the window (review, p. 14).

**The 10/10 bar.** Every metric in P1.13 has a measured baseline for named
hardware, OS build, refresh rate, app version and permission mode, and stays
within its accepted gate on two consecutive candidates.

**Gate:** `perf` on the trusted test machine.

#### Security and Supply Chain: 4 to 10

**Strong.** Scored 5 (2026-12-18): zero third-party runtime dependencies and no private symbol called, both gated; signed commits; Developer ID with the hardened runtime; CodeQL on every pull request, secret scanning with push protection, and 0 open Dependabot, code-scanning and secret-scanning alerts (`gh api`, 2026-12-18); the journal and traces are private to the user (0700 folder, 0600 files). Re-scored 7 (was 5): an SPDX SBOM from `cargo xtask sbom`; 0.0.1 and 0.0.2 notarised, stapled and accepted by Gatekeeper as quarantined downloads, 0.0.1's app attached to its release with its checksum; `main` protected with seven required checks, strict, admins included. Not 8: no provenance attestation, and notarising is a script the owner runs.

**Blockers.**
- F8: dependency risk in the category.
- F40: provenance of imported code.

**Plan blind spots.** Version 1 counted packages; a count cannot stand in for
trust (review, p. 30).

**The 10/10 bar.**
1. No third-party runtime code.
2. A per-file provenance and licence inventory.
3. Corresponding Source beside each binary, rebuilt cleanly.
4. Signed and notarised artifacts verified after download.
5. Hardware test runners never take untrusted pull-request jobs.

**Gate:** `supply-chain` plus release preflight.

#### Verification and Reliability: 5 to 10

**Strong.** Scored 6 (2026-12-18): 100% of regions, functions and lines in Rust and Swift, gated; ClusterFuzzLite on every pull request; window tests on fixtures in CI, including a tiler killed with SIGKILL and undone, a journal that cannot be written, and a listing that misses a window; a replay corpus held by the gate; every new test seen failing first. Re-scored 6, unchanged: each release-stopping condition now has a fixture test (wrong recipient and exposed content added 2026-12-18) and `make soak` exists, but the release branch is red on CI: since `d1bc32a` the runner's own Reduce Motion broke the glide tests (fixed in `ed4ce11` and `2876038`, reproduced here by forcing Reduce Motion on), and at `2876038` the latency budget and one exposed-content check fail on the runner only. At `ea5d068` (D24) every required check is green, so 7; no long soak and no run on the signed candidate keep it below 8.

**Blockers.**
- F6: misclassification.
- F7: event tap loss.
- F24: no recovery path.

**Plan blind spots.** Version 1 put 24- and 72-hour soaks in CI jobs that
stop at 6 hours (F43).

**The 10/10 bar.** Every release-stopping condition in section 10 is tested on
the candidate:
- wrong recipient
- unreachable survivor
- exposed content
- uncontrolled frame loop

Results are reported as counts with confidence bounds.

**Gate:** the trigger table in P1.13.

#### Product, DX and Observability: 6 to 10

**Strong.** Scored 3 (2026-12-18): a menu-bar app with a welcome window, a key guide, and a way back from every state (Stop Tiling, Rescue Windows, Pause, Undo Layout, Release All Windows, Find Window), each tested on fixtures. Re-scored 5 (was 3): Reduce Motion, VoiceOver labels on the overview, overlays hidden from VoiceOver and Presentation Mode are each tested. Still the owner's own use: no pilot, and keyboard-only use not walked through. Re-scored 6 (2026-12-20, was 5): the everyday niri controls are in, each tested: a config file in niri's own format with a line-by-line check of a niri config, `Makiniri msg`, window rules, named workspaces, binds, the workspace indicator, the scratchpad, hot corners and the overview's keys. Not 8: no pilot, and the keyboard-only walk is not done.

**Blockers.** No pilot (P1.18); onboarding without capability states (P1.10).

**Plan blind spots.** Version 1 had no reversible onboarding and no study
with real users (review, pp. 26, 27).

**The 10/10 bar.**
1. 10 of 12 recruited pilot users try, find, undo and leave within five minutes.
2. Zero high-harm incidents.
3. VoiceOver, keyboard-only and Reduce Motion paths are verified.

**Gate:** pilot report attached to the candidate.

### Repository Standard

| # | Category | Score | Evidence | Gate That Holds It |
| --- | --- | --- | --- | --- |
| C1 | Identity and README | 8 | README follows the template, states limits, tested OS and permissions; heading order and variables checked by `cargo xtask source`; `make bundle` and the built `--help` run in the gate | README check |
| C2 | Documentation | 5 | `docs/` with ARCHITECTURE, POLICIES, two ADRs, research; no rendered manual or link check | docs examples job |
| C3 | Build and Install UX | 6 | `make install` and `make uninstall`, tested on a scratch prefix in the gate; no fresh-account proof yet | distribution job |
| C4 | Releases and Pre-built Binaries | 7 | 0.0.1: signed tag, source, and (2026-12-18) its notarised app with checksums in house-format notes; 0.0.2: app, source, SBOM and `SHA256SUMS`, notarised; no release pipeline | release preflight |
| C5 | Packaging and Distribution | 6 | direct download: the 0.0.1 zip downloaded from GitHub and the 0.0.2 zip, quarantined, are accepted by Gatekeeper (2026-12-18); no fresh-account install | distribution job |
| C6 | Quality Gates in CI | 8 | seven required checks on a protected `main` (strict, admins included), all green on PR #4 at `ea5d068`; the window tests run on the runner, with the latency budget held on named hardware (D24) | required checks |
| C7 | Supply Chain and Security | 7 | zero-dependency baseline gated, `PROVENANCE.md`, SPDX SBOM, notarised artifacts, 0 Dependabot, 0 code-scanning and 0 secret-scanning alerts, push protection on (2026-12-18); no provenance attestation | `supply-chain` |
| C8 | Community and Governance | 8 | GOVERNANCE (release owner and escalation contact named), CODE_OF_CONDUCT, CONTRIBUTING, SECURITY, SUPPORT, issue and PR templates, AGENTS.md, CITATION.cff; every tracked Markdown file linted in the gate by `xtask` (eight markdownlint rules, no new tool, 2026-12-19) | `cargo xtask source` |
| | **Average** | **6.9** | | |

### Release 0.0.1 Scorecard (target 8 in every category)

Scored by Claude on 2026-12-18 from the evidence named; a score resting on
trust instead of a gate caps at 8. "Who" says whether code can lift it or
the owner must act. 8 means: the category's 10/10 bar is met but for the
parts that need many releases or many people, and every claim is gated.

| Category | Today | 0.0.1 needs | What lifts it to 8 | Who |
| --- | --- | --- | --- | --- |
| Architecture and Features | 7 | 8 | The bounded AX executor with per-object timeouts and typed results (F23, F29, F30), and the display transaction run on a real second display (D15). Done 2026-12-19: the reducer `Session::step(Input)` and the display transaction (D29). Earlier: P1.4 proper: the reducer `step(state, input, tick_ns)` as the one place state changes, effects carrying session, window generation and display epoch, and a stale-completion test that fails today; an action registry that generates the CLI help, the key guide and `docs/PARITY.md` (done 2026-12-19 for the protocol, `--help` and `docs/PARITY.md`; the key guide is checked against it; frames read back are judged in the model, F18) | code |
| Performance and Resources | 7 | 8 | P0.2 and P1.13: AX latency (command to a window a person can act on) measured on this Mac, named hardware and OS build, p50/p95/p99 per app class, held by a gate on two consecutive candidates (per app kind done 2026-12-20, late night: six kinds held by `make perf` and `.perf-budgets`, "shown" timed to the window server's frame; two consecutive candidates and pixels left; fixture stage done 2026-12-18: `docs/research/interaction-latency.md`, MacBook Neo, 27.3 26C62, move p95 107 µs, whole tiling action p95 1.3 ms, p99 5 ms, refusals counted apart, gated at 10 ms p95 by `make check`, seen failing with a 15 ms blocking write; real apps, pixels and the release build still to run); idle CPU and memory measured (done 2026-12-18: 0.2% of a core, 48 MB, gated) | code, then runs on this Mac with the Accessibility grant (owner) |
| Security and Supply Chain | 7 | 8 | An SBOM written by `xtask` (no new tool; done 2026-12-18: `cargo xtask sbom`, SPDX 2.3, tested, seen failing with development tools let in); Corresponding Source and SHA-256 beside every binary; a signed and notarised installer verified after download (P1.12; notarised and verified for 0.0.1 and 0.0.2 on 2026-12-18); `main` protected with the checks required; provenance for the release artifact | code; notarisation profile and branch protection (owner); a provenance action needs approval by name (owner) |
| Verification and Reliability | 7 | 8 | A test for each release-stopping condition (input to the wrong window, a window left unreachable, content exposed, an uncontrolled frame loop) on the candidate (done 2026-12-18 on fixtures: `ReleaseStopTests` asks the fixture apps themselves where a keystroke goes after eleven actions, and measures what each hidden window shows on every display, both seen failing with a regression; `JournalTests` and `RecoveryMenuTests` for unreachable windows; `FrameLoopTests` for the frame loop; still to run on the signed candidate); a soak with counts and confidence bounds (the tool done 2026-12-18: `make soak SOAK=<seconds>` runs seeded random actions and window opens and closes on fixtures, checking all four conditions after each, and prints counts with a rule-of-three 95% bound; 300 actions in 90 s clean on this Mac, and 14 wrong recipients in 19 actions with the focus raise removed; the hours-long run is the owner's machine time); P0.7's remaining fixture controls; P1.11's observation rules | code, and a soak run on this Mac (owner's machine time) |
| Product, DX and Observability | 7 | 8 | P1.10 onboarding with honest capability states; VoiceOver labels, keyboard-only use and Reduce Motion (no glide) verified (done 2026-12-18: Reduce Motion, overview labels, overlays hidden from VoiceOver, all tested; keyboard-only use not yet walked through); P1.17 presentation mode (done 2026-12-18 for the overview); a pilot: at least 5 people try, find, undo and leave within five minutes, zero high-harm incidents | code; recruiting the pilot (owner) |

| # | Repository category | Today | 0.0.1 needs | What lifts it to 8 | Who |
| --- | --- | --- | --- | --- | --- |
| C1 | Identity and README | 8 | 8 | README checked in CI for the template's heading order (done 2026-12-18: `cargo xtask source` names a missing or moved section and an unfilled variable); install and Quick Start exercised in CI (done 2026-12-18: the gate runs `make bundle` ad hoc signed into a scratch folder and the built binary's `--help`, and `make install`/`make uninstall` on a scratch prefix); tested OS builds and permissions stated | code |
| C2 | Documentation | 5 | 8 | A rendered manual deployed by CI (latest `ssg`, Workers static assets); link checking; every user-facing feature documented | code; Cloudflare zone and token (owner) |
| C3 | Build and Install UX | 6 | 8 | `make install` and `make uninstall` (done 2026-12-18: tested on a scratch prefix and state folder; uninstall refuses while a journal holds windows, seen failing without the guard); a clean install and uninstall proven on a fresh account | code; a fresh account (owner) |
| C4 | Releases and Pre-built Binaries | 7 | 8 | Signed, notarised app with Corresponding Source, checksums and release notes in the house format, built by the release pipeline (the set itself done 2026-12-18: `build/dist/` holds the app zip, the source archive, the SBOM and `SHA256SUMS`, all verified by `shasum -c`, from a clean commit only; notarised and stapled for 0.0.1 and 0.0.2, 2026-12-18) | code; the release pipeline |
| C5 | Packaging and Distribution | 6 | 8 | Every advertised route tested: direct download first (the notarised zip passes Gatekeeper as a quarantined download, 2026-12-18); a cask only if it is advertised | code; a fresh-account install (owner) |
| C6 | Quality Gates in CI | 8 | 8 | Gate, MSRV, fuzzing, standards and CodeQL run on every PR on `macos-26` (2026-12-18); they become required statuses on a protected `main` (done by the owner: all seven checks required, strict, admins included, `gh api .../branches/main/protection`, 2026-12-18) | owner (branch protection) |
| C7 | Supply Chain and Security | 7 | 8 | As Security and Supply Chain above | code and owner |
| C8 | Community and Governance | 8 | 8 | Governance, conduct, contributing, security, support, templates, `AGENTS.md` and `CITATION.cff` exist; markdownlint in the gate (done 2026-12-19, in-house in `xtask`); escalation contact and release owner named (GOVERNANCE.md) | code |

**Honest reading (2026-12-20, late night).** Performance rises to 7:
one app per kind is measured, each p95 recorded, and `make perf` holds
them to committed budgets, with the stalled-app glide test in the
gate. It stops at 7 because 8 needs the same figures on two
consecutive release candidates and a measure of pixels, and neither
exists tonight: only one candidate has been built, and "shown" stops
at the window server's frame. The probe itself was wrong twice before
it was right (a timer put off, a window server held up by looking too
often), which is why both checks are written down. Nothing else
moves.

**Reading of 2026-12-20, evening.** Product rises to 7: Settings
a person can use without a config file (permission with a button to
its settings, layout options, every shortcut shown as keys and
changeable), signed updates and Report a Problem, each tested, and
every screen measured against one scale. It stops at 7 because 8 needs
people: the pilot and the owner's keyboard-only walk. Nothing else
moves. Architecture stays 7: the bounded AX executor is in, but the
display transaction has not run on a real second display, and the
fuzzer found a display-change bug today (fixed, with its seed), which
is the reason that run matters. Performance stays 5 until the
everyday-app latency run. Security stays 7: the updater checks a
signed feed and the download's team, but the signing key, the release
pipeline and provenance are the owner's (D26). Verification stays 7:
no overnight soak yet, and PR #5's CI is not green until the fuzz fix
is pushed. The randomised Desktop tests ("Left to Do", item 2) are
the next code lift. Repository categories are unchanged.

**Reading of 2026-12-20, morning.** Product rose to 6: the config file
in niri's own format, `Makiniri msg`, window rules, named workspaces,
binds, the workspace indicator, the scratchpad, hot corners and the
overview's keys bring the everyday niri controls across, each tested.
It stops at 6 because 8 needs people: the keyboard-only walk and the
pilot are the owner's and not done. Nothing else moves: the new code
is gated, but none of it is a lift named for another category, and it
has not yet run on CI. C2 stays 5: `docs/CONFIG.md` documents the
config, but the rendered manual waits for a Cloudflare token.

**Reading of 2026-12-19.** Three categories are at 8 (C1, C6,
C8). Architecture rose to 7 with the reducer and the display
transaction (D29); the bounded AX executor and a run on a real second
display are what keep it from 8. Product stays 5: the trial is in,
but the keyboard walk and the pilot are the owner's and not done.
Performance stays 5 until the real-app latency run. Reading of
2026-12-18 at `ea5d068`, every required check green: two categories
were at 8 (C1, C6). After D24 (section 2)
the release branch is green, so Verification rises to 7. What remains
for 8 everywhere is in "What lifts it to 8"; four lifts are the
owner's: the fresh-account test (C3, C5), the overnight soak
(Verification), the pilot (Product) and a Cloudflare token (C2). Earlier reading:
no category was at 8. Code alone can carry
Architecture, Verification, C1, C8 and most of Security, C2 to C5. Five
lifts need the owner: the Accessibility grant on this Mac (Performance), a
notarisation profile (Security, C4, C5), branch protection (C6), a
Cloudflare token (C2), and pilot users (Product). Product cannot reach 8
without people using it: if no pilot happens before 0.0.2, it stays below
8 and the release says so.

### Score History

| Date | Engineering | Repository | Change and Reason |
| --- | --- | --- | --- |
| 2026-12-20 | 7.0 | 6.9 | late night, on `feat/v0.0.2`: Performance 5 to 7, one app per kind measured and held by `make perf`; PR #5's CI failed on one coverage region, fixed, waiting to be pushed |
| 2026-12-20 | 6.6 | 6.9 | night, unchanged: the glide sends a size only on a change and writes off the main thread, measured on kitty and System Settings; not enough for Performance 6 (two apps, tail still over budget); PR #5 merged by D33 |
| 2026-12-20 | 6.6 | 6.9 | evening, at `0c43253`: Settings without a config file, editable shortcuts, signed updates, Report a Problem (Product 7); the release renumbered 0.0.1 (D31) |
| 2026-12-20 | 6.4 | 6.9 | the config file, `Makiniri msg` and the niri controls (Product 6), at `6a8cbf8`, gate passing locally |
| 2026-12-19 | 6.2 | 6.9 | the reducer `Session::step` and the display transaction (Architecture 7, D29) |
| 2026-12-19 | 5.8 | 6.9 | action registry and frame reducer (Architecture 5); in-house Markdown lint in the gate (C8 8); P0.7 done; the trial; real-app latency tool |
| 2026-12-18 | 5.6 | 6.8 | re-scored at `ea5d068`: CI green after D24 (latency budget held on named hardware, 1-point jitter allowed in the exposed-content probe), so Verification 7 and C6 8 |
| 2026-12-18 | 5.4 | 6.5 | re-scored at `2876038`: latency measured and gated on fixtures, SBOM, both releases notarised, `main` protected with seven required checks, wrong-window and exposed-content tests, soak tool, Reduce Motion and VoiceOver labels tested; held back by a red CI gate on the release branch (runner-only) and no pilot |
| 2026-12-18 | 4.2 | 5.0 | re-scored for the 0.0.2 target: end-to-end tiling, recovery journal and controls, replay corpus, CodeQL; Product scored now that there is one to use; repository categories scored from the files present; `main` found unprotected |
| 2026-12-17 | 3.5 | 5.5 | first scores from gate evidence: 100% coverage, fuzzing, engine budget, zero dependencies |
| 2026-12-16 | n/a | n/a | plan 2 after the design review; no code |
| 2026-12-16 | n/a | n/a | plan 1, before the first commit |

### Ceilings Code Cannot Lift

| Item | Today | Ceiling Now | What Lifts It |
| --- | --- | --- | --- |
| Motion for apps that answer AX slowly | unmeasured | immediate or coalesced placement; capture-backed motion only where P0.3 qualifies it | measured qualification per interaction |
| Native Spaces, sticky windows, real WindowServer animation | not possible | 0 with SIP on (D3) | an Apple public API |
| Notification interception, lock screen, login window, menu bar replacement | not possible | Makiniri's own event history only | an Apple public API |
| Comparative reliability claims | none | pilot-scale evidence only | independent users reproducing the results |
| OpenSSF Code-Review | 0 | 0 with one maintainer | a second maintainer |

## 6. Findings

F1 to F14 are from plan 1. F15 onwards come from the design review of
2026-12-16 ("Review p. N" is the review's page number).

| ID | Severity | Category | Finding | Evidence | Provenance | Fixed By |
| --- | --- | --- | --- | --- | --- | --- |
| F1 | High | Performance and Resources | No project publishes AX set-frame latency | paneru `src/ecs/systems.rs:1528`; none found elsewhere | Unverified | P0.2 |
| F2 | Medium | Architecture and Features | 27.3 restricts one family of bridged Space operations; this supports avoiding them, not a claim that every SIP-on path is closed (corrected from plan 1, which said "closed the last route") | paneru README; yabai #2853; review p. 24 | Claimed | P0.4 |
| F3 | Medium | Architecture and Features | `CGWindowListCreateImage` returns grey images from 27 beta 4 | Apple forum 849969 | Claimed | P0.3 |
| F4 | High | Performance and Resources | Competitors stream AX writes for motion: rift ships it off, paneru oscillates | rift `rift.default.toml`; paneru #299 | Read | P0.3 |
| F5 | Medium | Product, DX and Observability | Parked windows leave slivers or clickable corners | paneru `src/config.rs:506`; AeroSpace guide | Read | P0.6 |
| F6 | High | Verification and Reliability | Misclassified windows are the top complaint category | rift #685, #652; paneru #77; AeroSpace #2 | Read | P1.8 |
| F7 | High | Verification and Reliability | Event taps disabled by timeout kill input | rift #628; paneru #480 | Read | P1.5 |
| F8 | Medium | Security and Supply Chain | rift ships private APIs in crates with no repository; paneru has 418 packages | crates.io; paneru `Cargo.lock` | Read | P0.1 |
| F9 | Medium | Architecture and Features | niri's layout is entangled with smithay and GLES types | `src/layout/*.rs` imports at `87b8944` | Inferred | P1.1 |
| F10 | Low | Product, DX and Observability | The name contains "niri"; niri publishes "Name and Logo" terms, so the absence of a restriction found earlier is not clearance (corrected from plan 1) | review p. 31, source 47 | Claimed | P0.5 |
| F11 | Medium | Product, DX and Observability | Screen Recording carries a monthly re-prompt; the 27.3 beta 2 prompt failure was reported fixed in beta 3 | 9to5Mac 2024-08-14; review p. 6 | Claimed | P1.10 |
| F12 | Medium | Product, DX and Observability | Now Playing access via MediaRemote is restricted from 15.4 | search summaries | Claimed | P2.11 |
| F13 | Low | Product, DX and Observability | Other apps' notifications cannot be intercepted; history needs Full Disk Access | OmniWM source; 9to5Mac 2024-07-14 | Read | P2.10 |
| F14 | High | Product, DX and Observability | OmniWM already ships scrolling plus a shell and documents focus intent, rule inspection and permission fallbacks | OmniWM docs; review p. 3 | Read | P1.18 |
| F15 | High | Product, DX and Observability | Plan 1 promised niri config paste; KDL v2 requires `#true` where niri writes `true`, and its own example used bare `true` | review p. 22; KDL v2 spec (review source 44) | Read | P1.3 |
| F16 | High | Architecture and Features | Plan 1 recorded 27.2.1 as current; 27.3 (26C62) is released with per-app control, so a process-wide trust check cannot describe access | `softwareupdate --list` 2026-12-16; review p. 6 | Verified | P1.10 |
| F17 | High | Verification and Reliability | A frame plan cannot say who receives the next keystroke; plan 1 had no focus intent model | review p. 7 | Read | P1.15 |
| F18 | High | Architecture and Features | No contract for stale work: a late completion could move a new window with a reused id | review p. 8 | Read | P1.4 |
| F19 | High | Architecture and Features | A display change has no transaction; effects computed for the old desktop could apply to the new one | review p. 17 | Read | P1.16 |
| F20 | High | Verification and Reliability | Restoring by app id and title can place the wrong document | review p. 18 | Read | P1.14 |
| F21 | Medium | Verification and Reliability | Plan 1's spring test is wrong: critically damped error -1 with velocity 2 crosses zero at t = 1 | computed: `(t - 1)e^-t`; review p. 20 | Verified | P1.2 |
| F22 | Medium | Verification and Reliability | P1.8 used a wrong AX taxonomy: AXSheet is a role; AXDialog and AXSystemDialog are subroles | Apple docs (review sources 14, 15) | Claimed | P1.8 |
| F23 | Medium | Verification and Reliability | The timed 250 ms `AXEnhancedUserInterface` toggle cannot be assumed to restore state; Chromium debounces it | Chromium source (review source 17) | Claimed | P1.4 |
| F24 | Critical | Verification and Reliability | Plan 1 had no rescue path before the first command that can put a window out of reach | review p. 11 | Read | P1.14 |
| F25 | High | Product, DX and Observability | "Clicks on covers pass to the desktop" is false: a click-through window passes the click to the parked app below | `NSWindow.ignoresMouseEvents` (review source 20) | Read | P0.6 |
| F26 | High | Performance and Resources | A moving screenshot shows the original or destination window unless the true background is reconstructed | review p. 12 geometry | Read | P0.3 |
| F27 | Medium | Performance and Resources | The dev machine is a MacBook Neo with one external display (4K at 60 Hz), so 120 Hz and three-display tests need other hardware | `system_profiler`: `Mac17,5`; review source 31 | Verified | P1.16 (hardware under D15) |
| F28 | Medium | Performance and Resources | 200 writes per app cannot support a p99 decision: nearest-rank p99 is sample 198 | computed; review p. 14 | Verified | P0.2 |
| F29 | Medium | Verification and Reliability | Three failures then float conflates timeouts, invalid elements, clamps and user moves | review p. 9 | Read | P1.4 |
| F30 | Medium | Verification and Reliability | One shared actor executor can be blocked by synchronous AX calls; per-object messaging timeouts must be set on the objects used | Apple docs (review sources 09, 11) | Claimed | P1.4 |
| F31 | Medium | Verification and Reliability | A tap callback cannot retroactively suppress a shortcut it already passed; gestures need one owner per sequence | review p. 21 | Read | P1.5 |
| F32 | Medium | Architecture and Features | "Call each private symbol in a harmless probe" is unsafe; a symbol address proves nothing about behaviour | review p. 24 | Read | P0.4 |
| F33 | High | Security and Supply Chain | Titles, paths, screenshots and workspace names can leak through state, replay traces and diagnostics | review p. 25 | Read | P1.17 |
| F34 | Medium | Product, DX and Observability | Full Disk Access notification history is disproportionate for a window manager | review p. 25 | Read | P2.10 |
| F35 | High | Product, DX and Observability | Plan 1 had no reversible first five minutes | review p. 26 | Read | P1.10 |
| F36 | Medium | Product, DX and Observability | Stars and issue counts cannot establish comparative reliability | review p. 3, p. 27 | Read | P1.18 |
| F37 | Medium | Security and Supply Chain | The zero-dependency policy implies in-house JSON and pattern matching that plan 1 did not price | review p. 22 | Read | P1.3, P1.9 |
| F38 | Medium | Security and Supply Chain | An embedded script runtime gives no authority boundary for plugins | review p. 23 | Read | P2.14 (under D9) |
| F39 | Medium | Security and Supply Chain | A user-only socket admits any same-user client; IPC needs per-client scopes and race-free subscriptions | review p. 23 | Read | P1.9 |
| F40 | Medium | Security and Supply Chain | Licence choice is separate from code provenance; each imported file needs path, commit and changes | review p. 30 | Read | P0.5 |
| F41 | Medium | Verification and Reliability | Plan 1 contradictions: 0.0.1 promised motion; P1.4 needed P1.5 and P1.9 for its own proof; P1.8 needed the P2.13 editor; "all in memory" conflicted with persistence | review p. 4 | Read | P1.4, P1.8, P1.14 |
| F42 | Low | Product, DX and Observability | Plan 1 cross-references (§1.2, §3, §6.1) did not resolve outside the repository; they now name `~/Code/AGENTS.md` | review p. 4 | Read | P0.1 |
| F43 | High | Verification and Reliability | 24- and 72-hour soaks cannot run in a GitHub-hosted job (6-hour limit), and a nightly result cannot certify a new pull request | GitHub Actions limits (review source 66) | Claimed | P1.13 |
| F44 | Medium | Product, DX and Observability | The shell backlog risks swamping the window manager without an entry condition | review p. 28 | Read | P2.8 (entry condition D14) |
| F45 | Low | Product, DX and Observability | The 30% support-bundle trigger is biased: opt-in diagnostics over-represent people with problems | review p. 27 | Read | P1.18 |
| F46 | High | Product, DX and Observability | The competition is consolidating: Nehir, a niri-focused fork of OmniWM, is dormant and its maintainer now contributes to OmniWM (v0.9.5, pushed 2026-12-16) | Nehir `README.md` lines 12 and 209 to 218; `gh repo view OmniNull/OmniWM`, 2026-12-16 | Verified | P0.9 |
| F47 | Medium | Security and Supply Chain | OmniWM is GPL-2.0-only (its `LICENSE` is the GPL v2 text and every Swift SPDX header says `GPL-2.0-only`), so its code cannot be combined with GPL-3.0-or-later. Nehir is GPL-2.0-only too. Learn from behaviour and documents, copy nothing | `LICENSE` and SPDX headers at OmniWM `40f96d9`, 2026-12-16 | Verified | P0.9 |
| F48 | Medium | Verification and Reliability | P0.7 was done only when P0.2, P0.3 and P0.6 had used the fixtures, a circular dependency | review 2, section 7 | Read | P0.7 |
| F49 | Medium | Product, DX and Observability | P0.9 needed competitors running on test hardware that may arrive only at 0.0.2 | review 2, section 7 | Read | P0.9, P0.10 |
| F50 | Medium | Architecture and Features | P0.4 required `makiniri doctor` before any CLI exists | review 2, section 7 | Read | P0.4 |
| F51 | Medium | Verification and Reliability | P0.7 asked for a rejected window move while the first host must stay read-only | review 2, section 7 | Read | P0.7 |
| F52 | Low | Verification and Reliability | Section 10 made every gate a required status check, though long runs live on other triggers | review 2, section 7 | Read | P1.13 |
| F53 | High | Verification and Reliability | Run from a terminal, the signed app reported Accessibility "yes" (the terminal's grant); launched as itself it reported "no" and every app `denied`. A baseline taken from a shell would be wrong | `Makiniri --report` from a terminal vs `open --stdout`, 2026-12-16 | Verified | P0.11 |
| F54 | Medium | Architecture and Features | SwiftCore's throttle, rate limiter and window counter run on an injectable wall clock (`UTCClock`); Makiniri's reducer and replay need monotonic time and exclude wall-clock reads (P1.2, P1.11) | `Sources/SwiftCore/Throttler.swift`, `SlidingWindowCounter.swift` | Read | P1.2 (under D16) |
| F55 | Low | Verification and Reliability | AX positions use a top-left origin and AppKit frames a bottom-left one: a fixture moved to (300, 200) by AX reports an AppKit frame origin of (300, 389) | fixture driver and `frame`, 2026-12-16 | Verified | P1.16 |
| F56 | Low | Product, DX and Observability | Plan 2 said to upgrade "a test account" to 27.3; macOS upgrades the whole installation, so 27.2.1 is kept only by recording it first | review 2, section 6 | Read | P0.11 |
| F57 | Medium | Verification and Reliability | GitHub's hosted `macos-26` runner can read and move a fixture window through Accessibility from its shell: `/bin/bash` is pre-granted in TCC, and `makiniri-fixture-driver move A 300 200` reported "applied". The app launched as itself is denied (-25211), so CI tests run with the shell's grant (F53), never Makiniri's own | AX probe run 49933725515, 2026-12-16 | Verified | P0.1 |
| F58 | Medium | Verification and Reliability | The same runner is macOS 26.7.3 with SIP disabled, unlike the supported platform (27.3, SIP on, D3 and D11): CI proves the code, not the platform; platform claims come from the owner's Mac and the D15 test Mac | AX probe run 49933725515, 2026-12-16 | Verified | P0.11 |

## 7. The Plan

Every item is marked against plan 1. Versions follow `~/Code/AGENTS.md` §3
(0.0.1, then +0.0.1). Builds 0.0.1 to 0.0.6 are internal.

### P0: Critical Fixes and Live Obligations (0.0.1 to 0.0.3, internal)

| Item | Mark | State | Change | Done When |
| --- | --- | --- | --- | --- |
| P0.1 Repository bootstrap | Modified | Partial | As plan 1, plus a signed menu-bar app with a visible Stop Tiling | `make check` green; the app launches, tiles and puts windows back on a clean account |
| P0.2 Interaction latency study | Modified | Partial | Times the whole action in one monotonic timeline on fixtures first, then 20 apps; keeps failures | Report with attempts, successes, unknowns, refusals, p50, p95, p99 and worst trace per app and condition |
| P0.3 Capture motion experiment | Modified | Open | A bounded handoff protocol against immediate placement; background reconstruction required | Decision record: qualified interactions or dropped |
| P0.4 Private API inventory | Modified | Partial | Read-only inventory with six states per surface; lookup, never a call | The Capability Report shows each surface's state (F50); private-symbols-off build passes |
| P0.5 Name, licence and provenance | Modified | Open | Trademark search, niri "Name and Logo" terms, provenance inventory, note to niri maintainers drafted | Searches filed; note handed over; inventory check in CI |
| P0.6 Parking experiment | Added | Partial | Pixels, input and recovery gates over a topology matrix. Done 2026-12-19 (D28): far columns parked in the hidden-workspace corner and named once | Decision record: parking modes allowed per topology |
| P0.7 Fixture apps | Added | Done | Two test apps and a separate fixture driver (F51); delayed replies, size limits, rejected writes, sheets, focus refusal and stamped redraws | Each control passes its own self-test through the driver (F48) |
| P0.8 Trackpad feasibility | Added | Open | One complete gesture with owner, interruption and release | Decision record: trackpad in or keyboard-only pilot |
| P0.9 OmniWM and Nehir study (documents) | Added | Partial | Read OmniWM's architecture, IPC, spikes, tests, licence and open issues, plus Nehir's fork notes; record learn, match and outshine per area. Documents only (F49) | `docs/research/omniwm.md` with a row per area and the plan item it changes |
| P0.10 Live competitor benchmarking | Added | Open | Run pinned OmniWM, paneru, rift, AeroSpace and Nehir releases on the isolated test Mac (D15) through the P1.18 workflows | Recorded runs per competitor version, before the first public candidate |
| P0.11 27.2.1 to 27.3 comparison | Added | Next | Same signed binary: 27.2.1 without and with a grant, then after the upgrade under the existing account and a fresh standard account; existing, partial, denied, Ask First and revoked grants | `docs/research/baseline/` holds each run with the binary hash; differences written up |

### P1: Core Architecture and Performance (0.0.4 to 0.0.20)

| Item | Mark | State | Change | Done When |
| --- | --- | --- | --- | --- |
| P1.1 Layout model | Modified | Partial | Invariants a person can see; empty and suspended states; size resolution before writes | Property tests with a reference model and shrinking |
| P1.2 Animation and clock | Modified | Open | Monotonic ns per turn; units; retargeting tests | Sampled presentation matches the curve within 0.5 pt at 60 and 120 Hz |
| P1.3 Config | Modified | Done | Native KDL v2; lossless tree; transactional reload; last-known-good | Every published snippet compiles in CI; fuzzed |
| P1.4 Reducer, bridge and AX executor | Modified | Partial | `step(state, input, tick_ns)`; revisions; bounded AX executor; typed results. Done 2026-12-19: `Session::step(Input)`, revisions, the stale-completion test across a display change | Stale-completion acceptance test passes |
| P1.5 Input and bindings | Modified | Partial | Immutable binding table; timeout versus disable; accessibility chords preserved | Tap-loss recovery test; VoiceOver chords pass through |
| P1.6 Parking implementation | Modified | Open | Implements only the modes P0.6 allowed | P0.6 gates pass on supported topologies |
| P1.7 Placement modes | Modified | Open | Immediate (default) and coalesced AX; manager-owned UI animation | Coalesced mode beats immediate on the P1.13 metrics before it is offered |
| P1.8 Disposition and rules | Modified | Partial | Five dispositions; corrected AX taxonomy; precedence; "Why here?" and a rule snippet. Done 2026-12-18: per-app width rules (niri's `default-column-width`) from the menu and `~/.config/makiniri/apps.conf` | Measured corpus with a confusion matrix |
| P1.9 IPC and CLI | Modified | Partial | Request ids, revisions, acknowledgement versus completion, race-free subscription, client scopes | Release test from review p. 23 passes |
| P1.10 Onboarding and capabilities | Modified | Partial | Reversible first five minutes; per-app capability model for 27.3 | Preview, try, learn, recover, commit all pass acceptance |
| P1.11 Observation and replay | Modified | Partial | Hints versus evidence; machine-independent replay without private content | Replay of the same inputs gives the same decisions and reasons |
| P1.12 Distribution | Modified | Partial | Verified package, install, distribute and withdraw stages; update feed deferred | Fresh-account install, upgrade and uninstall pass |
| P1.13 Metrics and gate homes | Modified | Partial | Seven metrics replace one speed score; checks on the right trigger | `perf` and candidate runs attached to the signed build hash |
| P1.14 Recovery journal and rescue | Added | Partial | Journal before every move (done 2026-12-18, written per layout change rather than per ownership change, since matching needs where each window is now; in Swift, as it records real windows, not layout); Pause, Reveal, Bring here, Release all, Undo layout; safe start | Pass condition from review p. 11 |
| P1.15 Focus intent | Added | Open | Requested, frontmost, observed and modal owner recorded separately; ring on confirmed focus | Zero wrong recipients in release scenarios |
| P1.16 Display transaction | Added | Partial | Begin, stabilise, reassign, commit, reconnect with a display epoch. Done 2026-12-19 (D29): one `displays` step by display number, workspaces kept and lent, a new epoch, a 0.5 s settle, glides dropped; tested on halves of one screen | Stress case from review p. 17 passes |
| P1.17 Privacy and presentation mode | Added | Partial | No raw titles stored; redacted traces; one-switch presentation mode | Synthetic secrets never appear in state, traces or exports |
| P1.18 Head-to-head workflows and pilot | Added | Open | Five workflows on the same Mac; a 12-person pilot | Pilot gate met; losses disclosed with wins |
| P1.19 niri import subset | Added | Partial | Dry-run importer for a tested subset, line-by-line report | Pinned niri config corpus imports with a report and no execution |

### P2: Differentiators Backed by Research (0.0.21 to 0.0.60)

The shell items (P2.8 to P2.13) start only after the D14 entry condition is
met.

| Item | Mark | State | Change | Done When |
| --- | --- | --- | --- | --- |
| P2.1 Capture motion | Modified | Open | Experiment only: qualified interactions with explicit opt-in | Promotion rule from review p. 13 met |
| P2.2 Trackpad gestures | Modified | Open | Full mapping after P0.8; begin, track, release and cancel contract | No swallowed half-sequence reaches the Dock over 1,000 trials on several hosts |
| P2.3 Overview | Modified | Partial | Accessible text and icon window map moves to P1.14 (Find Window); live previews only for eligible surfaces | Find Window works with no capture permission |
| P2.4 Floats, full screen, tabs | Modified | Partial | Float, modal and native full-screen coexistence first; tab stacks later | Parity rows ticked with tests |
| P2.5 niri wishlist | Modified | Partial | Scratchpad and multi-action undo first; sticky floats with one owner; portrait layout after a pilot | Each has a test and a manual page |
| P2.6 Drag | Modified | Open | Clear insertion target; Escape restores; keyboard equivalent for every drag | UI tests per path |
| P2.7 Ring and MRU | Modified | Partial | Confirmed-focus cue early; opt-in switcher separate from native app switching | Cancel returns to the previous focus |
| P2.8 Bar | Modified | Partial | Menu extra first; persistent bar after testing Dock, notch, auto-hide, full screen, screen sharing | Idle budget held with the bar on |
| P2.9 Launcher | Modified | Open | Windows and actions first; file index and clipboard later | Cold and warm query-to-first-result measured |
| P2.10 OSDs and events | Modified | Open | Layout feedback and Makiniri's own event list; Full Disk Access history removed | No duplicate of system HUDs |
| P2.11 Status and dash | Modified | Open | Read-only status and links to system controls first; evidence per permission | Each tile names its permission and fallback |
| P2.12 Theming | Modified | Open | Accessible accents first; editor integrations preview a diff and roll back per file | Round-trip preserves user edits |
| P2.13 Settings | Modified | Partial | Pause, rescue, bindings and rule preview early; full editor after include and comment round-trip | Round-trip test passes |
| P2.14 Plugins | Modified | Open | Declarative widgets and a restricted broker before any language (D9) | Broker test with a hostile client passes |

**States moved on 2026-12-20, with evidence** (each through `make check`;
commits on `feat/v0.0.1`):

- P1.3 Done: `~/.config/makiniri/config.kdl` in niri's format, reread
  on change, last good file kept on error; `Makiniri --check-config`;
  the `config_kdl` fuzz seeds replayed by the gate (`ConfigTests`,
  `fuzz_seeds.rs`).
- P1.5 Partial: every shortcut can be changed, cleared or restored in
  Settings, refused when macOS reserves the chord (`ShortcutsTests`,
  `e818058`); the event tap's loss recovery is still open.
- P1.9 Partial: `Makiniri msg` for actions, windows, workspaces and an
  event stream (`ControlTests`); request ids and client scopes open.
- P1.12 Partial: the update feed is no longer deferred: an in-house
  updater checks an Ed25519-signed feed and the download's size,
  SHA-256 and signing team (`UpdateTests`, `a51216b`); a fresh-account
  install, update and uninstall remain.
- P1.19 Partial: `--check-config` reads a niri `config.kdl` as it is
  and reports each node applied or ignored; a pinned corpus is open.
- P2.3, P2.4, P2.5, P2.7, P2.8 Partial: the overview with keyboard
  navigation, floating and tabbed columns, the scratchpad and undo, the
  focus ring on the accent (`RingStyleTests`), the menu-bar workspace
  indicator, each with its tests.
- P2.13 Partial: Settings with General, Layout, Shortcuts and Apps
  pages (`HostTests`, `HarmonyTests`); a full config editor is open.
### Item Detail

#### P0.1. Repository Bootstrap

- **Problem:** No repository (F8, F42).
- **Change:**
  - GitHub repository per D10, under GPL-3.0-or-later (D5).
  - README from `~/Code/README-TEMPLATE.md`, AGENTS.md, SECURITY.md and CONTRIBUTING.md.
  - `make check` runs the Rust, Swift and fixture builds, tests, `cargo deny`, the dependency baseline and the complexity baseline.
  - The signing identity and bundle id are fixed now.
  - The host is signed, with a menu, a visible Stop and observation mode. It makes no change to any window and has no startup automation.
  - The standards are pinned in `.standards-version` and `cargo xtask standards` fails when a newer release exists.
  - Done on 2026-12-16: all of the above except the GitHub repository and CI run.
- **Files:** `Makefile`, `Cargo.toml`, `crates/xtask/`, `app/Package.swift`, `scripts/bundle.sh`, `.github/workflows/ci.yml`, `.standards-version`.
- **Interface:** menu items Start Tiling, Stop Tiling, Rescue Windows, Capability Report, Quit Makiniri; `Makiniri --report`.
- **Test first:** `deps-baseline` fails on any non-workspace runtime package. The source check refuses any AX or event write in the host and platform code: seen failing on a planted `AXUIElementPerformAction`, with its line number.
- **Done when:**
  - `make check` is green.
  - The signed host runs on a clean 27.3 account.
  - The capability report lists allowed, denied and unavailable apps.
- **Gate:** `make check` (pull request).
- **Breaking:** none.
- **Rollback:** revert the commit.
- **Effort:** S · **Depends on:** D5, D10, D11 · **Owner:** Sebastien Rousseau

#### P0.2. Interaction Latency Study

- **Problem:** F1, F28; review p. 14.
- **Change:**
  - **Calibration:** timer, read-only queries and a no-op, measured separately; a physical key marker visible to a camera; capture on and off.
  - **Pilot:** the 20 apps as coverage, with randomised, reversible A/B targets. Move, resize, move-then-resize and resize-then-move are separate cases, and every window returns to its start, including on failure.
  - **Stress subset:**
    - App kinds: native, browser, Electron, Java and a custom toolkit.
    - Windows affected: 1, 4 and 12.
    - Foreground and background, idle and loaded, fresh and warm.
  - **Timing:** intent, reducer finish, queue start, AX start and return, first matching read, first changed pixel, first correct content, confirmed focus, overlay retirement and input receipt.
  - **Confirmation:** mode order randomised across at least five fresh launches; thousands of operations for critical cases.
  - Never run forced writes against someone's unsaved session; fixtures first (P0.7).
- **Files:** `tools/ax-bench/`, `docs/research/interaction-latency.md`.
- **Interface:** `ax-bench --fixture <name> --mode move|resize|move-resize|resize-move --blocks 5 --csv`.
- **Test first:** the statistics module's nearest-rank test asserts rank 198 for p99 of 200.
- **Done when:** the report shows these per app and condition:
  - Attempts, successes, unknowns, refusals and timeouts.
  - Fallback rate.
  - p50, p95 and p99, with conditional latency reported separately from success rate.
  - The worst trace.
- **Gate:** re-run on each qualified OS build.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** M · **Depends on:** P0.7, D15 · **Owner:** Sebastien Rousseau

#### P0.3. Capture Motion Experiment

- **Problem:** F3, F4, F26; review pp. 12, 13.
- **Change:**
  - Prototype a stationary background that excludes the moving windows and Makiniri, and composite only the visible regions in correct stacking order.
  - Handoff protocol:
    - `prepare(rev, display_epoch)` validates sources and the time available.
    - Present only if every surface is current and the composition is understood.
    - Issue final placements, then observe the actual bounds and any focus request.
    - Retire on motion end plus matching final state plus redraw evidence.
    - Cancel on revocation, deadline, modal, new intent or topology change.
  - Test with labelled synthetic secrets, semi-transparent surfaces, live video, new menus, and clicks before, during and after each phase.
- **Files:** `spikes/capture-motion/`, `docs/adr/0002-capture-motion.md`.
- **Interface:** none.
- **Test first:** a fixture that stamps each redraw, so the test can assert the content on screen is fresh.
- **Done when:** the decision record states which interactions qualify (if any), compared with immediate placement on all P1.13 metrics.
- **Gate:** none.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** M · **Depends on:** P0.2, P0.7, D15 · **Owner:** Sebastien Rousseau

#### P0.4. Private API Inventory

- **Problem:** F2, F32; review p. 24.
- **Change:**
  - Each surface is in one of six states: absent, present but unverified, verified for a build, permission-limited, failed, or disabled by the user.
  - Automatic checks are limited to safe observations. Experiments with side effects need an isolated fixture and an explicit review.
  - Verification is invalidated on a build change, and repeated disagreement trips a local circuit breaker.
  - A baseline that works without each surface is required:
    - **AX to window id:** process-scoped AX identities.
    - **SLS query:** bounded AX observations with dirty flags.
    - **Space reads:** manage only what is positively identified on the active desktop.
    - **Update suppression:** removed from startup and from the baseline.
    - **Event injection and special focus:** documented activation only.
    - **Menu bar and multitouch:** listed in the inventory if used.
- **Files:** `app/Sources/MakiniriPlatform/Private/Inventory.swift`, `docs/PRIVATE-API.md`.
- **Interface:**

```swift
enum SurfaceState { case absent, unverified, verified(build: String), permissionLimited, failed(reason: String), userDisabled }
```

- **Test first:** the private-symbols-off build passes the fixture suite.
- **Done when:** the Capability Report (menu and `--report`) prints every surface's state, and the off build runs in CI (F50). A `makiniri doctor` command reuses the same model when the CLI exists (P1.9).
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** S · **Depends on:** P0.1 · **Owner:** Sebastien Rousseau

#### P0.5. Name, Licence and Provenance

- **Problem:** F10, F40.
- **Change:**
  - Record trademark searches (USPTO, EUIPO, UKIPO) and read niri's published "Name and Logo" terms.
  - Use original artwork only, and state Makiniri's independence from niri.
  - Keep a provenance inventory: source path, commit, changes and dates for any imported file, plus a licence inventory for code, fixtures, fonts and assets.
  - Draft a note to the niri maintainers for the owner to send (`~/Code/AGENTS.md` §1.8).
- **Files:** `docs/legal/name.md`, `docs/legal/PROVENANCE.md`.
- **Interface:** none.
- **Test first:** a provenance check fails on any file with a foreign SPDX header that is missing from the inventory.
- **Done when:** the searches are filed, the note is in `/tmp/makiniri/`, and the check runs in `make check`.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** rename before the first public candidate if a conflict appears.
- **Effort:** S · **Depends on:** none · **Owner:** Sebastien Rousseau

#### P0.6. Parking Experiment

- **Problem:** F5, F25; review p. 10.
- **Change:** test three gates separately:
  - **Pixels:** uniquely coloured windows, shadows, rounded corners, live wallpaper, icons and a floating window. Leaked pixels and wrongly covered real pixels are reported separately.
  - **Input:** at identical coordinates before and after parking, test button down and up, context menu, drag, hover and scroll.
  - **Recovery:** Dock, app switcher, Mission Control, display removal, normal quit, and force quit mid-write.
  - The uncovered region is computed from the union of display rectangles in one coordinate space, with mirrors merged.
  - The topology matrix covers three horizontal displays (middle panel), a centre screen in a 3×3 grid, a rotated neighbour, a negative origin, an offset seam and a Hot Corner.
  - Where no valid solution exists, show a visible labelled edge or disable virtual hiding.
- **Files:** `spikes/parking/`, `docs/adr/0003-parking.md`.
- **Interface:** none.
- **Test first:** the input gate fails on today's naive click-through cover.
- **Done when:** the decision record lists the allowed modes per topology. A failed gate limits workspace support for that topology and is never averaged away.
- **Gate:** live fixture suite on trusted merge.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** M · **Depends on:** P0.7, D15 · **Owner:** Sebastien Rousseau

#### P0.7. Fixture Apps

- **Problem:** Measurements and tests must not run against real unsaved work (review p. 14).
- **Change:**
  - Two Swift test processes with uniquely identifiable documents and a visible generation number.
  - Each has controls for delayed replies, geometry accepted but applied late, min and max size, quantised resize, rejected writes, focus refusal, attached sheets and delayed redraw.
  - Each redraw is stamped.
  - The fixtures can show a fake confidential label for the privacy tests.
- **Files:** `fixtures/MakiniriFixtureA/`, `fixtures/MakiniriFixtureB/`.
- **Interface:** a control socket per fixture (`ping`, `pid`, `generation`, `redraw`, `frame`, `quit`; later `delay-writes 300ms` and the rest), and `makiniri-fixture-driver`, a separate tool that is the only code allowed to move a window, and only a fixture's (F51).
- **Test first:** the driver asks a fixture configured to reject writes to move, and asserts a typed "refused" result. Verified so far: an accepted move reports "applied" for both fixtures, and an unknown target is refused. Done on 2026-12-18: with `reject on`, a move and a resize through the driver report "refused AXError -25200" (`FixtureControlTests`). The fixture declines AppKit's legacy position and size setters while rejecting, so nothing private is called.
- **Done when:** each fixture control passes its own self-test through the driver (F48). P0.2, P0.3 and P0.6 then use the fixtures, but do not define their completion.
- **Gate:** `make check` builds them; the live suite uses them.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** S · **Depends on:** P0.1 · **Owner:** Sebastien Rousseau

#### P0.8. Trackpad Feasibility

- **Problem:** Trackpad navigation is a headline claim (review p. 21).
- **Change:**
  - Prove one complete gesture: select an owner at begin, track by direct finger displacement with axis hysteresis, estimate release velocity from timestamped samples, and handle cancel on Escape, modal, device loss, topology change or focus loss.
  - Never pass the second half of a swallowed sequence to the Dock.
  - An explicit modifier is preferred for early trials.
- **Files:** `spikes/gesture/`, `docs/adr/0004-trackpad.md`.
- **Interface:** none.
- **Test first:** a replayed sequence cancelled mid-way leaves no Dock state stuck.
- **Done when:** the decision record says trackpad is in, or the pilot is labelled keyboard-only.
- **Gate:** none.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** S · **Depends on:** P0.1 · **Owner:** Sebastien Rousseau

#### P0.9. OmniWM and Nehir Study

- **Problem:** F14, F46, F47. OmniWM is the bar, and the review notes it
  already documents focus intent, rule inspection and permission fallbacks.
- **Change:**
  - Read OmniWM's `docs/ARCHITECTURE.md`, `docs/IPC-CLI.md`, `docs/spikes/`, test strategy, known limitations and open issues, plus Nehir's "Notable changes from OmniWM" and its monitor and force-quit notes.
  - For each area, record what to learn, what to match and how Makiniri outshines it, each with evidence. Areas: focus, rules, permissions, parking, motion, gestures, recovery, IPC, shell, testing and supply chain.
  - Copy no code: OmniWM and Nehir are GPL-2.0-only (F47).
- **Files:** `docs/research/omniwm.md`.
- **Interface:** none.
- **Test first:** not applicable (a study).
- **Done when:** every area has a row with its source, and each "outshine" names the Makiniri item and measurement that would prove it (P1.18 workflow).
- **Gate:** re-run before each public candidate.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** S · **Depends on:** none · **Owner:** Sebastien Rousseau

#### P0.10. Live Competitor Benchmarking

- **Problem:** F49. The documentary study (P0.9) cannot measure behaviour.
- **Change:** install pinned releases of OmniWM, paneru, rift, AeroSpace and Nehir on the isolated test Mac (D15), never on the signing machine, and run the P1.18 workflows with defaults recorded.
- **Files:** `docs/research/workflows.md`.
- **Interface:** none.
- **Test first:** not applicable (a study).
- **Done when:** each competitor version has a recorded run of every workflow it supports.
- **Gate:** re-run before each public candidate.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** M · **Depends on:** D15, P0.9 · **Owner:** Sebastien Rousseau

#### P0.11. 27.2.1 to 27.3 Comparison

- **Problem:** F16, F53, F56. 27.3 changes how control is granted, and 27.2.1 cannot be recovered once this Mac upgrades.
- **Change:**
  - Before the restart: record 27.2.1 without a grant (done), grant Accessibility to the signed app, record again, keep the signed app and its hash, commit the results, back up the Mac.
  - After the upgrade: run the same signed binary under the existing account, then create a fresh standard account and test first run.
  - Compare existing grants, partial grants, denial, Ask First and revocation.
  - Every run uses `make baseline`, which launches the app through LaunchServices (F53).
- **Files:** `docs/research/baseline/`, `docs/research/27.3-permissions.md`.
- **Interface:** `make baseline`.
- **Test first:** not applicable (observations).
- **Done when:** every run above is committed with its OS build and binary hash, and the differences are written up.
- **Gate:** repeated for each newly qualified build (D11).
- **Breaking:** none.
- **Rollback:** not applicable; the upgrade is the owner's and is not reversed.
- **Effort:** S · **Depends on:** P0.1 · **Owner:** Sebastien Rousseau

#### P1.1. Layout Model

- **Problem:** F9; review p. 16.
- **Change:** a pure Rust model, data first:
  - `Layout { displays: Vec<Display>, workspaces: Store<WorkspaceId, Workspace>, focus: FocusIntent, suspended: Option<Suspension> }`.
  - `Workspace { name: Option<String>, home: DisplayKey, columns: Vec<Column>, floating: Vec<FloatTile>, view_offset: f64, active: Option<ColumnId> }`.
  - `Column { tiles: Vec<Tile>, width: Proportion | Fixed, display: Normal | Tabbed, active: Option<TileId> }`.
  - `Tile { window: WindowKey, height: Auto { weight } | Fixed | Preset, constraints }`.
  - `Store` is a small in-house generational map (D13), and every managed window has exactly one logical owner.
  - Contract:
    - Proportions include gaps but not borders (to confirm in the doc).
    - Integer pixel residuals are allocated deterministically.
    - After a scale change, sizes are re-rounded from the unrounded intent.
    - Each active display keeps one trailing unnamed empty workspace; empty named workspaces are kept.
    - Impossible sizes are resolved before any write (two 460 pt minima plus an 8 pt gap need 928 pt), and nothing oscillates.
- **Files:** `core/crates/makiniri-layout/`.
- **Interface:**

```rust
pub fn step(state: &mut State, input: Input, tick_ns: u64) -> StepResult; // effects + next deadline
```

- **Test first:** "removing column A (400 pt, 12 pt gap) keeps focused B at the same screen x", which shifts the view offset by 412 pt.
- **Done when:** 10,000 sequences pass against a slow reference model with shrinking and rotating seeds. They check create and close as inverses, move and undo, no-op reconciliation, exact ownership, legal focus and finite numbers. A report shows what each generator reached.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** L · **Depends on:** D6 · **Owner:** Sebastien Rousseau

#### P1.2. Animation and Clock

- **Problem:** F21, F54; review p. 20.
- **Change:**
  - Monotonic elapsed nanoseconds feed the reducer, one time value per turn.
  - Units are specified for stiffness, damping, velocity and duration.
  - Settling is defined by position and velocity together.
  - Decide whether high incoming velocity is clamped or allowed to overshoot.
  - If the native curves deviate, Rust samples keyframes and Swift plays them.
- **Files:** `core/crates/makiniri-anim/`.
- **Interface:** `Spring { damping_ratio, stiffness_per_s2, epsilon_pt, epsilon_pt_per_s }`.
- **Test first:** a critically damped retarget from error -1 with velocity 2 crosses zero at t = 1 s. The test asserts the documented policy, not "no overshoot".
- **Done when:** at 60 and 120 Hz, the sampled presentation matches the intended curve within 0.5 pt under controlled timing. Real windows are verified separately.
- **Gate:** `make check`, plus the candidate visual check.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** S · **Depends on:** none · **Owner:** Sebastien Rousseau

#### P1.3. Config

- **Problem:** F15, F37; review p. 22.
- **Change:**
  - An in-house KDL v2 parser producing a lossless tree with spans and comments, then a typed, versioned schema.
  - Validation of bounds, finite numbers, action names, conflicting shortcuts, duplicate rules and include cycles.
  - Includes resolve relative to their source, with limits on file count, depth and bytes.
  - Replace-by-rename saves are handled, and included files are watched.
  - Reload is one versioned transaction: the binding table and rules are built off the hot path; if a required registration fails, the previous set is restored and the file, line and remedy are reported.
  - Startup commands never re-run on reload.
  - A last-known-good snapshot is kept, and an independent safe mode is available.
  - Built-in defaults ship first, so a first session needs no file.
- **Files:** `core/crates/makiniri-config/`, `docs/config.md`.
- **Interface:** `~/.config/makiniri/config.kdl`, `MAKINIRI_CONFIG`, a `version 1` node.
- **Test first:** the KDL v2 spec cases, plus a test that `open-floating true` (bare) is rejected with a hint to write `#true`.
- **Done when:** the spec suite and every snippet in the docs pass, and the fuzz target runs on a schedule.
- **Gate:** `make check` (snippets); scheduled fuzzing.
- **Breaking:** the config is versioned from day one.
- **Rollback:** last-known-good snapshot.
- **Effort:** M · **Depends on:** D7, D13 · **Owner:** Sebastien Rousseau

#### P1.4. Reducer, Bridge and AX Executor

- **Problem:** F18, F23, F29, F30, F41; review pp. 8, 9, 20.
- **Change:**
  - **Types:**
    - Input is `Action`, `Observation`, `EffectResult`, `Deadline` or `DisplayChange`.
    - State is the model plus `Observed`, `Pending`, `Capabilities` and `Session`.
    - A key is session plus process instance plus window generation plus display epoch.
    - A stamp is a key plus intent revision plus effect id.
  - **Ownership:** Rust owns the layout, placement policy, focus intent and revisions. Swift owns AX handles, event sources, display conversion and overlays, and reports typed results. Swift can coalesce superseded movement but never silently decides to float a window.
  - **Bridge (D27, modified from a C ABI):** the line protocol to a separate `makiniri-strip` process. Every reply carries the plan's revision and every read-back is stamped with the revision it answers; a bad line is an error reply, never a panic (fuzzed); the replay corpus holds the replies byte for byte.
  - **AX executor:**
    - A dedicated bounded executor for blocking AX work, with one active operation per app and fair rotation.
    - Capacity is reserved for focus and recovery.
    - The messaging timeout is set on the objects used, and re-applied when handles are reacquired.
    - The time each request waited in the queue is reported.
    - No synchronous AX wait runs on the main actor, the observer run loop, the input callback or the reducer.
  - **Results:** each result gets its own response; the table on review p. 9 replaces "three failures then float".
  - **`AXEnhancedUserInterface`:** never toggled in production or the baseline.
  - **First live proof:** a small in-process menu or test driver, not binds or the CLI (F41).
- **Files:** `crates/makiniri-layout/src/protocol.rs`, `app/Sources/Tiling/StripEngine.swift`, `app/Sources/MakiniriPlatform/AX/`.
- **Interface (D27):** one command per line to `makiniri-strip`; each reply is `frame`, `hidden`, `tabs`, `column` and `revision` lines, then `focus` and `end`. A frame read back is `seen ID X Y W H REVISION`.

- **Test first:** delay a write, remove the display, relaunch the target with a reused numeric id, and deliver the old completion. The new window gets no stale command, and replaying the same inputs gives the same decision and reason.
- **Done when:** that test passes; three fixture windows move, focus, observe and restore from the test driver with no animation; and saturation across several fixture apps never blocks input.
- **Gate:** `make check` plus the live fixture suite on trusted merge.
- **Breaking:** the protocol is versioned by its commands and replies and not stable before 0.1.0.
- **Rollback:** revert.
- **Effort:** L · **Depends on:** P1.1, D27, P0.7 · **Owner:** Sebastien Rousseau

#### P1.5. Input and Bindings

- **Problem:** F7, F31; review p. 21.
- **Change:**
  - **Binding table:** precompiled and immutable. The tap callback matches the active mode and modifiers, reserves space for the action, and consumes only a recognised, admitted shortcut. Otherwise it passes the event through.
  - **Callback limits:** repeats and releases are tracked across reloads, and there is no AX work, logging, allocation-heavy work or parsing in the callback.
  - **Tap loss:**
    - On a timeout: reset held state, invalidate unfinished sequences, retry with a bound, and show a degraded mode.
    - On a user disable: respect it and offer a menu action to resume.
    - Revalidate after wake, lock, input-source change and secure text entry.
  - **Fallback:** a keyboard path that needs no tap is verified on each supported release.
  - **Defaults:** VoiceOver's Option-Command, Caps Lock options, input-method chords and native Space gestures are preserved.
  - **Layouts:** choice of logical-character or physical-key binding, and a conflict check.
  - **Composition:** basic binds here; key modes and multi-action binds in P2.5.
- **Files:** `app/Sources/MakiniriPlatform/Input/`.
- **Interface:** `binds { Mod+H { focus-column-left; } }`.
- **Test first:** inject a tap disabled by timeout and assert recovery plus the degraded indicator. Type with a non-US layout, dead keys and IME composition, and assert no swallowed text.
- **Done when:** these tests pass on the candidate.
- **Gate:** live fixture suite.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.6. Parking Implementation

- **Problem:** F5.
- **Change:** implement only the modes and topologies that P0.6 allowed. Every displacement is journalled first (P1.14).
- **Files:** `core/crates/makiniri-layout/src/parking.rs`, `app/Sources/MakiniriOverlay/`.
- **Interface:** `layout { parking "corner" }`, refused with a reason on an unsupported topology.
- **Test first:** the P0.6 gates are encoded as live tests.
- **Done when:** all three gates pass on supported topologies.
- **Gate:** live fixture suite.
- **Breaking:** none.
- **Rollback:** a config switch to "no virtual hiding".
- **Effort:** M · **Depends on:** P0.6, P1.14 · **Owner:** Sebastien Rousseau

#### P1.7. Placement Modes

- **Problem:** F4; review p. 13.
- **Change:**
  - **Immediate:** the default, also used for busy apps, Reduce Motion, unexpected state, modal changes and recovery. It applies the newest meaningful geometry once and verifies the result, with no catch-up animation.
  - **Coalesced AX:** for responsive apps that meet the measured budget. Timing is display-local, with at most one active write per app and a replaceable pending target. Intermediate samples are skipped when behind, and the last target is always flushed.
  - **Manager UI animation:** workspace maps, insertion hints, pending focus and direction feedback are animated by Makiniri. They never claim confirmed focus early.
- **Files:** `app/Sources/MakiniriPlatform/Motion/`.
- **Interface:** `animations { placement "immediate" }`.
- **Test first:** a fixture with a 30 ms write delay never has more than one queued write, and still receives the final target after the animation clock stops.
- **Done when:** coalesced mode is offered only where it beats immediate placement on the P1.13 metrics.
- **Gate:** `perf`.
- **Breaking:** none.
- **Rollback:** immediate mode.
- **Effort:** M · **Depends on:** P1.2, P1.4, P0.2 · **Owner:** Sebastien Rousseau

#### P1.8. Disposition and Rules

- **Problem:** F6, F22; review p. 19.
- **Change:**
  - **Five dispositions:**
    - **Pending:** observed until a deadline, and a transient failure never becomes a rule.
    - **Leave alone:** system prompts, excluded apps and unsupported surfaces.
    - **Attached:** a confirmed sheet, modal child or dependent popup. Its owner stays visible.
    - **Independent float.**
    - **Tile.**
  - **AX taxonomy:** AXSheet is a role; AXDialog and AXSystemDialog are subroles. The owning window is resolved before attaching. Equal min and max are treated per axis, and an unavailable value is distinguished from a confirmed fixed size.
  - **Precedence:** hard exclusions, then the per-window override, then user rules, versioned app quirks, heuristics and a safe fallback. Last-match behaviour is defined per property; open-only placement is separate from live decoration, and oscillating rules are rejected.
  - **Explain:** a "Why here?" with the winning source and the masked alternatives, plus a copyable rule snippet without titles. Editing comes in P2.13.
- **Files:** `core/crates/makiniri-rules/`, `rules/quirks.kdl`, `tests/corpus/`.
- **Interface:** `window-rule { match app-id="com.google.Chrome" subrole="AXDialog"; open-floating #true; }`.
- **Test first:** a sheet fixture must classify as Attached, never Tile.
- **Done when:** the corpus of event sequences and snapshots, with held-out app families and versions, reports per-class recall, false tiles, the unresolved rate and time to a stable decision. Every quirk has an owner, an expiry and a regression test.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.9. IPC and CLI

- **Problem:** F37, F39; review p. 23.
- **Change:**
  - **Transport:** a private per-session directory, restrictive modes, peer credentials (`getpeereid`), single-instance ownership and safe recovery of a stale socket.
  - **Commands:**
    - Each has a request id, a version, an explicit target, an optional `ifRevision` and stable error codes.
    - Acknowledgement is separate from completion, with wait-for-confirmation and a deadline.
    - Outcomes: failure, denied, ambiguous, superseded and partial.
    - Retried requests are deduplicated within a session, and toggles and relative moves are never blindly retried.
  - **Subscription:** a snapshot plus a cursor from one revision, then events after it; a fresh snapshot is offered on any gap. Bounds on line size, nesting, clients and each client's queue; laggards are disconnected without delaying input.
  - **Scope:** explicit window-manager operations only; no raw AX, no shell execution and no captured content.
  - The JSON codec is in-house (D13).
- **Files:** `core/crates/makiniri-ipc/`, `core/crates/makiniri-cli/`.
- **Interface:** `{"v":1,"id":47,"op":"focus","window":"w9","ifRevision":88}`.
- **Test first:** a stale client, a slow subscriber, a disconnected client retrying the same request, and a client without metadata access. The keyboard stays responsive, a repeated move happens once, and no title or capture bytes leak.
- **Done when:** that release test passes and the CLI exit statuses are documented.
- **Gate:** `make check`.
- **Breaking:** the protocol is versioned and not stable before 0.1.0.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.10. Onboarding and Capabilities

- **Problem:** F16, F35; review pp. 6, 26.
- **Change:**
  - **Capability model:** tracked per operation and per target, including "unknown". The host never probes a denied app repeatedly or mistakes denial for bad geometry, and asks only after a user action.
  - **First five minutes:**
    - **Preview:** an example strip of mock windows, with no prompts.
    - **Try:** choose two apps, see a before-and-after list, press "Try layout". Unselected windows stay put, and Release all is always visible.
    - **Learn:** Next, Previous, Move and Undo, with a position indicator like "Design · 2 of 5".
    - **Recover:** Find Window, Reveal, Bring here.
    - **Commit:** extend the scope or release; launch at login is offered separately.
  - **Copy:** "Safari is managed. Mail is outside this layout" for partial access, and "Management paused for this app" when control is lost mid-move.
  - The separate-Spaces setting is read through `NSScreen.screensHaveSeparateSpaces` and its effect explained.
  - The CLI asks the host for status and never acquires a second permission identity.
- **Files:** `app/Sources/MakiniriShell/Onboarding/`.
- **Interface:** `makiniri doctor`.
- **Test first:** a UI test with one allowed app, one denied app, and a permission change during placement.
- **Done when:** the acceptance conditions on review p. 26 pass on a clean 27.3 account, and a screen reader identifies the active window and the available actions.
- **Gate:** UI test on trusted merge.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P0.4, P1.14 · **Owner:** Sebastien Rousseau

#### P1.11. Observation and Replay

- **Problem:** review p. 8.
- **Change:**
  - **Observation:**
    - Subscribe before taking the initial inventory, and merge both streams by incarnation.
    - Notifications are hints and observations are evidence; dirty entries are rechecked.
    - Inventory repair is bounded, for background and LSUIElement apps.
    - Destruction is never inferred from one missing enumeration.
  - **Replay:**
    - Records logical ticks, ordering, command source, capability changes, deadlines, reads and write outcomes.
    - Iteration and tie-breaking are deterministic, and canonical model and effect sequences are compared.
    - Excludes OS handles, wall-clock reads, raw input text and screenshots (P1.17).
    - A minimised failure trace goes into the corpus.
- **Files:** `app/Sources/MakiniriPlatform/Observe/`, `core/crates/makiniri-layout/src/replay.rs`.
- **Interface:** `makiniri debug record <file>`, `makiniri debug replay <file>`.
- **Test first:** replaying a recorded Space-change trace with a missing enumeration must not drop the window.
- **Done when:** replay is deterministic across machines.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.12. Distribution

- **Problem:** review p. 30.
- **Change:**
  - **Package:** the actual .app, the CLI and helpers, with entitlements inspected, Developer ID signing, hardened runtime and secure timestamps, notarised and stapled.
  - **Install:** a fresh account and a quarantined download, offline launch, an upgrade over existing grants, and a changed signing identity.
  - **Distribute:** signed tags, hashes, provenance, release notes, known limits and the exact Corresponding Source. Direct download is supported, and a fully qualified tap until central cask acceptance.
  - **Withdraw:** a fresh advisory or a repaired build, never silently pointing users at an older version.
  - The update feed is deferred (manual releases suffice). If it is added later, it uses exact signed bytes, a trusted key, a channel, a sequence, an expiry, a minimum OS, an approved URL and an artifact hash.
- **Files:** `scripts/release/`, `site/`.
- **Interface:** direct download from makiniri.app; `brew install --cask` once accepted.
- **Test first:** the preflight fails on an artifact whose hash does not match the release notes.
- **Done when:** all four stages pass on a candidate.
- **Gate:** release preflight.
- **Breaking:** none.
- **Rollback:** withdraw stage.
- **Effort:** M · **Depends on:** P0.1, P0.5 · **Owner:** Sebastien Rousseau

#### P1.13. Metrics and Gate Homes

- **Problem:** F28, F43, F45, F52; review pp. 15, 29.
- **Change:** these are provisional targets, accepted or revised after the P0.2 pilot.

| Metric | Gate |
| --- | --- |
| Focus correctness | zero observed wrong recipients in release scenarios |
| Visual response | p95 within two refresh periods for a manager-owned cue; one 120 Hz frame as a stretch goal |
| Interaction | p95 within 100 ms to confirmed focus and usable placement on responsive native fixtures |
| Frame delivery | a 10 ms/s hitch target for manager animations |
| Engine | 0.2 ms p95 for a defined 200-window mix, also run at 10, 50 and 500 |
| Writes | zero at steady state, no duplicate accepted target, retries bounded per reason |
| Resources | below 0.5% of one core and 80 MB resident with the shell off, ten minutes after settling, plus wakeups, power and WindowServer delta |

- **Gate homes.** Where each gate runs:
  - **Pull request:** build, model, replay, ABI, config, IPC and docs checks. These never run untrusted code near signed identities or AX grants.
  - **Trusted merge:** the live fixture suite on isolated test accounts.
  - **Scheduled:** fuzzing, app-version coverage, and energy and resource trends.
  - **Candidate:** one continuous 72-hour run on dedicated hardware, which also covers the 24-hour and 50-wake checks, monitored externally and tied to the signed build hash.
  - **Distribution:** install, upgrade, uninstall and verification.
  - **Reporting:** counts with one-sided 95% bounds (`1 - 0.05^(1/n)`), varied across hosts and sessions.
- **Files:** `core/benches/`, `app/Sources/MakiniriPlatform/Signposts.swift`, `docs/QUALITY.md`.
- **Interface:** none.
- **Test first:** a deliberately slow plan fails `perf`.
- **Done when:** every metric has a published baseline for named hardware, OS build, refresh rate, app version and permission mode.
- **Gate:** as listed.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P0.2, D15 · **Owner:** Sebastien Rousseau

#### P1.14. Recovery Journal and Rescue

- **Problem:** F20, F24, F41; review pp. 11, 18.
- **Change:**
  - **Journal:** before the first risky park, persist a compact record of the generation, identity evidence, previous reachable frame, prior native state, display reference and reason.
    - It is marked pending before the operation is sent, and observed after verification.
    - It is updated only when ownership changes, and holds no animation samples.
    - It is stored in a private directory with atomic replacement, a retained previous generation, a schema version and migrations.
  - **Rescue controls:**
    - **Pause:** stop automatic changes and remove covers.
    - **Reveal:** return to the window's workspace.
    - **Bring here:** move the window, with an inverse operation recorded.
    - **Release all:** respect later user changes.
    - **Undo layout:** never undo document edits or take over Command-Z.
  - **Find Window:** a text and icon map that needs no capture permission.
  - **Restore without guessing:** after a restart, only strong, unambiguous evidence matches a window. Two equal candidates go to a chooser, and nothing is matched by title alone.
  - **Safe start:** the recovery record is read before the config is loaded, and the safe start only takes an inventory and rescues. If the journal cannot be written, no new risky placement starts.
  - **Last arrangement:** a local action that previews only the windows Makiniri changed, with reasons.
- **Files:** `core/crates/makiniri-layout/src/recovery.rs`, `app/Sources/MakiniriShell/Rescue/`.
- **Interface:** `makiniri rescue list|reveal|bring-here|release-all|undo`.
- **Test first:** interrupt before the write, after dispatch and after acknowledgement. On restart, every known survivor is reachable or listed with a reason and a next action, and repeating the rescue makes no extra moves.
- **Done when:** that test and the fault-injection set pass: truncated file, full disk, stale state after a downgrade, two instances racing, a changed bundle version and a corrupted record.
- **Gate:** `make check` (model), live suite (host).
- **Breaking:** none.
- **Rollback:** Release all.
- **Effort:** L · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.15. Focus Intent

- **Problem:** F17; review p. 7.
- **Change:**
  - **What is recorded, separately:** requested focus, frontmost application, observed focused window and modal owner.
  - **Indicator:** the ring shows only on confirmed focus, with a subtle pending indicator and a bounded failure path.
  - **Late results:** a success reply claims nothing on its own. One bounded recovery is allowed only if it is attributable and no newer action exists.
  - **Sheets:** a child sheet is the input surface while its parent anchors the layout.
  - **Activation:** a direct app switch to a parked window reveals its workspace. For a close Makiniri started, prefer a neighbour on the current workspace.
  - **Focus follows mouse:** never fires because a tile moved under the pointer.
  - **Testing:** with harmless fixture keystrokes only. Printable input is never buffered or replayed.
- **Files:** `core/crates/makiniri-layout/src/focus.rs`, `app/Sources/MakiniriPlatform/Focus/`.
- **Interface:** IPC event `focus` with `requested`, `confirmed` and `failed` states.
- **Test first:** the five-step sequence on review p. 7, with intents 41 and 42.
- **Done when:** zero wrong recipients across fast focus, repeat, close and app activation.
- **Gate:** live fixture suite; candidate stop condition.
- **Breaking:** none.
- **Rollback:** narrow the mode and show pending focus.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.16. Display Transaction

- **Problem:** F19, F27; review p. 17.
- **Change:**
  - **Coordinates:** global logical points, top-left origin in the AX coordinate system. AppKit rectangles are converted in one adapter, and per-display backing conversion is used.
  - **Transaction stages:**
    - **Begin:** advance the epoch, stop dispatch, cancel overlay work.
    - **Stabilise:** wait for a complete inventory within a deadline, collapse mirrors, suspend on an empty inventory.
    - **Reassign:** match displays by a hierarchy of identifiers; ask when the mapping is uncertain.
    - **Commit:** one batched migration, then re-read.
    - **Reconnect:** untouched workspaces return home; workspaces the user edited keep their new home and offer Undo.
  - **Spaces policy:** the first release qualifies one active native Space per display with separate Spaces on. A native full-screen window is suspended, and its slot is restored after exit is observed.
- **Done (2026-12-19, D29):** the first slice: `displays KEY X Y W H GAP ...` (`crates/makiniri-layout/src/layout_displays.rs`), `Tiler.rearrange` and the 0.5 s settle (`app/Sources/Tiling/Screens.swift`, `TilingController.displaysChanged`); tests `layout::displays::tests`, `input::tests::the_reducer_takes_input_and_a_display_change_is_a_new_epoch`, `aDisplayGoneLendsItsWindowsAndTheyGoHomeWhenItReturns`. Open: the edited-workspace rule, mirrors, matching beyond the display number, Undo, a real second display.
- **Files:** `crates/makiniri-layout/src/layout_displays.rs`, `app/Sources/Tiling/Screens.swift`, `app/Sources/Tiling/Tiler.swift`.
- **Interface:** the `displays` command (D27); the epoch is the reply's `revision`.
- **Test first:** move a dirty editor during a drag, unplug the display, switch a native Space during wake, and reconnect through another port with the Dock moved. No old rectangle is applied to the new arrangement.
- **Done when:** that test passes.
- **Gate:** live suite; candidate run.
- **Breaking:** none.
- **Rollback:** Pause.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.17. Privacy and Presentation Mode

- **Problem:** F33; review p. 25.
- **Change:**
  - **No raw titles in state:** title-specific rules need a local opt-in with a preview.
  - **Traces:** record action ids, timings and results, with session-local aliases.
  - **Diagnostics:** bounded, previewable and saved locally.
  - **Network:** no background request without a disclosed policy.
  - **Presentation mode:** one control that turns off previews and capture-backed effects, hides titles and switches to an icon-only list. Cached surfaces are cleared on lock, user switch, permission loss and sensitive-context changes.
  - Never claim overlays are invisible to recorders (`NSWindow.SharingType.none` is a legacy constant).
- **Files:** `app/Sources/MakiniriShell/Privacy/`.
- **Interface:** menu "Presentation mode"; `makiniri presentation on|off`.
- **Test first:** a synthetic sensitive marker behind a floating panel never appears in a proxy, a preview, state, a trace or an export.
- **Done when:** that test and an offline first session pass.
- **Gate:** live suite.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** S · **Depends on:** P1.11 · **Owner:** Sebastien Rousseau

#### P1.18. Head-to-Head Workflows and Pilot

- **Problem:** F14, F36, F45; review p. 27.
- **Change:**
  - **Workflows,** each run on the same Mac with competitor versions and defaults recorded:
    - Write and refer, against native macOS, OmniWM, paneru and rift.
    - Close a temporary window.
    - Switch virtual workspaces, against OmniWM, AeroSpace and Nehir.
    - Change desks, against Stay and Moom.
    - Present privately.
  - **Pilot:** 12 recruited people (first-time tilers, experienced switchers, keyboard, trackpad and assistive-technology users), with rotated order, equal practice, synthetic documents and explicit consent. First-run discovery is tested separately from practised speed.
- **Files:** `docs/research/workflows.md`, `docs/research/pilot.md`.
- **Interface:** none.
- **Test first:** not applicable (a study).
- **Done when:**
  - 10 of 12 try, find, undo and leave within five minutes, with zero high-harm incidents.
  - Every subgroup failure is investigated.
  - Seven-day retention is asked.
  - Losses are reported alongside wins.
- **Gate:** the pilot report is attached to the first public candidate.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** M · **Depends on:** P1.14, P1.15, P1.10 · **Owner:** Sebastien Rousseau

#### P1.19. niri Import Subset

- **Problem:** F15.
- **Change:**
  - A dry-run importer that recognises a tested subset of niri config (`layout`, `binds`, `window-rule`) and prints a line-by-line report of what is unsupported.
  - App ids, modifier names and actions are translated only where the mapping is known.
  - Spawn, environment and include are never executed or imported during preview.
- **Files:** `core/crates/makiniri-config/src/import_niri.rs`.
- **Interface:** `makiniri config import-niri <file> --dry-run`.
- **Test first:** a pinned niri config corpus whose expected report is a snapshot.
- **Done when:** the corpus passes.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** S · **Depends on:** P1.3 · **Owner:** Sebastien Rousseau

Open P2 items are dispositions. Each gets a full block (test first,
files, interface, effort) when it moves to Next. Order: gestures (after
P0.8); floats, full screen and tabs; drag; ring and MRU; wishlist;
overview previews; capture motion, if qualified; the shell under D14
(P2.8 to P2.13); plugins last, under D9.

#### P2.1. Capture motion

- **Change:** Experiment only: qualified interactions with explicit opt-in.
- **Done when:** Promotion rule from review p. 13 met.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.

#### P2.2. Trackpad gestures

- **Change:** Full mapping after P0.8; begin, track, release and cancel contract.
- **Done when:** No swallowed half-sequence reaches the Dock over 1,000 trials on several hosts.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** P0.8

#### P2.3. Overview

- **Change:** Accessible text and icon window map moves to P1.14 (Find Window); live previews only for eligible surfaces.
- **Done when:** Find Window works with no capture permission.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.

#### P2.4. Floats, full screen, tabs

- **Change:** Float, modal and native full-screen coexistence first; tab stacks later.
- **Done when:** Parity rows ticked with tests.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.

#### P2.5. niri wishlist

- **Change:** Scratchpad and multi-action undo first; sticky floats with one owner; portrait layout after a pilot.
- **Done when:** Each has a test and a manual page.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.

#### P2.6. Drag

- **Change:** Clear insertion target; Escape restores; keyboard equivalent for every drag.
- **Done when:** UI tests per path.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.

#### P2.7. Ring and MRU

- **Change:** Confirmed-focus cue early; opt-in switcher separate from native app switching.
- **Done when:** Cancel returns to the previous focus.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.

#### P2.8. Bar

- **Change:** Menu extra first; persistent bar after testing Dock, notch, auto-hide, full screen, screen sharing.
- **Done when:** Idle budget held with the bar on.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** D14 entry condition

#### P2.9. Launcher

- **Change:** Windows and actions first; file index and clipboard later.
- **Done when:** Cold and warm query-to-first-result measured.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** D14 entry condition

#### P2.10. OSDs and events

- **Change:** Layout feedback and Makiniri's own event list; Full Disk Access history removed.
- **Done when:** No duplicate of system HUDs.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** D14 entry condition

#### P2.11. Status and dash

- **Change:** Read-only status and links to system controls first; evidence per permission.
- **Done when:** Each tile names its permission and fallback.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** D14 entry condition

#### P2.12. Theming

- **Change:** Accessible accents first; editor integrations preview a diff and roll back per file.
- **Done when:** Round-trip preserves user edits.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** D14 entry condition

#### P2.13. Settings

- **Change:** Pause, rescue, bindings and rule preview early; full editor after include and comment round-trip.
- **Done when:** Round-trip test passes.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** D14 entry condition

#### P2.14. Plugins

- **Change:** Declarative widgets and a restricted broker before any language (D9).
- **Done when:** Broker test with a hostile client passes.
- **Gate:** set when the item moves to Next.
- **Breaking:** none expected; config is versioned (Release Map).
- **Rollback:** the item ships behind its own setting, off by default.
- **Depends on:** D9

### Release Map

| Release | Phase | Items | Breaking | Categories Lifted | Target |
| --- | --- | --- | --- | --- | --- |
| 0.0.1 (internal) | P0 | P0.1, P0.5, P0.7, P0.9 (documents), P0.11, read-only P0.4, capability slice of P1.10. Done when: licence and governance in place; Rust and Swift build; signed app with permanent bundle id; Start Tiling, Stop Tiling and Capability Report; two fixture apps; zero AX writes before Start Tiling; per-app capability with unknown; private-symbols-off build; OmniWM study; 27.2.1 baseline; clean and upgraded 27.3 verified; `make check` passes. With D17 and D18, also tiling in Makiniri.app, with its first-run slices: first slices of P1.4, P1.5, P1.8 and P1.14 on the main display. No animation, parking, config parser or shell | No | Security and Supply Chain | 2026-12 to 2027-01 |
| 0.0.1 (first public release, D23; numbered 0.0.1 by D31) | P0 and P1 | Section 10 in full. Code: P1.4 AX notifications in place of the poll, P1.14 recovery journal (restore after a crash, not only on quit), P1.11 observation, P1.10 onboarding and capabilities, P1.13 gate homes, P1.12 signed and notarised installer with Corresponding Source, P1.17 presentation mode, P0.7 remaining controls. Evidence: P0.2 latency study, P0.11 27.3 comparison, P0.10 competitor runs, P1.18 workflows and pilot, the display matrix (D15) | No | All | when section 10 passes; not dated |
| 0.0.3 (internal) | P0 | P0.3 and P0.6, two decision records | No | Performance and Resources | 2027-02 |
| 0.0.4 (internal) | P1 | P1.1, D27, essential P1.5: one strip, fixed presets, explicit focus, float, one-step undo, Release all | No | Architecture and Features | 2027-02 |
| 0.0.5 (internal) | P1 | Workspaces, P1.16 reconnect, P1.14 recovery, app policy, first P1.9 inspection commands | No | Verification and Reliability | 2027-03 |
| 0.0.6 (internal pilot) | P1 | Installer, P1.10 onboarding, documented commands, recovery help, instrumentation; P0.8 in parallel | No | Product, DX and Observability | 2027-03 |
| 0.0.7 to 0.0.20 | P1 | Re-planned after 0.0.2 (D23). Before D23: remaining P1 items to the first public candidate, gated by section 10: P1.2, P1.3, P1.6, P1.7, P1.12, P1.13, P1.15, P1.17, P1.18, P1.19, and P0.10 before the candidate | No | All | re-estimated after 0.0.6 |
| 0.0.21 onwards | P2 | Parity items P2.1, P2.2, P2.3, P2.4, P2.5, P2.6, P2.7; then the shell under D14: P2.8, P2.9, P2.10, P2.11, P2.12, P2.13; P2.14 last, under D9 | Config versioned | Product, DX and Observability | options, not commitments |

Dates are Inferred for one maintainer running one host integration task and
one model or test task at a time. The June 2027 launch is no longer a
commitment. It is re-estimated after 0.0.6, from how many full app workflows
one week of maintenance can sustain.

**This week:**
1. Done 2026-12-18: PR #1 green and merged, `v0.0.1` signed and released by the owner; 0.0.2 opened as PR #4 with the recovery journal (P1.14) first.
2. P0.11 before the restart: grant, record, back up; then upgrade to 27.3 and record again.
3. Finish the P0.7 fixture controls and review the P0.9 study.

## 8. Risks and Trade-offs

| Risk or Trade-off | Likelihood | Impact | Mitigation | Trigger to Act |
| --- | --- | --- | --- | --- |
| Keystroke delivered to the wrong window | Medium | High | Focus intent with confirmation (P1.15); stop condition in section 10 | Any reproducible wrong recipient |
| A window becomes unreachable | Medium | High | Journal before parking; rescue; safe start (P1.14) | Any survivor not reachable or listed |
| Capture motion shows stale or wrong content | High | Medium | Experiment only; immediate placement is the baseline (P0.3) | Failed composition or input test |
| Parking leaks pixels or input on a topology | Medium | High | Three gates per topology; disable virtual hiding where no solution exists (P0.6) | Gate failure |
| Apple removes or restricts a private surface | High | Medium | Six-state inventory and a private-symbols-off build in CI (P0.4) | State changes on a new build |
| Per-app control on 27.3 confuses users | Medium | Medium | Partial capability model and plain copy (P1.10) | Pilot users cannot explain why an app is unmanaged |
| In-house KDL and JSON cost more than budgeted | Medium | Medium | Built-in defaults first; narrow config subset; differential oracle in development if approved (D13) | Parser work exceeds one release |
| Shell swamps the window manager | High | High | D14 entry condition; shell restartable and off during soaks | Shell work before two qualified candidates |
| Test hardware insufficient | High | Medium | D15 second Mac, isolated from signing | P0.2 or P0.6 blocked on hardware |
| Permission friction | High | Medium | Ask after a user action; each capability optional where possible; measured with a recruited first-run cohort, not opt-in bundles (F45) | Pilot first-run failures above 2 of 12 |
| Name conflict | Low | Medium | Diligence before the public candidate (P0.5) | A search hit or maintainer objection |

## 9. Not to Build

- **Cut** native Space mutation and the Dock scripting addition: D3.
- **Cut** the timed `AXEnhancedUserInterface` toggle: F23.
- **Cut** "clicks on covers pass to the desktop" and any claim that covers give privacy: F25.
- **Cut** restoring windows by app id and title alone: F20.
- **Cut** Full Disk Access notification history: F34.
- **Cut** a plugin language runtime for the public pilot: D9, F38.
- **Cut** paste-compatibility with niri config: F15; replaced by the import subset (P1.19).
- **Cut** the notification-only update feed for now: manual releases suffice (P1.12).
- **Cut** a lock screen, login window, notification replacement, Intel support and telemetry: unchanged from plan 1. The App Store build stays cut: D31 brought it back, and D32 removed it again once the sandbox probe showed a sandboxed build cannot move windows (2026-12-20).

**Unchanged and still out of scope:** Linux support (niri exists there), any framework dependency such as an ECS (F8).

## 10. Definition of Done

The plan is complete when:

- every Engineering Scorecard category and every Repository Standard category
  meets its 10/10 bar on the default branch;
- every bar's gate is a required status check;
  for a gate that cannot run on a pull request, required evidence on the
  candidate instead (F52): pull-request checks are required statuses;
  trusted-merge, scheduled and candidate runs are attached to the signed
  build they ran on (P1.13);
- the last two releases kept every category (no waivers);
- every claim in the README and docs points to the test or benchmark that
  proves it;
- the ceilings in section 5 are lifted or still recorded with their reason.

A candidate is published only when its supported workflows have evidence and
its limits are understandable:

| Release Decision | Required Evidence on the Candidate | Action if Missing |
| --- | --- | --- |
| Stop release | No reproducible wrong-recipient input, unreachable manager-owned survivor, exposed sensitive content or uncontrolled frame loop on supported paths | Fix and retest, or remove the behaviour and retest the safe baseline |
| Restrict mode | Capability and topology matrix including no capture, no private symbols, revoked access and an unsupported arrangement | Disable the unqualified mode by default, with the alternative and a precise reason |
| Qualify default | Onboarding, recovery, native app interactions, accessibility and long-run tests pass with counts and caveats | Continue a limited pilot; document exclusions |
| Promote motion | Matched comparison against immediate mode; first visual and safe-interaction latency; no new input, exposure or reachability failure | Keep immediate or coalesced placement |
| Publish | Signed installer, Corresponding Source, tested upgrade and rollback, docs, supported versions, issue templates, a compatibility owner | Hold the release; keep the last working version |

Each claim records its scope, test id, build and environment, observation,
failure count, evidence location, unresolved cases, fallback and retest
trigger.

## 11. Method and Evidence

- **Read:**
  - niri at `87b8944`; dux-shell at `5ec2cc9`.
  - rift, paneru, OmniWM and AeroSpace sources.
  - yabai issues, Loop PR #1162 and Apple forum threads, all on 2026-12-16.
  - Makiniri Design Review (36 pages, 2026-12-16), read in full; its 71 sources are listed there and were not re-fetched for this plan.
- **Checked from the review:**

  | Claim | How It Was Checked | Result |
  | --- | --- | --- |
  | macOS 27.3 build 26C62 released | `softwareupdate --list` | Verified |
  | Dev machine is a MacBook Neo | `system_profiler SPHardwareDataType` (`Mac17,5`) | Verified |
  | Nearest-rank p99 of 200 is sample 198 | `ceil(0.99 * 200)` | Verified |
  | Zero failures in 50 trials gives a 5.82% upper bound (0.30% for 1,000) | `1 - 0.05^(1/n)` | Verified |
  | Three 4K BGRA frames are 94.9 MiB | `3840 * 2160 * 4 * 3 / 2^20` | Verified |
  | Critically damped error -1, velocity 2 crosses zero at t = 1 | closed form `(t - 1)e^-t` | Verified |
  | Nehir exists | `gh search repos nehir` (`apphane-dev/nehir`, 363 stars) | Verified |
  | KDL v2 boolean syntax, AX role and subrole taxonomy, GitHub 6-hour job limit | review sources 44, 14, 15, 66 | Claimed |

- **Not done:**
  - No window was moved except the fixtures'; no layout code exists.
  - CI has not run: there is no GitHub repository yet.
  - No latency measured.
  - No trademark search.
  - The review's Apple documentation sources were not re-read.
- **Assumptions ledger** (each changes the plan if false):
  - The Rust core can stay standard-library only at an acceptable cost (D13).
  - One native Space per display with separate Spaces on is enough for the first release.
  - A second test Mac is available by 0.0.2 (D15); until then P0.2, P0.3, P0.6 and P0.10 wait.

| Command | Result | Date |
| --- | --- | --- |
| `softwareupdate --list` | macOS 27.3 (26C62) offered | 2026-12-16 |
| `system_profiler SPHardwareDataType` | MacBook Neo, `Mac17,5` | 2026-12-16 |
| `gh search repos nehir` | `apphane-dev/nehir`, 363 stars | 2026-12-16 |
| `git log -1` in `makiniri` | `54a962f` plan 1, signature G | 2026-12-16 |
| `make check` | all gates passed (7 Rust, 10 Swift tests) | 2026-12-16 |
| `make check` | all gates passed (37 Rust, 25 Swift tests; Swift 100% coverage) | 2026-12-17 |
| `open --stdout ... Makiniri.app --args --report` | no grant: 5 of 5 apps denied, -25211 | 2026-12-16 |
| `makiniri-fixture-driver move A 300 200`, `move B 900 260` | applied, applied | 2026-12-16 |
| `gh repo view sebastienrousseau/makiniri` | not found: the name is free | 2026-12-16 |
| strip preview, by the owner: Option-Command-H/L, Shift-H/L, R, Q | focus, move and width work; quit restores the fixtures to their launch size (400 by 260) | 2026-12-16 |
| Makiniri.app Start Tiling on the owner's apps, by the owner | works; Control-Option-R was taken from kitty | 2026-12-17 |
| the same after `201875a` (arrows; width on Option-Command-Up), by the owner | works | 2026-12-17 |

## 12. Family Members

| Repository | Role | Latest Release | Plan Coverage |
| --- | --- | --- | --- |
| `makiniri` (owner per D10) | lead: core, app, shell, CLI, fixtures, site | none | this plan |

## 13. Sources

Repository facts read on 2026-12-16 with git, gh and system tools. Outside
sources checked on the same day.

- Read: Makiniri Design Review, 2026-12-16, 36 pages (owner-supplied)
- Read: niri, https://github.com/niri-wm/niri
- Read: Dux Modular Shell, https://github.com/duxlabs-dev/dux-shell
- Read: rift, https://github.com/acsandmann/rift
- Read: paneru, https://github.com/karinushka/paneru
- Read: OmniWM, https://github.com/OmniNull/OmniWM
- Read: Nehir, https://github.com/apphane-dev/nehir (existence and description only)
- Read: AeroSpace guide, https://nikitabobko.github.io/AeroSpace/guide
- Read: yabai issues, https://github.com/asmvik/yabai/issues/2853
- Read: Loop PR, https://github.com/MrKai77/Loop/pull/1162
- Claimed: Apple platform documentation and release notes cited in the review (its sources 01 to 39, 58 to 71)
- Claimed: Apple developer forums 819406, 845559, 849969, 858698
- Unverified: published AX set-frame latency figures (none found)

## 14. Plan History

| Plan Version | Date | Change |
| --- | --- | --- |
| 4 | 2026-12-20, late night | Performance re-scored 7 (lifts 6 and 7); "shown" and `make perf`; item 13 added; work moves to `feat/v0.0.2`; PR #5 waits on its CI |
| 3 | 2026-12-20, night | D33 merges 0.0.1 and supersedes D25; real-app latency measured and the glide fixed (section 1); item 12's second cause |
| 3 | 2026-12-20 | Re-scored 6.6 and 6.9; the release renumbered 0.0.1 (D31, superseding D30); "Left to Do" in section 1 lists every remaining item and who carries it |
| 3 | 2026-12-16 | Second review: go for 0.0.1. D5, D10, D11, D15 made; D16 (SwiftCore) opened; F48 to F56 added; P0.10 and P0.11 added; P0.4, P0.7 and P0.9 corrected; section 10 gate homes clarified; 0.0.1 under way against standards v0.0.22 |
| 2 | 2026-12-16 | Rewritten after the Makiniri Design Review. Recovery-first scope; P0.6 to P0.9 and P1.14 to P1.19 added (P0.9, the OmniWM and Nehir study, at the owner's request); F46 and F47 on OmniWM added; six internal builds; F15 to F45 added; F2 and F10 corrected; D13 (zero dependencies kept) and D14 (shell committed with an entry condition) made; D15 opened |
| 1 | 2026-12-16 | First plan, from the research of 2026-12-16, before the first commit (`54a962f`) |
