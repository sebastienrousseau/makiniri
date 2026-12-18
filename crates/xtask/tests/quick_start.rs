// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The README's Quick Start, run as written (scorecard C1): `make
//! bundle` builds the app, and the binary it shows answers on the
//! command line. The bundle goes to a scratch folder, signed ad hoc, so
//! the person's own `build/` and signing identity are left alone.
//! Opening the app and tiling need a desktop and the Accessibility
//! grant, which the window tests cover. macOS only, like the app.
#![cfg(target_os = "macos")]

use std::path::Path;
use std::process::Command;

#[test]
fn the_quick_start_builds_an_app_that_answers() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let readme = std::fs::read_to_string(root.join("README.md")).expect("the README");
    for step in ["make bundle\nopen build/Makiniri.app", "Makiniri --list"] {
        assert!(readme.contains(step), "the Quick Start no longer says `{step}`");
    }
    let out = std::env::temp_dir().join(format!("makiniri-quick-start-{}", std::process::id()));
    // The gate measures coverage with these set; the release build the
    // Quick Start makes is an ordinary one, in its own target folder.
    let bundled = Command::new("make")
        .arg("bundle")
        .current_dir(&root)
        .env("MAKINIRI_BUILD", &out)
        .env("SIGN", "-")
        .env_remove("RUSTFLAGS")
        .env_remove("CARGO_TARGET_DIR")
        .env_remove("LLVM_PROFILE_FILE")
        .output()
        .expect("make");
    assert!(
        bundled.status.success(),
        "make bundle: {}",
        String::from_utf8_lossy(&bundled.stderr)
    );
    let help = Command::new(out.join("Makiniri.app/Contents/MacOS/Makiniri"))
        .arg("--help")
        .output()
        .expect("the bundled binary");
    assert!(help.status.success());
    assert!(String::from_utf8_lossy(&help.stdout).starts_with("usage: Makiniri [--tile | --list"));
    // The app icon, compiled from app/Support/Makiniri.icon: the layered
    // icon macOS 26 draws, the flat one older readers use, both named.
    let contents = out.join("Makiniri.app/Contents");
    for file in ["Resources/Assets.car", "Resources/Makiniri.icns"] {
        assert!(contents.join(file).is_file(), "the bundle has no {file}");
    }
    let info = std::fs::read_to_string(contents.join("Info.plist")).expect("Info.plist");
    for key in ["CFBundleIconFile", "CFBundleIconName"] {
        assert!(info.contains(&format!("<key>{key}</key>")), "Info.plist has no {key}");
    }
    let _ = std::fs::remove_dir_all(&out);
}
