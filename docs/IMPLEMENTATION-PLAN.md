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

**Makiniri can beat OmniWM, rift and paneru on four things macOS lets a SIP-on
window manager control: motion that does not depend on app responsiveness,
off-strip windows that are fully hidden, windows classified correctly by
default, and state that survives sleep and display changes. Release 0.0.1
proves the first two with measurements before any shell surface is built.**

This is a pre-code plan: there is no code to audit yet, so every score is
n/a. It is built from read-only study of niri (`niri-wm/niri` at `87b8944`,
2026-12-12), Dux Modular Shell (`duxlabs-dev/dux-shell` at `5ec2cc9`,
2026-12-16), the four macOS competitors (rift, paneru, OmniWM, AeroSpace)
and yabai's macOS 27 issue threads, all on 2026-12-16. The gap to 10 is the
whole product; section 7 orders it so each release is usable on its own.

| Field | Value |
| --- | --- |
| Status | Draft |
| As of | 2026-12-16 |
| Baseline | `makiniri` (local, no commits, not yet on GitHub), no release |
| Family | makiniri (lead; Rust core, Swift app and shell, CLI in one repository) |
| Owner | Sebastien Rousseau |
| Next review | 2027-01-15 |
| Plan version | 1 (history in section 14) |
| View | https://claude.ai/artifact/BB3XWosFzYSDPPFJrjgAn4 |

**Key Figures:**

| Figure | Value | Source |
| --- | --- | --- |
| Engineering average | n/a (no code) | section 5, 2026-12-16 |
| Bar to beat | OmniWM, about 3.9k stars, Swift 6.5, GPL-2.0, SIP on | `gh repo view OmniNull/OmniWM`, 2026-12-16 |
| niri layout engine to match | 26,670 lines of Rust in `src/layout` | `wc -l` on `niri-wm/niri` at `87b8944`, 2026-12-16 |

**Engineering Scorecard:**

| Category | Score | Gap to 10 |
| --- | --- | --- |
| Architecture and Features | n/a | 10 |
| Performance and Resources | n/a | 10 |
| Security and Supply Chain | n/a | 10 |
| Verification and Reliability | n/a | 10 |
| Product, DX and Observability | n/a | 10 |
| **Average** | **n/a** | |

Scored by Claude on 2026-12-16: nothing to score before the first commit;
not re-scored by the maintainer.

## 1. Status

### Status on 2026-12-16

Research is complete, and four founding decisions are made (D1 to D4): the
licence, the languages, SIP staying on, and the name. makiniri.com and
makiniri.app are registered. The local repository exists with this plan
only. Next is P0: the repository bootstrap and the three measurement spikes
that decide how motion is built.

| Measure | Value | How It Was Measured |
| --- | --- | --- |
| Release | none | no tags |
| Default branch CI | none yet | repository not on GitHub |
| Open alerts | n/a | repository not on GitHub |
| Open issues and PRs | n/a | repository not on GitHub |
| OpenSSF Scorecard | n/a | repository not on GitHub |
| Coverage | n/a | no code |
| Domains | makiniri.com (Cloudflare nameservers), makiniri.app (registered) | `rdap.org/domain/<name>` returned 200, `dig NS makiniri.com`, 2026-12-16 |
| Dev machine | macOS 27.2.1 (26B131), Apple A18 Pro, Swift 6.4.4, rustc 1.100.0 | `sw_vers`, `sysctl`, `swift --version`, `rustc --version`, 2026-12-16 |

| Item | State | Evidence | What Is Left |
| --- | --- | --- | --- |
| P0.1 Repository bootstrap | Next | local `git init` only | the whole item |
| P0.2 AX latency study | Open | none | the whole item |
| P0.3 Proxy motion spike | Open | none | the whole item |
| P0.4 Private API capability probe | Open | none | the whole item |
| P0.5 Name and licence diligence | Open | domains bought | trademark search, note to niri maintainers |

**Next:** 0.0.1 on `feat/v0.0.1`, starting with P0.1 (repository, gate, signing identity).

### Earlier Status

- 2026-12-16: first plan.

## 2. Decisions

### Open

| ID | Question | Options | Recommendation | Blocks |
| --- | --- | --- | --- | --- |
| D5 | Which GPL-3.0 variant? | GPL-3.0-only; GPL-3.0-or-later | **GPL-3.0-or-later.** niri is `GPL-3.0-or-later` (`Cargo.toml`), so algorithms can be ported with attribution, and contributors get the same terms as niri's | P0.1 |
| D6 | Port niri code, or write it fresh from niri's docs? | Port `scrolling.rs` and friends; write fresh using niri's docs and tests as the spec; mix | **Mix.** Write the model fresh (niri's layout is entangled with smithay types, `WlSurface` and GLES elements); port pure algorithms with a header naming the source file and commit (camera offset, `on-overflow` centring, weighted heights) | P1.1 |
| D7 | Config language | KDL (niri's); TOML (rift, paneru, AeroSpace) | **KDL v2**, schema close to niri's, so niri users can paste their `layout`, `binds` and `window-rule` blocks. Parser written in-house (§11): no new dependency | P1.3 |
| D8 | Swift to Rust bridge | hand-written C ABI; UniFFI; swift-bridge | **Hand-written C ABI**: opaque engine handle, flat `#[repr(C)]` event and frame structs, one header. No new dependency, and the boundary carries only commands and frame plans | P1.4 |
| D9 | Plugin runtime for the shell (later) | JavaScriptCore (ships with macOS); Luau (OmniWM); WASM; none | **JavaScriptCore**: a system framework, so zero third-party code; decide at P2.14, not before | P2.14 |
| D10 | Where the repository lives | `sebastienrousseau/makiniri`; a `makiniri` GitHub org | **`makiniri` org** with the user as owner: room for `homebrew-tap` and the site repository, and a neutral home for contributors | P0.1 |
| D11 | Minimum OS | macOS 26 Tahoe; macOS 27 only | **macOS 26 and later, Apple Silicon only**: matches OmniWM; macOS 27 dropped Intel (Claimed, yabai #2802) | P0.1 |
| D12 | Funding under GPL | sponsors and paid support; paid signed builds; none | **GitHub Sponsors and Open Collective, plus paid support for teams**; no feature gating (section 4) | none |

### Made

| ID | Decision | Date | Effect on the Plan |
| --- | --- | --- | --- |
| D1 | Licence: fully open, GPL-3.0 (variant in D5) | 2026-12-16 | Removes open-core seams; adds P0.5 note to niri maintainers; allows porting under D6 |
| D2 | Languages: pure-Rust core (layout, animation, config, IPC, rules, CLI) plus a Swift platform layer and shell (AX, SkyLight, gestures, capture, AppKit, Core Animation, SwiftUI). Go rejected | 2026-12-16 | Defines the crate and target split in P1.1 to P1.4 |
| D3 | SIP stays on, always: virtual workspaces only, no Dock scripting addition | 2026-12-16 | Cuts native Space management (section 9); adds the capability probe P0.4 |
| D4 | Name Makiniri (maki 巻き "roll" + niri); domains makiniri.com and makiniri.app bought by the owner | 2026-12-16 | Adds P0.5 trademark search; bundle id `app.makiniri.Makiniri` |

## 3. Snapshot

**What it does.** Makiniri is a window manager and desktop shell for macOS
that gives each display niri's model: an infinite horizontal strip of
columns, each holding one or more windows, and dynamic workspaces stacked
vertically. Opening a window never resizes another one, and the focused
window never moves on its own (niri's design principles, Read). Input is
keyboard binds, trackpad swipes and the mouse. Output is window frames
applied through the Accessibility API, plus Makiniri's own overlay drawing
motion, parking covers, focus rings and the overview. A shell (bar,
launcher, control centre, OSDs, island, dash, settings) talks to the window
manager over the same IPC that scripts use.

**Stack.** One repository, three parts:
- `core/`: a Cargo workspace (Rust, edition 2024, MSRV to set at P0.1) with crates:
  - `maki-layout`: the model and actions.
  - `maki-anim`: springs, easing, deceleration and the clock.
  - `maki-config`: in-house KDL v2.
  - `maki-ipc`: types and a JSON-lines protocol.
  - `maki-rules`: the matcher and the quirks database.
  - `maki-ffi`: the C ABI static library.
  - `makiniri-cli`: the command-line tool.
- `app/`: a Swift 6 package and an Xcode app target, holding `MakiPlatform`, `MakiOverlay` and `MakiShell`.
- `site/`: the website for makiniri.com, served from Cloudflare Workers static assets (§14 of AGENTS.md).

No code yet. The dependency target is zero third-party Rust crates outside
dev and fuzz tooling, and zero third-party Swift packages (§11).

**Family.** makiniri is the only member. A `homebrew-tap` repository is added
at P1.12 if the cask is not accepted into `homebrew/cask`.

**The plan.** First plan; nothing shipped.

### Drift Between the Plan and the Code

This section does not apply: there is no code yet.

## 4. Commercial Lens

| Pillar | Answer |
| --- | --- |
| What | Keyboard- and trackpad-driven users on macOS want niri's scrolling model and a coherent shell. Today they choose between OmniWM (one Swift monolith), rift and paneru (window managers with janky or disabled motion and no shell), and AeroSpace (no scrolling, no animation). Makiniri is fully GPL, so there is no paid tier inside the product |
| Why us | Rust and Swift depth across this portfolio, an existing supply-chain discipline (cargo-vet, zero-dependency policy, signed releases) that competitors lack (F8), and the cloudcdn.pro, Cloudflare and release tooling already in place |
| Why now | niri became the reference scrolling WM (26.04, 2026-04-25), and DMS made "niri + a shell" a known pairing (DMS 2.0, 2026-10-20). macOS 27.3 closed the last SIP-on route to native Spaces (yabai #2853, paneru README), so every WM must do virtual workspaces well, which favours a new design over retrofits. Neither direct competitor animates reliably (F4) |
| Why this investment | P0 is three spikes plus a bootstrap. They answer the only open technical question (can motion be decoupled from AX?) before months of work are spent. If the proxy spike fails, P1 still ships a competitive WM with AX motion |
| Expected returns | Adoption first: stars, Homebrew cask installs (`brew` analytics), sponsors. Revenue: GitHub Sponsors and Open Collective, and paid support or onboarding for teams that standardise on it. Measured monthly in the status table |

**Not in scope commercially:** telemetry of any kind (local-first tool,
keyless), feature gating, paid "pro" builds of GPL code, a SIP-off tier (D3).

### The 2027 Horizon

- **Apple keeps closing private routes.** The 27.3 restriction on
  `SLSBridged*Operation` (Claimed: paneru README, yabai #2853) and grey
  `CGWindowListCreateImage` from 27 beta 4 (Claimed: Apple forum 849969).
  Every private symbol is probed at launch and has a fallback (P0.4).
- **TCC friction rises.** The Screen Recording monthly re-prompt since 15
  (Claimed: 9to5Mac, 2024-08-14), and Accessibility moved under "Device
  Control and Data Access" on 27 (Claimed: paneru README). Onboarding must
  explain each permission and work without the optional ones (P1.10).
- **Larger corner radii on 26.** These moved resize hit areas outside the
  visible window (Claimed: 9to5Mac, 2026-01-13). Interactive resize uses
  Makiniri's own handles (P2.6).

### Competitors

Stars from `gh repo view` on 2026-12-16. Vendor claims are their own.

| Tool | Adoption | Best At | Where makiniri Stands |
| --- | --- | --- | --- |
| OmniWM (Swift 6.5, GPL-2.0) | about 3.9k stars, created 2025-10 | Closest to niri plus a shell on macOS: scrolling and dwindle layouts, overview, multitouch gestures, a Luau-scripted shell with Metal | Must beat it on motion quality, testability (property tests and replay on a pure core) and supply chain |
| rift v0.9.1 (Rust, Apache-2.0) | 2,820 stars, about 15 releases in 6 weeks | Per-app AX threads, parking covers, live overview, Mach IPC | Reuse its ideas (covers, AX threads, `AXEnhancedUserInterface` toggle); avoid its closed private-API crates (F8) |
| paneru v0.6.1 (Rust, Bevy ECS, MIT) | 2,552 stars | Strip with tabs and stacks, ECS tests, read-after-write verification | Avoid the 418-package tree; generalise its verification into the reconciler |
| AeroSpace v0.22.2-Beta (Swift) | 24,133 stars | Reliable virtual workspaces, i3 model | Different model (no scrolling, no animation); learn from its corner parking and its top issues |
| yabai v7.1.25 (C) | 29,908 stars | Everything the SIP-off scripting addition unlocks | Out of scope by D3; breaks every macOS release (F2) |
| niri 26.04 (Rust, Linux, GPL-3.0) | reference | The model and the feel | The specification Makiniri follows |
| Dux Modular Shell v2.1.2 (QML and Go, MIT) | 9.4k stars | Breadth and coherence of a shell | The shell feature list Makiniri maps to macOS (P2.8 to P2.13) |

**Table stakes makiniri lacks:** everything; there is no code.

**Advantages makiniri can own:**
- Motion decoupled from app responsiveness (P0.3, P2.1).
- Parking with no visible slivers (P1.6).
- A curated, tested window-classification database (P1.8).
- A reconciler with replay tests (P1.11).
- A minimal, audited dependency graph.
- niri's most-wanted missing features: sticky floating windows, scratchpads, binding modes, multi-action binds, gesture binds, and a vertical strip for portrait displays (niri issues #932, #845, #846, #914, #372, #1071).

### Research Baseline

| Work | Idea | Use in makiniri | Mark |
| --- | --- | --- | --- |
| niri design principles (`docs/wiki/Development:-Design-Principles.md`, Read) | Stable sizes, focus never moves by itself, actions apply immediately | The invariants `maki-layout` checks in tests | Added P1.1 |
| niri animation timing (`Development:-Animation-Timing.md`, Read) | One clock value per event-loop turn; adjustable rate | `maki-anim` clock and deterministic tests | Added P1.2 |
| niri layout tests (`src/layout/tests.rs`, Read) | Random operation sequences plus `verify_invariants` at every level | Property tests for `maki-layout` | Added P1.1 |
| Damped harmonic oscillator, closed form (textbook mechanics) | Spring position and velocity at time t from damping ratio and stiffness | Springs written from first principles, not from libadwaita (LGPL) | Added P1.2 |
| Material Color Utilities (Google, Apache-2.0) and the HCT colour space | Wallpaper-derived palettes | In-house quantiser and tonal palettes for theming | Added P2.12 |
| rift `parking_occluders.rs` and `enhanced_ui.rs` (Read) | Screenshot covers over parked slivers; disable `AXEnhancedUserInterface` during writes | Overlay covers and the AX write path | Added P1.6, P1.4 |
| Loop PR #1162 (Read via rift) | Decide gesture ownership at `began`, pass whole sequences to the Dock | Gesture arbitration | Added P2.2 |

## 5. Scored Audit

### Engineering Scorecard

| Category | Score | Primary Bottleneck | Key Unlock to 10 |
| --- | --- | --- | --- |
| Architecture and Features | n/a | No code | Core plus platform split working end to end, P1.1 to P1.4 |
| Performance and Resources | n/a | Unknown AX latency, unproven proxy motion | Measured budgets and gates, P0.2, P0.3, P1.13 |
| Security and Supply Chain | n/a | No repository | Zero third-party runtime dependencies, signed releases, private-API shim audited, P0.1, P1.12 |
| Verification and Reliability | n/a | No tests | Property tests, replay, live-app integration suite, P1.1, P1.11 |
| Product, DX and Observability | n/a | No product | Onboarding, IPC, docs, signposts, P1.9, P1.10 |

#### Architecture and Features: n/a to 10

**Strong.** Nothing to score yet.

**Blockers.**
- F1, F9: the architecture depends on numbers nobody has published.

**Plan blind spots.** None; first plan.

**The 10/10 bar.**
1. `maki-layout` builds with no platform crate in its tree (`cargo tree -p maki-layout` shows only `std`).
2. Every niri action that macOS can express exists as an IPC action, and the list is generated from one Rust enum (§1.2).
3. The niri feature matrix in `docs/PARITY.md` is generated from the action enum and the config schema.

**Gate:** `make check` (parity and dependency checks).

#### Performance and Resources: n/a to 10

**Strong.** Nothing to score yet.

**Blockers.**
- F1: AX write latency is unpublished.
- F4: AX-driven animation stutters in competitors.

**Plan blind spots.** None; first plan.

**The 10/10 bar.** These targets are Inferred, and P0.2 and P0.3 confirm or replace them:
1. Key press to first moved pixel within one display frame at 120 Hz on native apps.
2. An engine tick of at most 0.2 ms for 200 windows on the dev machine.
3. Idle CPU below 0.5% with the shell off.
4. Resident memory below 80 MB with the shell off.
5. AX writes per scroll action equal to the number of windows whose final frame changed.

**Gate:** the `perf` job runs the benchmarks and signpost budgets on a pinned runner.

#### Security and Supply Chain: n/a to 10

**Strong.** Nothing to score yet.

**Blockers.**
- F8: competitors show the risk of opaque private-API crates.

**Plan blind spots.** None; first plan.

**The 10/10 bar.**
1. No third-party runtime crate or Swift package.
2. `cargo deny` and `cargo vet` are clean.
3. Every private symbol is declared in one file with a probe and a fallback.
4. Releases are notarized, with signed tags and SHA-256 sums.
5. OpenSSF Scorecard of 9 or above.

**Gate:** `supply-chain` job plus release preflight.

#### Verification and Reliability: n/a to 10

**Strong.** Nothing to score yet.

**Blockers.**
- F6: window misclassification.
- F7: event taps disabled by timeout.
- Sleep and wake state loss in both competitors.

**Plan blind spots.** None; first plan.

**The 10/10 bar.**
1. Property tests for `maki-layout`, run on every PR with a fixed seed budget.
2. Recorded platform traces replay deterministically.
3. A live suite drives real test apps on a macOS runner.
4. A 24-hour soak run with sleep and wake cycles has no lost window.
5. Fuzzing of KDL and IPC runs under ClusterFuzzLite (§6.1).

**Gate:** `make check` plus a nightly `soak` job.

#### Product, DX and Observability: n/a to 10

**Strong.** Nothing to score yet.

**Blockers.** No product yet.

**Plan blind spots.** None; first plan.

**The 10/10 bar.**
1. Onboarding grants every required permission with no Terminal use.
2. Each optional permission degrades one named feature only.
3. `makiniri msg` covers every action and event.
4. A rendered manual is published.
5. Logs and signposts are viewable in Console and Instruments.
6. A user-visible diagnostics bundle contains no window titles unless the user opts in.

**Gate:** docs build and link check, onboarding UI test.

### Repository Standard

| # | Category | Score | Evidence | Gate That Holds It |
| --- | --- | --- | --- | --- |
| C1 | Identity and README | n/a | no README yet | none |
| C2 | Documentation | n/a | this plan only | none |
| C3 | Build and Install UX | n/a | no build | none |
| C4 | Releases and Pre-built Binaries | n/a | no release | none |
| C5 | Packaging and Distribution | n/a | no package | none |
| C6 | Quality Gates in CI | n/a | no CI | none |
| C7 | Supply Chain and Security | n/a | no repository | none |
| C8 | Community and Governance | n/a | no repository | none |
| | **Average** | **n/a** | | |

### Score History

| Date | Engineering | Repository | Change and Reason |
| --- | --- | --- | --- |
| 2026-12-16 | n/a | n/a | first plan, before the first commit |

### Ceilings Code Cannot Lift

| Item | Today | Ceiling Now | What Lifts It |
| --- | --- | --- | --- |
| Motion smoothness on apps that answer AX slowly (Electron, Chromium) | unmeasured | bounded by the app's main thread when Screen Recording is not granted | the user granting Screen Recording (proxy motion, P2.1) |
| Native Spaces, sticky windows, window opacity, real WindowServer animation | not possible | 0 with SIP on (D3) | an Apple public API; nothing in our control |
| Notification interception, lock screen, login window, menu bar replacement | not possible | read-only history at most | an Apple public API |
| OpenSSF Code-Review | 0 | 0 with one maintainer | a second maintainer |

## 6. Findings

| ID | Severity | Category | Finding | Evidence | Provenance | Fixed By |
| --- | --- | --- | --- | --- | --- | --- |
| F1 | High | Performance and Resources | No project publishes per-call AX set-frame latency; paneru's comment estimates "0.5-50 ms" per window | paneru `src/ecs/systems.rs:1528`; no figures found in rift, AeroSpace or OmniWM | Unverified | P0.2 |
| F2 | High | Architecture and Features | macOS 27.3 rejects `SLSBridged*Operation` from third parties with SIP on, closing native Space control | paneru README and `src/tests/mocks.rs:111`; yabai #2853 | Claimed | P0.4 |
| F3 | Medium | Architecture and Features | `CGWindowListCreateImage` returns grey images from macOS 27 beta 4; ScreenCaptureKit is the only capture path | Apple forum thread 849969 | Claimed | P0.3 |
| F4 | High | Performance and Resources | Competitors animate by streaming AX writes: rift ships animation off by default and does not animate size (#757); paneru has a height oscillation (#299) | rift `rift.default.toml` `animate = false`; issue numbers via `gh` | Read | P0.3 |
| F5 | Medium | Product, DX and Observability | Off-strip windows leave visible slivers (paneru `sliver_width` 5 px) or clickable corner windows (paneru #482, AeroSpace 1 px line) | paneru `src/config.rs:506`; AeroSpace guide | Read | P1.6 |
| F6 | High | Verification and Reliability | Misclassified windows are the top complaint category: fixed-size windows not floating (rift #685), Chrome popups as AXDialog (rift #652), LibreOffice dialogs (paneru #77), sticky floats (AeroSpace #2, 107 reactions) | `gh issue list` on each repository | Read | P1.8 |
| F7 | High | Verification and Reliability | Event taps are disabled by timeout after long uptime, killing input (rift #628); swipes stop until restart (paneru #480) | `gh issue view` | Read | P1.5 |
| F8 | Medium | Security and Supply Chain | rift's private-API layer ships in crates.io crates `cgs` and `multitouch` with no repository URL; paneru's tree is 418 packages | crates.io API; paneru `Cargo.lock` | Read | P0.1 |
| F9 | Medium | Architecture and Features | niri's layout code is entangled with smithay, `WlSurface` and GLES types, so it cannot be lifted as a crate | imports in `src/layout/*.rs` at `87b8944` | Inferred | P1.1 |
| F10 | Low | Product, DX and Observability | The name contains "niri"; niri has no trademark or naming policy, but the name suggests affiliation | `grep -ri trademark` on niri `README.md` and `docs/wiki`, no match | Read | P0.5 |
| F11 | Medium | Product, DX and Observability | Screen Recording carries a monthly re-prompt, and on 27.3 beta 2 the prompt may not appear | 9to5Mac 2024-08-14; Apple forum 858698 | Claimed | P1.10 |
| F12 | Medium | Product, DX and Observability | Now Playing access through private MediaRemote is restricted for third parties from macOS 15.4 | search summaries only | Claimed | P2.11 |
| F13 | Low | Product, DX and Observability | Third parties cannot intercept or replace other apps' notifications; the history database needs Full Disk Access | OmniWM `ShellNotificationStore.swift`; 9to5Mac 2024-07-14 | Read | P2.10 |
| F14 | High | Product, DX and Observability | OmniWM already ships niri-style scrolling plus a shell with SIP on, so "first to market" is not available | `gh repo view OmniNull/OmniWM`, README | Read | P2.1 |

## 7. The Plan

Every item is marked against no previous plan, so all are Added. Each phase
is shippable on its own. Versions follow AGENTS.md §3 (0.0.1, then +0.0.1).

### P0: Critical Fixes and Live Obligations (0.0.1 to 0.0.3)

| Item | Mark | State | Change | Done When |
| --- | --- | --- | --- | --- |
| P0.1 Repository bootstrap | Added | Next | Repository, licence, README from template, AGENTS.md, single gate, baselines, signing identity | `make check` green on a macOS runner; `cargo tree` shows no third-party runtime crate |
| P0.2 AX latency study | Added | Open | Harness measures set-position and set-size latency across 20 apps | `docs/research/ax-latency.md` with raw CSV and p50, p95 and p99 per app |
| P0.3 Proxy motion spike | Added | Open | Prototype: capture, overlay, Core Animation spring, single AX write, handoff | Go or no-go recorded with captured video and frame timings |
| P0.4 Private API capability probe | Added | Open | One shim file, every symbol probed, capability table on 26.x and 27.x | `makiniri doctor` prints the table; doc lists each fallback |
| P0.5 Name and licence diligence | Added | Open | Trademark search; courtesy note to niri maintainers drafted for the owner | Search results filed in `docs/legal/`; note handed over (§1.8) |

### P1: Core Architecture and Performance (0.0.4 to 0.0.20)

| Item | Mark | State | Change | Done When |
| --- | --- | --- | --- | --- |
| P1.1 `maki-layout` engine | Added | Open | Strip, columns, tiles, widths, heights, camera, workspaces, monitors | Property test with 10,000 random op sequences and invariants passes |
| P1.2 `maki-anim` | Added | Open | Springs, easing, deceleration, shared clock | Snapshot tests of curves; spring settles within epsilon |
| P1.3 `maki-config` | Added | Open | In-house KDL v2 parser, schema, live reload | KDL spec test suite passes; fuzz target runs in CI |
| P1.4 FFI and Swift host | Added | Open | C ABI, engine on its own thread, AX actor per app | Moves windows of 10 live apps from `makiniri msg` actions |
| P1.5 Input: binds and tap watchdog | Added | Open | Event tap with re-arm, bind table, key modes | 72-hour soak: no lost input after `kCGEventTapDisabledByTimeout` injection |
| P1.6 Parking and covers | Added | Open | Topology-aware parking plus overlay covers | Screenshot test: zero non-cover pixels from parked windows |
| P1.7 AX motion tier | Added | Open | Translate-only AX interpolation, resize once at the end | Frame timing report within P1.13 budgets on native apps |
| P1.8 Rules and classification | Added | Open | Matcher, heuristics, curated quirks database | Recorded AX fixtures of 50 apps classify correctly |
| P1.9 IPC and CLI | Added | Open | JSON-lines socket, event stream, `makiniri msg` | Every action reachable from CLI; schema generated |
| P1.10 Onboarding and permissions | Added | Open | First-run flow, capability status, menu bar extra | UI test grants path; each missing optional permission named |
| P1.11 Reconciler and resilience | Added | Open | Desired vs observed state loop, sleep, wake, display changes | Replay suite plus soak with 50 sleep and wake cycles |
| P1.12 Distribution | Added | Open | Notarized DMG, Homebrew cask, in-house signed update check | `brew install --cask makiniri` on a clean VM |
| P1.13 Performance gates | Added | Open | Benchmarks and signpost budgets in CI | `perf` job is a required check |

### P2: Differentiators Backed by Research (0.0.21 to 0.0.60)

| Item | Mark | State | Change | Done When |
| --- | --- | --- | --- | --- |
| P2.1 Proxy motion tier | Added | Open | Capture-backed motion for all scrolls when Screen Recording is granted | Side-by-side video and timings versus P1.7 on Chrome, Slack, VS Code |
| P2.2 Trackpad gestures | Added | Open | MultitouchSupport finger-follow scroll, workspace swipe, overview pinch | Gesture replay tests; no stuck Dock gesture over 1,000 swipes |
| P2.3 Overview | Added | Open | Zoomed workspaces with live thumbnails, drag between workspaces | Binds work during the zoom; drag test passes |
| P2.4 Tabbed columns and floating space | Added | Open | niri tabs, floating layer, fullscreen and maximize semantics | niri behaviour list in `docs/PARITY.md` ticked with tests |
| P2.5 niri wishlist features | Added | Open | Sticky floats, scratchpads, key modes, multi-action binds, gesture binds, vertical strip for portrait displays | Each has a test and a manual page |
| P2.6 Interactive move and resize | Added | Open | Mod-drag, insert hints, own resize handles | UI tests for each drag path |
| P2.7 Focus ring, borders, MRU switcher | Added | Open | Overlay-drawn ring and borders; Alt-Tab by recency | Screenshot tests |
| P2.8 Bar | Added | Open | Bar over the auto-hidden menu bar; workspaces, focused app, clock, battery, audio, network, media | Idle CPU budget held with the bar on |
| P2.9 Launcher | Added | Open | Apps, files, calculator, windows, clipboard, commands | p95 query-to-result below 16 ms on 50k files |
| P2.10 OSDs and notification history | Added | Open | Volume, brightness, layout OSDs; read-only history with Full Disk Access | Native HUD replaced where possible; history degrades when denied |
| P2.11 Control centre and dash | Added | Open | Audio, Wi-Fi, Bluetooth, display, calendar, weather, media | Each tile states its permission and fallback |
| P2.12 Theming | Added | Open | Wallpaper palette, templates for terminals and editors | Ghostty, kitty, WezTerm, Zed, VS Code and Neovim templates render |
| P2.13 Settings app | Added | Open | SwiftUI settings, rule editor with "copy rule from focused window" | Round-trip test: GUI edit preserves KDL comments |
| P2.14 Plugins | Added | Open | Runtime per D9, manifest, IPC-only access | Decision D9 made; sample plugin passes review |

### Item Detail

#### P0.1. Repository Bootstrap

- **Problem:** No repository; supply-chain risk in the category (F8).
- **Change:**
  - Create the GitHub repository (D10) under GPL-3.0-or-later (D5).
  - README from `~/Code/README-TEMPLATE.md`, AGENTS.md, SECURITY.md, CONTRIBUTING.md.
  - `make check` runs `cargo fmt`, `clippy`, tests, `cargo deny`, `swift build`, `swift test`, `swiftlint` if approved, otherwise `swift format lint` from the toolchain.
  - A complexity baseline and a dependency baseline.
  - The Developer ID identity and bundle id fixed now, so TCC grants survive rebuilds (Claimed: Apple forum 819406).
- **Files:** `Makefile`, `core/Cargo.toml`, `app/Package.swift`, `.github/workflows/ci.yml` (the human writes or approves workflow files; the session's auto-mode rules block agent writes there).
- **Interface:** none.
- **Test first:** a `deps-baseline` check that fails when `cargo metadata` lists any non-workspace runtime package.
- **Done when:** `make check` is green locally and in CI.
- **Gate:** `make check` as a required status check.
- **Breaking:** none.
- **Rollback:** delete the repository.
- **Effort:** S · **Depends on:** D5, D10, D11 · **Owner:** Sebastien Rousseau

#### P0.2. AX Latency Study

- **Problem:** F1.
- **Change:** A Swift command-line harness in `tools/ax-bench/`:
  - For each running app's windows, time 200 `AXUIElementSetAttributeValue` position writes and 200 size writes, with and without `AXEnhancedUserInterface`.
  - Also time read-after-write convergence via `SLSWindowQuery` bounds.
  - Apps: Finder, Safari, Terminal, Ghostty, Xcode, Notes, Mail, Chrome, Firefox, Arc or Dia, VS Code, Slack, Discord, Zoom, Figma, Spotify, Obsidian, Microsoft Word, IntelliJ, System Settings.
- **Files:** `tools/ax-bench/`, `docs/research/ax-latency.md`.
- **Interface:** `ax-bench --app <bundle-id> --writes 200 --csv out.csv`.
- **Test first:** none (a measurement); the harness has a unit test on its statistics.
- **Done when:** the report shows p50, p95 and p99 per app and per mode, with the machine and OS named.
- **Gate:** none; re-run before each minor OS release.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** S · **Depends on:** P0.1 · **Owner:** Sebastien Rousseau

#### P0.3. Proxy Motion Spike

- **Problem:** F3, F4, F14.
- **Change:**
  1. Prototype the pipeline for a scroll of the strip:
     - Capture the affected windows with `SCScreenshotManager` (or a short `SCStream` while a gesture is live).
     - Place the images on a per-display overlay `NSWindow` (borderless, `ignoresMouseEvents`, above normal level).
     - Animate them with Core Animation, so the render server drives 120 Hz without the main thread.
     - Issue one AX write per window to its final frame.
     - Remove the proxies when read-after-write confirms the frames.
  2. Measure:
     - Capture latency.
     - Handoff flicker (frame-by-frame screen capture at 240 fps with an external camera, or `SCStream` of the display).
     - Stale content during the motion.
     - Vibrancy loss in captures.
- **Files:** `spikes/proxy-motion/`.
- **Interface:** none.
- **Test first:** none; the result is a decision record.
- **Done when:** `docs/adr/0001-motion-tiers.md` records go, partial (heavy apps only) or no-go, with videos and numbers.
- **Gate:** none.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** M · **Depends on:** P0.2 · **Owner:** Sebastien Rousseau

#### P0.4. Private API Capability Probe

- **Problem:** F2, and OS churn generally.
- **Change:**
  - `app/Sources/MakiPlatform/SkyLight.swift` resolves every private symbol with `dlsym` at launch.
  - It calls each in a harmless probe and fills a `Capabilities` struct.
  - Features read capabilities, never symbols.
  - Symbols in scope:
    - `_AXUIElementGetWindow`
    - `SLSWindowQuery*` and `SLSWindowIterator*`
    - `SLSCopyManagedDisplaySpaces`
    - `SLSRegisterConnectionNotifyProc`
    - `SLSDisableUpdate` and `SLSReenableUpdate`
    - `SLPSPostEventRecordTo`
    - `_SLPSSetFrontProcessWithOptions`
    - `SLSGetMenuBarAutohideEnabled`
- **Files:** `app/Sources/MakiPlatform/SkyLight.swift`, `docs/PRIVATE-API.md`.
- **Interface:**

```swift
struct Capabilities { var windowIdFromAX, windowQuery, connectionNotify, disableUpdate, focusWithoutRaise: Bool }
```

- **Test first:** a unit test that a missing symbol yields `false` and the fallback path runs.
- **Done when:** `makiniri doctor` prints the table on 26.x and 27.x.
- **Gate:** `make check` runs the probe test.
- **Breaking:** none.
- **Rollback:** not applicable.
- **Effort:** S · **Depends on:** P0.1 · **Owner:** Sebastien Rousseau

#### P0.5. Name and Licence Diligence

- **Problem:** F10.
- **Change:**
  - Run trademark searches for "Makiniri" in USPTO, EUIPO and UKIPO, in the software classes.
  - Draft a short note to the niri maintainers saying what Makiniri is, that it is GPL-3.0-or-later, and how niri is credited.
  - The owner sends it (§1.8).
- **Files:** `docs/legal/name.md`.
- **Interface:** none.
- **Test first:** not applicable.
- **Done when:** search results are recorded; the note is in `/tmp/makiniri/` for the owner.
- **Gate:** none.
- **Breaking:** none.
- **Rollback:** rename before 0.0.1 if a conflict appears (fallback stem "Maki").
- **Effort:** S · **Depends on:** none · **Owner:** Sebastien Rousseau

#### P1.1. `maki-layout` Engine

- **Problem:** F9; the core value of the product.
- **Change:** A pure Rust model with no OS types. Data first:
  - `Layout { monitors: Vec<Monitor>, workspaces: SlotMap<WorkspaceId, Workspace>, focus: Focus }`.
  - `Monitor { id, frame: Rect, work_area: Rect, scale: f64, workspaces: Vec<WorkspaceId>, active: usize }`.
  - `Workspace { name: Option<String>, original_monitors: Vec<MonitorKey>, columns: Vec<Column>, floating: Vec<FloatTile>, view: ViewOffset, active_column: usize }`.
  - `Column { tiles: Vec<Tile>, width: ColumnWidth, display: Normal | Tabbed, active_tile: usize }`.
  - `Tile { window: WindowId, height: WindowHeight, constraints: SizeConstraints }`.
  - `ColumnWidth = Proportion(f64) | Fixed(f64)` and `WindowHeight = Auto { weight } | Fixed(f64) | Preset(usize)`, as in niri.
  - Actions are one enum; the engine is a pure `apply(state, action, now) -> (state, Plan)`.
  - `Plan` lists, per window, the target frame, the visibility class (`Visible`, `EdgeClamped`, `Parked`) and an animation descriptor.
  - Everything is held in memory for the life of the process. There is one `Layout`; windows are referenced by stable ids from the platform.
  - Ported algorithms carry a header naming the niri file and commit (D6).
- **Files:** `core/crates/maki-layout/`.
- **Interface:**

```rust
pub fn apply(layout: &mut Layout, action: Action, now: Instant) -> Plan;
pub fn verify_invariants(layout: &Layout) -> Result<(), InvariantError>;
```

- **Test first:** `random_actions_keep_invariants` (a property test). It fails on an empty engine because the invariants it checks are written first:
  - Every window appears exactly once.
  - The active indices are in range.
  - Opening a window does not change any other tile's width.
  - The focused tile's on-screen x does not change when a column to its left closes.
- **Done when:** the property test runs 10,000 sequences in CI, and the snapshot tests for camera modes (`never`, `always`, `on-overflow`) pass.
- **Gate:** `make check`.
- **Breaking:** none (new).
- **Rollback:** revert.
- **Effort:** L · **Depends on:** D6 · **Owner:** Sebastien Rousseau

#### P1.2. `maki-anim`

- **Problem:** Motion must be deterministic and testable.
- **Change:**
  - Springs from the closed-form damped oscillator: damping ratio, stiffness, mass 1, epsilon.
  - Cubic Bézier and named easings.
  - Deceleration for gesture release.
  - A clock that returns one value per engine turn, with a rate multiplier and instant completion.
  - The same descriptors are sent to Swift and become `CASpringAnimation` or keyframes, so the render server runs them.
- **Files:** `core/crates/maki-anim/`.
- **Interface:** `Animation::value(at)`, `Animation::velocity(at)`, `Animation::to_ca_descriptor()`.
- **Test first:** a spring with damping ratio 1 never overshoots; the descriptor round-trip matches `value(at)` within 0.5 pt.
- **Done when:** the tests pass.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** S · **Depends on:** none · **Owner:** Sebastien Rousseau

#### P1.3. `maki-config`

- **Problem:** D7 picks KDL; adding a parser dependency needs approval (§11).
- **Change:**
  - An in-house KDL v2 parser with spans for errors, then a typed schema close to niri's: `input`, `output`, `layout`, `binds`, `window-rule`, `workspace`, `animations`, `gestures`, `overview`, `environment`, `spawn-at-startup`, `include`.
  - Live reload uses FSEvents (via Swift) to trigger a re-parse. A diff of old and new config is applied without a restart, and an error shows as an overlay toast while the old config stays live.
- **Files:** `core/crates/maki-config/`, `docs/config.md`.
- **Interface:** `~/.config/makiniri/config.kdl`, overridable by `MAKINIRI_CONFIG`.
- **Test first:** the official KDL v2 test suite cases (fetched as data, licence checked) fail before the parser exists.
- **Done when:** the suite passes; a fuzz target runs under ClusterFuzzLite.
- **Gate:** `make check` plus the fuzz job.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** D7 · **Owner:** Sebastien Rousseau

#### P1.4. FFI and Swift Host

- **Problem:** The core must drive real windows.
- **Change:**
  - `maki-ffi` exposes `mk_engine_new`, `mk_engine_send(event)`, `mk_engine_take_plan()` and `mk_engine_free` as a static library with one C header.
  - On the Swift side:
    - One engine thread.
    - One AX actor per app at user-interactive QoS, with `AXUIElementSetMessagingTimeout`.
    - Window discovery from `NSWorkspace` notifications, AX observers and `SLSWindowQuery`.
    - `AXEnhancedUserInterface` is turned off during writes and restored after 250 ms (Read: rift).
- **Files:** `core/crates/maki-ffi/`, `app/Sources/MakiPlatform/`.
- **Interface:**

```c
mk_engine *mk_engine_new(const char *config_path);
void mk_engine_send(mk_engine *, const mk_event *);
size_t mk_engine_take_plan(mk_engine *, mk_frame *out, size_t cap);
```

- **Test first:** a Swift test with a fake AX backend that asserts the frames a plan produces.
- **Done when:** ten live apps tile and scroll from keyboard binds.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** L · **Depends on:** P1.1, D8 · **Owner:** Sebastien Rousseau

#### P1.5. Input: Binds and Tap Watchdog

- **Problem:** F7.
- **Change:**
  - One `CGEventTap`. Its callback only enqueues and returns within 1 ms.
  - A watchdog re-enables the tap on `kCGEventTapDisabledByTimeout` and `ByUserInput` and logs each event.
  - Binds follow niri's modifier grammar, with key modes (submaps) and multi-action binds.
  - Hotkeys use Carbon `RegisterEventHotKey` where no tap is needed, so Input Monitoring stays optional for keyboard-only use (Inferred; verify in P0.4).
- **Files:** `app/Sources/MakiPlatform/Input/`.
- **Interface:** `binds { Mod+H { focus-column-left; } }`.
- **Test first:** inject a tap-disabled event and assert that input resumes within 100 ms.
- **Done when:** a 72-hour soak shows no lost input.
- **Gate:** nightly `soak`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.6. Parking and Covers

- **Problem:** F5.
- **Change:**
  - Parked windows go to the corner that faces no other display, computed from the display topology.
  - Strip windows outside the view clamp to the edge.
  - The per-display overlay paints covers over every remaining sliver, using a capture of the desktop when allowed, or the wallpaper image (`NSWorkspace.desktopImageURL`) when not.
  - Clicks on covers pass to the desktop.
- **Files:** `app/Sources/MakiOverlay/Covers.swift`, `core/crates/maki-layout/src/parking.rs`.
- **Interface:** `layout { parking "corner" }`.
- **Test first:** a screenshot test that fails when any parked-window pixel is visible.
- **Done when:** the test passes for 1, 2 and 3 display topologies, including side by side.
- **Gate:** live suite.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.7. AX Motion Tier

- **Problem:** F4; the baseline motion when Screen Recording is not granted.
- **Change:**
  - A `CADisplayLink`-paced writer sends position-only frames, keeping only the latest per window.
  - The size is written once at the end.
  - Writes are skipped for windows whose previous write has not returned.
- **Files:** `app/Sources/MakiPlatform/Motion/AXMotion.swift`.
- **Interface:** `animations { horizontal-view-movement { spring damping-ratio=1.0 stiffness=800; } }`.
- **Test first:** a fake slow app (an intentional 30 ms AX delay) never receives more than one queued write.
- **Done when:** the frame timing report is within P1.13 budgets on native apps.
- **Gate:** `perf`.
- **Breaking:** none.
- **Rollback:** a config switch to instant moves.
- **Effort:** M · **Depends on:** P1.2, P1.4 · **Owner:** Sebastien Rousseau

#### P1.8. Rules and Classification

- **Problem:** F6.
- **Change:**
  - Window rules match on app id, title regex, role, subrole, is-floating, is-focused, at-startup and display, with niri's properties plus `sticky` and `scratchpad`.
  - Heuristics:
    - Settable size absent, or min size equal to max size: float.
    - Subrole dialog, sheet or system dialog: float.
    - Parent window present: float near its parent.
  - The curated quirks database is data in `rules/quirks.kdl` with one test fixture per entry, recorded with `makiniri record-window`.
- **Files:** `core/crates/maki-rules/`, `rules/quirks.kdl`, `tests/fixtures/windows/`.
- **Interface:** `window-rule { match app-id="com.google.Chrome" subrole="AXDialog"; open-floating true; }`.
- **Test first:** 50 recorded fixtures, each asserting tile or float.
- **Done when:** all fixtures pass; the rule editor copies a rule for the focused window.
- **Gate:** `make check`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.9. IPC and CLI

- **Problem:** Scripts and the shell need a stable surface.
- **Change:**
  - A Unix socket at `$MAKINIRI_SOCKET` carries one JSON request per line, with an `EventStream` request, shaped after niri-ipc.
  - The action list and JSON schema are generated from the Rust `Action` enum (§1.2).
  - `makiniri msg action focus-column-left` and `makiniri msg --json windows`.
  - The socket is readable by the user only.
- **Files:** `core/crates/maki-ipc/`, `core/crates/makiniri-cli/`.
- **Interface:** `makiniri msg <request>`; event stream of workspaces, windows, focus, overview, config loaded.
- **Test first:** a schema snapshot test fails if an action is missing from the CLI.
- **Done when:** every action is reachable from the CLI.
- **Gate:** `make check`.
- **Breaking:** the protocol is versioned and not stable before 0.1.0.
- **Rollback:** revert.
- **Effort:** M · **Depends on:** P1.1 · **Owner:** Sebastien Rousseau

#### P1.10. Onboarding and Permissions

- **Problem:** F11, and TCC changes on 27.
- **Change:**
  - First-run window that checks `AXIsProcessTrusted`, `CGPreflightScreenCaptureAccess` and Input Monitoring, and says what each one enables.
  - The "Displays have separate Spaces" requirement is checked.
  - A menu bar extra shows the state.
  - A `makiniri doctor` command prints capabilities and permissions.
- **Files:** `app/Sources/MakiShell/Onboarding/`.
- **Interface:** `makiniri doctor`.
- **Test first:** a UI test with mocked permission states.
- **Done when:** a clean macOS 26 and 27 VM reaches a tiled desktop with no Terminal use.
- **Gate:** UI test job.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** S · **Depends on:** P0.4 · **Owner:** Sebastien Rousseau

#### P1.11. Reconciler and Resilience

- **Problem:** Sleep, wake and display-change losses in competitors (rift #589, #665).
- **Change:**
  - The desired frames from the engine are compared with observed frames from `SLSWindowQuery`, which is cheap and needs no AX call.
  - Only drift produces writes, with backoff.
  - A window that refuses three writes is quarantined to floating and logged.
  - A full resync runs on wake, on display reconfiguration and on Space change.
  - Session state is saved to `~/Library/Application Support/Makiniri/state.json` and restored by app id and title.
  - All platform events are recordable to a trace file and replayable against the engine.
- **Files:** `app/Sources/MakiPlatform/Reconciler.swift`, `core/crates/maki-layout/src/replay.rs`.
- **Interface:** `makiniri debug record <file>`, `makiniri debug replay <file>`.
- **Test first:** a replay of a recorded sleep and wake trace that loses a window today.
- **Done when:** replay tests pass, and a soak with 50 sleep and wake cycles keeps every window.
- **Gate:** `make check` (replay) and nightly `soak`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** L · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P1.12. Distribution

- **Problem:** The App Store is impossible for this category (Inferred: AX control of other apps plus private frameworks).
- **Change:**
  - Developer ID signing, notarization and a DMG.
  - A Homebrew cask.
  - An update check against a signed JSON feed on makiniri.app, verified with CryptoKit Ed25519 (a system framework, so no Sparkle dependency). It only notifies; it never installs by itself.
  - Signed tags and SHA-256 sums, following the release invariants of §3.
- **Files:** `scripts/release/`, `site/`.
- **Interface:** `brew install --cask makiniri`.
- **Test first:** the feed verifier rejects a tampered feed.
- **Done when:** a clean VM install works and the post-release audit passes.
- **Gate:** release preflight.
- **Breaking:** none.
- **Rollback:** pull the release; the feed points to the previous one.
- **Effort:** M · **Depends on:** P0.1 · **Owner:** Sebastien Rousseau

#### P1.13. Performance Gates

- **Problem:** Budgets in section 5 must be enforced, not stated.
- **Change:**
  - Criterion-free benchmarks in Rust (std `Instant` loops), so no new dependency.
  - `os_signpost` intervals on every action in Swift.
  - The `perf` job fails on a budget breach.
- **Files:** `core/benches/`, `app/Sources/MakiPlatform/Signposts.swift`.
- **Interface:** none.
- **Test first:** a deliberately slow plan fails the job.
- **Done when:** `perf` is a required check.
- **Gate:** `perf`.
- **Breaking:** none.
- **Rollback:** revert.
- **Effort:** S · **Depends on:** P1.4 · **Owner:** Sebastien Rousseau

#### P2.1 to P2.14

Each gets its full detail block when it moves to Next. Their order:

1. P2.1 proxy motion, if P0.3 says go.
2. P2.2 gestures.
3. P2.3 overview.
4. P2.4 to P2.7 parity.
5. P2.8 to P2.13 shell.
6. P2.14 plugins.

Shell feature scope follows the mapping in section 11: the bar, launcher,
OSDs, dash, island, clipboard, monitor and theming are buildable. Control
centre and media are partial. The lock screen, login window, notification
interception and menu bar replacement are not possible.

### Release Map

| Release | Phase | Items | Breaking | Categories Lifted | Target |
| --- | --- | --- | --- | --- | --- |
| 0.0.1 | P0 | P0.1, P0.4, P0.5 | No | Security and Supply Chain | 2027-01 |
| 0.0.2 | P0 | P0.2 | No | Performance and Resources | 2027-01 |
| 0.0.3 | P0 | P0.3 | No | Performance and Resources | 2027-02 |
| 0.0.4 to 0.0.12 | P1 | P1.1 to P1.7, P1.9 | No | Architecture and Features | 2027-04 |
| 0.0.13 to 0.0.20 | P1 | P1.8, P1.10 to P1.13 | No | Verification and Reliability; Product, DX and Observability | 2027-06 (first public build) |
| 0.0.21 to 0.0.35 | P2 | P2.1 to P2.7 | Config keys may be renamed with migration | Architecture and Features | 2027-09 |
| 0.0.36 to 0.0.60 | P2 | P2.8 to P2.14 | No | Product, DX and Observability | 2027-12 |

Targets are Inferred for one maintainer working with agents. They are
re-estimated after P0.3.

**This week:**
1. Decide D5, D10 and D11.
2. P0.1 bootstrap on `feat/v0.0.1`.
3. Start the P0.2 harness.

## 8. Risks and Trade-offs

| Risk or Trade-off | Likelihood | Impact | Mitigation | Trigger to Act |
| --- | --- | --- | --- | --- |
| Proxy motion shows stale or flickering content | Medium | High | Hybrid: proxies only for slow apps and long jumps; AX tier stays the default | P0.3 no-go, or user reports of flicker |
| Apple removes a private symbol in use | High | Medium | Capability probe and a public-API fallback for every feature (P0.4) | Probe reports false on a new beta |
| Screen Recording permission friction | High | Medium | Every capture feature optional; clear onboarding text | Over 30% of `doctor` reports without it (from opt-in support bundles only) |
| AX latency of heavy apps makes even final writes late | Medium | Medium | Covers hide the gap; reconciler retries; quirks per app | P0.2 p95 above 100 ms for a top-10 app |
| OmniWM moves faster | Medium | Medium | Compete on reliability and motion, not breadth, through P1 | OmniWM ships proxy motion first |
| niri maintainers object to the name | Low | Medium | Courtesy note before 0.0.1; fallback stem "Maki" | A reply asking for a change |
| Scope of the shell swamps the WM | High | High | No shell work before P1 is done (Release Map) | Any P2.8+ work started before 0.0.20 |
| In-house KDL parser bugs | Medium | Low | Spec test suite plus fuzzing | Fuzz crash |

## 9. Not to Build

- **Cut** native Space management and the Dock scripting addition: D3; 27.3 closed the SIP-on route (F2), and yabai's addition breaks every release.
- **Cut** a lock screen, login window or polkit-style agent: not possible for a third party on macOS.
- **Cut** replacing other apps' notifications: no API (F13); read-only history only.
- **Cut** a Mac App Store build: sandboxing forbids controlling other apps.
- **Cut** telemetry and analytics: trust of a local-first tool.
- **Cut** Intel support: macOS 27 dropped it (Claimed); D11.
- **Cut** Linux support: niri already exists there. `maki-layout` stays portable by construction, which costs nothing.
- **Cut** a Bevy, ECS or other framework dependency: paneru's 418-package tree is the counter-example (F8).

**Unchanged and still out of scope:** none; first plan.

## 10. Definition of Done

The plan is complete when:

- every Engineering Scorecard category and every Repository Standard category
  meets its 10/10 bar on the default branch;
- every bar's gate is a required status check;
- the last two releases kept every category (no waivers);
- every claim in the README and docs points to the test or benchmark that
  proves it;
- the ceilings in section 5 are lifted or still recorded with their reason.

## 11. Method and Evidence

- **Read:**
  - niri at `87b8944` (2026-12-12): `README.md`, `docs/wiki/*`, `src/layout/*`, `src/animation/*`, `niri-config/`, `niri-ipc/`, `Cargo.toml`, `LICENSE`.
  - dux-shell at `5ec2cc9` (2026-12-16): README, `quickshell/Modules`, `Services`, `PLUGINS/plugin-schema.json`, `core/internal/server`, the 2.0 and 2.1 release posts.
  - Shallow clones of rift and paneru (2026-12-16).
  - OmniWM and AeroSpace sources (grep only).
  - yabai issues #2684, #2802, #2822, #2832, #2853; Loop PR #1162; Apple developer forum threads 819406, 845559, 849969, 858698.
  - The Cloudflare dashboard domain list (303 zones) for owned names.
- **Mapping of DMS features to macOS** (from the dux-shell study):
  - Buildable: bar overlay, launcher, OSDs, dash, island, clipboard history, system monitor, theming, plugins, IPC.
  - Partial: control centre (Wi-Fi scanning needs Location; Night Shift and display brightness need private frameworks), media (F12).
  - Not possible: lock screen, greeter, notification interception, menu bar replacement.
- **Not done:**
  - No code built or run from any studied repository.
  - No AX latency measured (P0.2).
  - No trademark search (P0.5).
  - The macOS 27.3 restriction is not confirmed against Apple documentation.

| Command | Result | Date |
| --- | --- | --- |
| `git clone --depth 1 https://github.com/niri-wm/niri` | HEAD `87b8944`, version 26.4.0 | 2026-12-16 |
| `wc -l` per module on niri | `src/layout` 26,670; total about 110k | 2026-12-16 |
| `gh repo view` rift, paneru, OmniWM, AeroSpace, yabai, dux-shell | stars as in section 4 | 2026-12-16 |
| `whois -h whois.verisign-grs.com makiniri.com` | No match (before purchase) | 2026-12-16 |
| `curl https://rdap.org/domain/makiniri.{com,app}` | 200 (registered) | 2026-12-16 |
| `dig +short NS makiniri.com` | `ivan.ns.cloudflare.com`, `ines.ns.cloudflare.com` | 2026-12-16 |

## 12. Family Members

| Repository | Role | Latest Release | Plan Coverage |
| --- | --- | --- | --- |
| `makiniri` (owner per D10) | lead: core, app, shell, CLI, site | none | this plan |

## 13. Sources

Repository facts read on 2026-12-16 with git and gh. Outside sources checked
on the same day.

- Read: niri, https://github.com/niri-wm/niri (GPL-3.0-or-later)
- Read: Dux Modular Shell, https://github.com/duxlabs-dev/dux-shell and https://duxlabs.dev/
- Read: rift, https://github.com/acsandmann/rift
- Read: paneru, https://github.com/karinushka/paneru
- Read: OmniWM, https://github.com/OmniNull/OmniWM
- Read: AeroSpace guide, https://nikitabobko.github.io/AeroSpace/guide
- Read: yabai issues, https://github.com/asmvik/yabai/issues/2853 and /2802, /2822, /2832, /2684
- Read: Loop PR, https://github.com/MrKai77/Loop/pull/1162
- Claimed: Apple developer forums 819406, 845559, 849969, 858698, https://developer.apple.com/forums/
- Claimed: 9to5Mac on monthly Screen Recording prompts (2024-08-14), notification database (2024-07-14), macOS 26 resize targets (2026-01-13)
- Unverified: published AX set-frame latency figures (looked for in all repositories above, none found)
- Unverified: MacPaw article on screenshot-proxy window animation (server returned 522)

## 14. Plan History

| Plan Version | Date | Change |
| --- | --- | --- |
| 1 | 2026-12-16 | first plan, from the research of 2026-12-16, before the first commit |
