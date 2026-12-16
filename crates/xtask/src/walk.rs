// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The files the gate checks: tracked and staged ones, as git lists them
//! (`git ls-files --cached --others --exclude-standard`), that exist.

use std::path::Path;

/// The listed paths that are files under `root`: a deletion not yet
/// staged is still listed, and has nothing to check.
pub fn existing_files(root: &Path, listing: &str) -> Vec<String> {
    listing
        .lines()
        .filter(|line| root.join(line).is_file())
        .map(str::to_owned)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_existing_files_are_kept() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR"));
        assert_eq!(existing_files(root, "Cargo.toml\nsrc\ngone.rs\n"), ["Cargo.toml"]);
    }
}
