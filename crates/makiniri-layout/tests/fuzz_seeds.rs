// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Every committed fuzz seed, and every input that once broke the model,
//! replayed through the fuzz target's own body, so a regression fails the
//! gate without a fuzzer installed (`~/Code/AGENTS.md` 6.1).

use std::path::Path;

#[test]
fn every_strip_protocol_seed_keeps_the_invariants() {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../fuzz/seeds/strip_protocol");
    let mut seeds: Vec<_> = std::fs::read_dir(&dir)
        .expect("seed directory")
        .map(|e| e.expect("entry").path())
        .collect();
    seeds.sort();
    assert!(seeds.len() >= 3, "seeds missing from {}", dir.display());
    for seed in seeds {
        let input = std::fs::read(&seed).expect("seed readable");
        assert_eq!(
            makiniri_layout::protocol::run_script(&input),
            Ok(()),
            "{}",
            seed.display()
        );
    }
}

#[test]
fn every_config_kdl_seed_reads_one_way() {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../fuzz/seeds/config_kdl");
    let mut seeds: Vec<_> = std::fs::read_dir(&dir)
        .expect("seed directory")
        .map(|e| e.expect("entry").path())
        .collect();
    seeds.sort();
    assert!(seeds.len() >= 3, "seeds missing from {}", dir.display());
    for seed in seeds {
        let input = std::fs::read(&seed).expect("seed readable");
        assert_eq!(makiniri_layout::config::check(&input), Ok(()), "{}", seed.display());
    }
}
