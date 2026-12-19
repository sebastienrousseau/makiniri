<!-- SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# OmniWM and Nehir study (plan P0.9, documentary half)

Scope: a reading of OmniWM at commit `40f96d9565dea9b843846a3cd016b49a7f2197e3`
(`OmniNull/OmniWM`, `git pull --ff-only` reported it current on 2026-12-16), Nehir
at commit `4c7c391367ae08cb658107283b77ed5310635be4` (`apphane-dev/nehir`, shallow
clone), and OmniWM's GitHub issues as listed on 2026-12-16. Nothing here was run or
measured. Live benchmarking on isolated hardware comes later (plan D15).

Tags: **Read** means read in source or docs at the commits above. **Claimed** means
their docs or maintainers assert it and this study did not verify it. **Inferred**
means our conclusion from what we read.

Most of OmniWM's developer documentation moved out of `docs/`:
`docs/ARCHITECTURE.md` and `docs/IPC-CLI.md` are redirect stubs pointing to
`website/src/content/docs/developers/architecture.md` and
`website/src/content/docs/reference/cli/`, which is what we read (Read).

## Licence

- `LICENSE` is the FSF GPL version 2 text, 281 lines (Read: heading and ending
  checked, not diffed against the canonical file).
- `README.md` states "GNU General Public License v2.0-only" (Read).
- Every source and test file header we counted says `GPL-2.0-only`: 3,664 SPDX
  lines across `Sources/` and `Tests/`, and no other identifier (Read). The header
  is enforced by SwiftFormat's `fileHeader` rule
  (`website/src/content/docs/developers/architecture.md`, Read).
- We found no "or (at your option) any later version" grant for OmniWM itself
  (Read: a grep of the whole tree matched only the GPL's own terms and
  how-to appendix in `LICENSE`, and an SPDX identifier list in
  `Scripts/OmniWMCatalogTool/CatalogLicense.swift`).
- Conclusion: OmniWM is GPL-2.0-only, not "or later" (Read). GPL-2.0-only code
  cannot be combined with GPL-3.0-or-later code, so **no OmniWM or Nehir code, not
  even a short snippet, may enter Makiniri** (Inferred; not legal advice, confirm
  under P0.5). Ideas, behaviour and measured facts are what this study carries over.
- Nehir is also GPL-2.0-only (`NOTICE.md`, Read). Its `LICENSE` heading reads
  "Version 2.0-only, June 1991", an edited copy of the FSF text (Read). Nehir
  marks each file `Provenance=upstream-derived` or `nehir-original` in an SPDX
  comment, driven by `.provenance.json` (`NOTICE.md`, Read).
- OmniWM's test fixtures include 118 AX dumps vendored from AeroSpace at
  `d56e1637` (`Tests/OmniWMTests/Fixtures/AeroSpaceAxDumps/PROVENANCE.md`, Read).
  AeroSpace's own licence was not checked in this study.
- Bundled third-party code: vendored Luau (MIT), Material Color Utilities (Apache
  2.0), a prebuilt GhosttyKit xcframework, and one Swift package, `swift-toml`
  (`README.md`, `Package.resolved`, Read).

## Learn, match, outshine

| Area | What OmniWM does (evidence: path or issue #) | Learn | Match | Outshine (the Makiniri plan item and the measurement that would prove it) |
| :--- | :--- | :--- | :--- | :--- |
| Focus | Every focus request is an `Intent` in a 256-entry ring; the AX echo is classified as `echoOf`, `lateEcho` (within 1 s) or `external`, and only `external` counts as the user's choice. Requests settle in 100 ms, retry, then expire through a timing wheel that posts back into the event queue. Origins merge, keyboard beating pointer hover beating focus-follows-mouse (`architecture.md` sections 3.7, 4.5, Read). Focus-without-raise is called "a best-effort ordering contract" (same file, Read). Open bugs: modal flicker in Excel (#1574), clicks stop reaching the focused window (#1462), bar click focuses the other monitor (#1566) (Read). | Echo classification is the right shape: our own writes must not look like user input. Origin precedence stops a hover from downgrading a keyboard request (Inferred). | Requested, confirmed and external focus as separate states; deadlines delivered as events, not callbacks. | P1.15: record requested, frontmost, observed and modal owner separately, and show a pending ring until confirmed. Proof: zero wrong recipients across the P1.15 release scenarios, including an Excel-style modal and the #1462 click case, plus confirm latency p50/p95 per app (P1.13). |
| Rules and classification | `WindowRuleEngine` applies structural gates before any rule: help tags and input methods are always external, a parented window is always external, high-level windows need an exact user rule with role and subrole, and missing AX evidence defers rather than guesses. Decisions carry `source` and `heuristicReasons` (`architecture.md` section 4.7, Read). A differential test runs the real engine over 118 AeroSpace AX dumps with a written note on every divergence (`Tests/OmniWMTests/AeroSpaceCorpusTests.swift`, Read). | Defer on missing evidence; keep a corpus where disagreement with a peer is documented, not silently "fixed" (Read). | Structural gates that no broad rule can override; a recorded reason on every decision. | P1.8: five dispositions with a "Why here?" answer and a copyable rule snippet. Proof: a confusion matrix over our own captured corpus (P0.7 fixtures plus the capability report in `docs/research/baseline/`), with the error rate published per class. |
| Permissions | Accessibility and Input Monitoring are required before bootstrap; Screen Recording and Full Disk Access are optional and only remove named features (thumbnails, Hidden Bar). A "don't ask again" choice for Screen Recording is stored (`help/known-limitations.md`, `architecture.md` section 2, Read; #1048). | Name exactly what each missing permission removes (Read). | Only Accessibility required at first run; everything else degrades with a stated loss. | P1.10: a reversible first five minutes and a per-app capability model. Proof: fresh-account runs where preview, try, learn, recover and commit pass with each optional permission denied, timed from first launch to first tiled window. |
| Parking and hiding | Inactive windows are moved to a display edge leaving a 1 pt sliver; the resolver tries the requested edge, the opposite edge, then outer edges of other displays, scoring overlap (`Sources/OmniWM/Core/Layout/SideHiding.swift`, Read). Optional masks cover the sliver (`settings-reference.md`, Read). Windows on inactive native Spaces are never parked (`architecture.md` section 4.10, Read). Issues: parked slivers keep windows in WindowServer composition (#644), Safari audio hitch at park time (#739), visible borders at edges (#939), masks inside the screen with a side Dock (#715), parked windows bleeding onto neighbours fixed by a "staircase" display layout (#1030) (Read). The maintainer says macOS forbids fully off-screen windows (#644, Claimed). | Parking has costs beyond pixels: composition CPU, audio, Dock and neighbour bleed (Read). | Never park on an inactive native Space; keep a cover option. | P0.6 and P1.14: allow a parking mode per topology only after it passes the pixel, input and recovery gates, and journal every park first. Proof: WindowServer CPU with N parked windows, audio dropouts during park with Safari playing, and sliver visibility, each measured per topology in the P0.6 matrix. |
| Motion | Closed-form critically damped springs (damping 1.0, stiffness 800), cubic easing for BSP, exponential inertia (0.997) seeded from an 80 ms swipe history; per-frame ticks run outside the single writer, with the committed offset as anchor (`architecture.md` sections 3.9, 4.12, Read). Honours macOS Reduce Motion live (same, Read). Open: App Nap jitter when no UI surface is shown (#1562), same-PID Chrome windows starved for 109 ms at 120 Hz (#1540, Claimed by reporter with traces). | Animation needs an explicit exemption from the commit path, and per-app write fairness (Read, #1540). | Reduce Motion honoured live; display-linked ticks only while moving. | P1.4 and P1.13: a bounded AX executor that rotates order within one process. Proof: worst per-window frame gap during a 120 Hz swipe across two same-app windows, and tick interval p99 with every Makiniri surface hidden. |
| Gestures | Raw multitouch frames from the private `MultitouchSupport` framework drive one idle, armed, committed state machine that resolves five modes: scroll, workspace switch, Overview, move, resize (`architecture.md` section 4.6; `docs/spikes/spatial-camera-overview.md`, Read). The spike rejects private window transforms because hit-testing stays at the old geometry (Claimed). | Decide the gesture's owner and axis once, early, then keep it (Read). | One state machine per gesture with cancellation. | P0.8 and P1.5: one complete gesture with owner, interruption and release before committing to trackpad support. Proof: misrecognition rate across finger counts (compare #1441) and release-to-settle latency at 60 and 120 Hz. |
| Multi-display | Requires "Displays have separate Spaces"; if off, management pauses and an unreadable setting fails open (`known-limitations.md`, `architecture.md` section 4.10, Read). Two maps: the macOS arrangement for placement (users are told to build a staircase) and an OmniWM routing grid for direction, saved per set of displays (`guides/multi-monitor.md`, Read). Wake and display changes apply the first usable topology sample, then reconcile on a matching second sample (`architecture.md` section 3.5, Read). Display UUIDs can change by port (same guide, Read). | Topology changes need two samples before destructive decisions (Read). Asking users to rearrange their displays is a cost (Inferred). | Per-display-set arrangements; separate Spaces as a stated requirement. | P1.16: begin, stabilise, reassign, commit, reconnect with a display epoch. Proof: the P1.16 stress case (unplug, sleep, replug on another port) with zero lost windows and the same arrangement restored, without a staircase requirement. |
| Recovery | A graceful quit restores windows with a 2 s deadline (`Sources/OmniWM/Core/Controller/ServiceLifecycleManager+UserStop.swift`, Read). A "Rescue Off-Screen Floating Windows" command clamps tracked floating windows back on screen (`reference/cli/commands.md`, Read). A restore catalog rematches windows after restart (`architecture.md` section 3.3, Read). `FatalCapture` is not a process-wide trap handler (same, Read). We found no out-of-process helper that rescues windows after a crash (Inferred from source search). Nehir tells users to recover from a force quit with the macOS Fill and Centre shortcuts (Nehir `README.md`, Read). | A crash or `kill -9` leaves parked windows at the edge; the in-process rescue cannot help then (Inferred). | Graceful-quit restore with a deadline; a rescue command. | P1.14: a journal written before each park, and a rescue that works with Makiniri dead. Proof: `kill -9` during a park in every P0.6 topology, then time until every window is visible again with no user action beyond relaunch or one command. |
| IPC and CLI | Unix socket, NDJSON, 64 KiB lines, off by default; socket `0600`, peer UID check, plus a token in a `0600` secret file; window IDs are session-scoped and opaque. Mutating commands enter the same single-writer queue as hotkeys; event channels stream with reconnect; a shared manifest drives completions; generated wire encoders are checked in CI (`reference/cli/overview.md`, `architecture.md` section 4.8, `CONTRIBUTING.md`, Read). The docs say any same-user process can read the secret (Read). | Commands through the same queue as keys; one manifest for parser, docs and completions (Read). | Off by default, owner-only socket, opaque session IDs, completions for zsh, bash, fish. | P1.9: request ids, revisions, acknowledgement versus completion, race-free subscription and client scopes. Proof: the P1.9 release test, including a subscriber that never misses the event between snapshot and subscribe. |
| Shell features | Beyond tiling: Luau shell with widgets, command palette, clipboard history, Ghostty quake terminal, Hidden Bar, Wi-Fi and per-app volume bridges, app theming, Overview, Keep Awake (`README.md`, `architecture.md` section 1, Read). About 365,000 lines of Swift under `Sources/` (Read, `wc`). The 0.9 to 1.0 roadmap plans to "debloat" (#1236, Read). Clipboard history persists to disk (`architecture.md` section 4.13, Read). Shell and bar issues are the second largest closed category (below). | Breadth costs maintenance and bug surface; the roadmap itself says so (Read, #1236). | Do not match the shell. Match only the window-manager core. | P1.18 and P1.17: win the five head-to-head workflows on core behaviour, and store no titles or clipboard contents. Proof: P1.18 workflow results with losses disclosed; P1.17 synthetic secrets absent from state, traces and exports (OmniWM traces can hold titles, `CONTRIBUTING.md`, Read). |
| Testing | 1,402 Swift test files and 12,402 `func test` declarations (Read, grep). Live, private-API and timing tests compile only with `OMNIWM_LIVE_CHECKS`; CI shards serial XCTest four ways; an ARC audit fails on any retain in the shell core workload; an event-intake replay test exists (`CONTRIBUTING.md`, `Tests/OmniWMTests/EventIntakeReplayTests.swift`, Read). Invariant violations assert only in Debug (`architecture.md` section 3.4, Read). No fuzzing setup found (Read: no `.clusterfuzzlite/`). Contributors are asked to "avoid additional source comments" (`CONTRIBUTING.md`, Read). | Split machine-dependent tests from the default gate rather than skipping them (Read). | Corpus tests with documented divergences; replay of recorded intake. | P1.4 and P1.13: a pure `step(state, input, tick_ns)` reducer with property tests and replay, fuzzed config and IPC parsers. Proof: replaying the same input gives the same decisions and reasons; invariants checked in release builds too. |
| Supply chain | Developer ID signed and notarised releases; GitHub Actions pinned by full SHA; GhosttyKit archive checked against a pinned SHA-256 and arm64-only before every build; tool versions pinned (SwiftFormat 0.64.8, SwiftLint 0.65.1); a pinned Swift 6.6-dev snapshot; daily update check that never installs on its own (`.github/workflows/`, `architecture.md` section 1, `README.md`, Read). Private SkyLight symbols linked and `dlopen`ed (Read). | Hash-pin every binary input, including prebuilt frameworks (Read). | Signed, notarised, SHA-pinned actions, update check without auto-install. | P1.12 with P0.4: a smaller dependency baseline and a read-only private API inventory with a "private symbols off" mode. Proof: dependency count from the lockfile baseline; `makiniri doctor` showing each private surface's state; a release toolchain that is not a dev snapshot. |

## Nehir's changes and what they tell us

Nehir is a fork of OmniWM narrowed to niri-style scrolling. Its README says it is
not actively developed, with 0.5.1 stable (June 2026) and 0.6.0-rc.44 (August
2026), and that its maintainer now contributes to OmniWM (Nehir `README.md`, Read).
OmniWM lists that maintainer among its own (`README.md`, Read).

What it changed, from "Notable changes from OmniWM" (Nehir `README.md`, Read):

1. **One layout model.** It dropped BSP and kept scrolling columns. Users who want
   niri want one model done well (Inferred).
2. **Motion cannot be switched off.** It removed `animationsEnabled` because
   scrolling is "hard to follow" without it. Makiniri should keep motion as the
   default but must still honour macOS Reduce Motion, as OmniWM does
   (`architecture.md` section 4.12, Read); the honest answer is a reduced motion
   style, not none (Inferred). Whether Nehir honours Reduce Motion is open.
3. **Split TOML config** in `~/.config/nehir/` with per-app and per-monitor files,
   all reloaded live. OmniWM went the other way, to one `settings.luau` (Read).
4. **Close and collapse focus stays local.** macOS's fallback focus to another
   same-app window is treated as native fallback, not user navigation, and is
   ignored when it points at an inactive workspace. This is a focus-intent rule
   P1.15 must cover (Inferred).
5. **Gesture scroll snap is a setting** (`gestures.scrollSnap`, default on).
6. **Cursor warp only for keyboard navigation;** hover focus is blocked over
   floating and unmanaged windows and briefly after interacting with them.
7. **Runtime debugging built in:** dump state, reset state, restart clearing state,
   and trace bundles under `$XDG_STATE_HOME/nehir/traces/`.

Monitor and recovery notes (Nehir `README.md`, Read):

- For the best scrolling, use an auto-hide Dock and arrange displays vertically
  "to avoid parked offscreen windows bleeding onto neighboring monitors". With
  OmniWM's staircase advice (#1030), that makes two forks of the same engine
  asking users to rearrange displays around parking (Read). P0.6 must state which
  topologies Makiniri supports without that (Inferred).
- Parked windows are restored only on a graceful quit; after a force quit, crash
  or `kill -9` they may stay at the screen edge, and the user is pointed to macOS
  Fill (`Control` `Fn` `F`) and Centre (`Control` `Fn` `C`). This is the clearest
  statement of the gap P1.14 exists to close (Inferred).

## Top open-issue themes

OmniWM had **11 open issues** on 2026-12-16 (Read, `gh issue list`). The project
closes quickly, so open issues alone are a thin sample. We also classified the
**300 most recent closed issues** (created 2026-09-15 to 2026-12-15; 276 completed,
24 not planned) by title keyword, first match wins. Counts are approximate
(Inferred method).

Open (11), classified by hand:

| Theme | Count | Issues |
| :--- | ---: | :--- |
| Focus and input delivery | 3 | #1574 modal flicker, #1462 clicks lost after a focus change, #1566 wrong monitor |
| Motion and AX write throughput | 3 | #1540 same-PID starvation, #1562 App Nap jitter, #1404 scratchpad animation |
| Input feature requests | 2 | #1571 modifier drag, #1573 disable title-bar double-click |
| Layout visibility | 1 | #1575 focused window pushed off the left edge |
| Shell | 1 | #1553 app-menu widget |
| Roadmap | 1 | #1236 0.8 to 1.0 |

Closed sample (300), keyword classes:

| Theme | Count |
| :--- | ---: |
| Layout (Niri, Dwindle, columns, resize, gaps) | 57 |
| Shell, bar, widgets, palette, Overview | 52 |
| Unclassified | 38 |
| Focus | 35 |
| Multi-display | 30 |
| Rules and app compatibility | 20 |
| Gestures and trackpad | 17 |
| Crash, hang, freeze, stuck | 15 |
| IPC, CLI, config, hotkeys | 13 |
| Motion and performance | 12 |
| Workspaces and scratchpads | 10 |
| Permissions and install | 1 |

About 83 of the 300 were titled as feature requests (Read). At least 10 closed
issues are about parking or screen edges
(#644, #704, #715, #739, #847, #939, #1030, #1163, #1288, #1451) (Read).
Reactions are low: the most-reacted closed
issue has 7 (#1146, menu bar icons hidden by new styles), then #1433 with 3; the
open roadmap #1236 has 6 (Read). Reactions are therefore weak evidence of priority; issue
volume by theme is the better signal (Inferred).

What the themes say for Makiniri (Inferred): focus correctness, multi-display and
parking side effects make up most core-manager complaints, and the shell
generates as many issues as the layout engine. Makiniri's core scope is where
the complaints are; its non-scope is where the maintenance cost is.

## Open questions for the live half

Each needs the D15 hardware and a measured answer, not a reading:

1. What WindowServer CPU and energy do parked 1 pt slivers cost per window (#644),
   and does a different parking mode remove it?
2. Does parking a Safari window while it plays audio still cause a dropout on
   macOS 27.2 (#739), and does it depend on the frame-write path?
3. After `kill -9` of OmniWM mid-park, where are the windows, and does a relaunch
   reclaim them without user action? (We found no launch-time sweep; verify.)
4. What are OmniWM's focus confirmation p50/p95 and wrong-recipient rate in the
   P1.15 scenarios, including an Excel modal (#1574) and the #1462 click case?
5. Is same-process frame starvation at 120 Hz (#1540) reproducible on our
   fixture apps, and how large is the worst per-window frame gap?
6. On unplug, sleep and replug on another port, how many windows change
   workspace, and does the routing grid restore without the staircase layout?
7. Does Nehir honour macOS Reduce Motion with `animationsEnabled` removed?
8. What are OmniWM's cold start time, resident memory and idle CPU with every
   optional surface off (compare #1562), as the baseline P1.13 must beat?
9. Does `MultitouchSupport` still deliver raw frames on macOS 27.2 under SIP, and
   with what latency from finger lift to settled frame?
10. Does OmniWM's launch conflict gate detect Makiniri, and should Makiniri ship
    the same check for running managers (OmniWM lists 13 by name)?
11. With "Displays have separate Spaces" off, what does OmniWM show the user, and
    how long until it resumes when the setting is turned back on?
