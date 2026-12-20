// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The trace corpus (plan P1.11): every `tests/traces/NAME.trace` replays
//! to the replies recorded beside it in `NAME.replies`. A change to the
//! model's decisions fails here until the replies are recorded again,
//! on purpose, with `makiniri-strip --replay`.

use makiniri_layout::replay::{HEADER, replay};
use std::path::Path;

#[test]
fn every_trace_replays_to_its_recorded_replies() {
    let folder = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/traces");
    let mut traces: Vec<_> = std::fs::read_dir(&folder)
        .expect("the corpus")
        .map(|entry| entry.expect("an entry").path())
        .filter(|path| path.extension().is_some_and(|e| e == "trace"))
        .collect();
    traces.sort();
    assert_ne!(traces, Vec::<std::path::PathBuf>::new(), "the corpus has traces");
    for trace in traces {
        let text = std::fs::read_to_string(&trace).expect("a trace");
        assert!(text.starts_with(HEADER), "{}", trace.display());
        let replies = std::fs::read_to_string(trace.with_extension("replies")).expect("its replies");
        assert_eq!(replay(&text), replies, "{}", trace.display());
    }
}
