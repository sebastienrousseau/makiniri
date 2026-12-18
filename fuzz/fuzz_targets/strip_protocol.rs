// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Any bytes, as lines of the strip protocol: no panic, and the model's
//! invariants hold after every line. The gate replays the committed
//! seeds through the same function (crates/makiniri-layout/tests/fuzz_seeds.rs).

#![no_main]

use libfuzzer_sys::fuzz_target;

fuzz_target!(|data: &[u8]| {
    if let Err(broken) = makiniri_layout::protocol::run_script(data) {
        panic!("invariant broken: {broken}");
    }
});
