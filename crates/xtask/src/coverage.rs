// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! Reading coverage: the test executables cargo built, and the per-file
//! table `llvm-cov report` prints. Built on rustc's and swiftc's own
//! instrumentation and LLVM's tools, so it adds no dependency (plan D13).
//! Every source file, Rust and Swift, must have no missed region,
//! function or line.

/// The one file outside the 100% rule: the gate's driver, which runs the
/// gate itself (this coverage run included), so no test can run it
/// without recursing. Everything it decides lives in tested modules.
pub const EXEMPT: &[&str] = &["xtask/src/main.rs"];

/// One file's row of `llvm-cov report`.
#[derive(Debug, PartialEq, Eq)]
pub struct FileCoverage {
    /// The path as llvm-cov printed it.
    pub file: String,
    /// Missed regions, functions and lines.
    pub missed: [u64; 3],
}

/// Every executable in cargo's `--message-format=json` output.
pub fn executables(cargo_json: &str) -> Vec<String> {
    const KEY: &str = "\"executable\":\"";
    cargo_json
        .lines()
        .filter(|line| line.starts_with("{\"reason\":\"compiler-artifact\""))
        .filter_map(|line| {
            let start = line.find(KEY)? + KEY.len();
            let end = line[start..].find('"')? + start;
            Some(line[start..end].to_owned())
        })
        .collect()
}

/// The per-file rows of an `llvm-cov report` table, for sources with
/// this extension (`rs` or `swift`).
pub fn parse_report(report: &str, extension: &str) -> Vec<FileCoverage> {
    report
        .lines()
        .filter_map(|line| match line.split_whitespace().collect::<Vec<_>>()[..] {
            [file, _, regions, _, _, functions, _, _, lines, ..] if has_extension(file, extension) => {
                let missed: Option<Vec<u64>> = [regions, functions, lines].iter().map(|c| c.parse().ok()).collect();
                missed.map(|m| FileCoverage {
                    file: file.to_owned(),
                    missed: [m[0], m[1], m[2]],
                })
            }
            _ => None,
        })
        .collect()
}

fn has_extension(file: &str, extension: &str) -> bool {
    std::path::Path::new(file).extension().is_some_and(|e| e == extension)
}

/// Every source the report has no row for: a file no instrumented
/// object contains would otherwise pass unmeasured.
pub fn unreported(sources: &[String], files: &[FileCoverage]) -> Vec<String> {
    sources
        .iter()
        .filter(|s| !files.iter().any(|f| s.ends_with(f.file.as_str())))
        .map(|s| format!("{s}: not in the coverage report"))
        .collect()
}

/// Every file that misses anything, except the exempt driver.
pub fn shortfalls(files: &[FileCoverage]) -> Vec<String> {
    files
        .iter()
        .filter(|f| f.missed != [0, 0, 0] && !EXEMPT.iter().any(|e| f.file.ends_with(e)))
        .map(|f| {
            let [r, n, l] = f.missed;
            format!("{}: {r} region(s), {n} function(s), {l} line(s) not covered", f.file)
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    const REPORT: &str = "\
Filename                      Regions    Missed Regions     Cover   Functions  Missed Functions  Executed       Lines      Missed Lines     Cover
-----------------------------------------------------------------------------------------------------------
/r/crates/makiniri-layout/src/strip.rs   120   0   100.00%   20   0   100.00%   300   0   100.00%
/r/crates/makiniri-layout/src/protocol.rs 80   2    97.50%   10   1    90.00%   120   3    97.50%
/r/crates/xtask/src/main.rs           40  40     0.00%   12  12     0.00%   150 150     0.00%
-----------------------------------------------------------------------------------------------------------
TOTAL                                240  42    82.50%   42  13    69.05%   570 153    73.16%
";

    #[test]
    fn rows_parse_and_only_real_misses_are_reported() {
        let files = parse_report(REPORT, "rs");
        assert_eq!(files.len(), 3);
        assert_eq!(files[1].missed, [2, 1, 3]);
        assert_eq!(
            shortfalls(&files),
            ["/r/crates/makiniri-layout/src/protocol.rs: 2 region(s), 1 function(s), 3 line(s) not covered"]
        );
    }

    #[test]
    fn malformed_rows_are_skipped() {
        assert_eq!(
            parse_report("/r/a.rs 1 2 3 4 5 6 7 x\n/r/b.rs\nTOTAL 1 2 3 4 5 6 7 8 9\n", "rs"),
            Vec::new()
        );
    }

    #[test]
    fn swift_rows_parse_and_every_source_must_have_one() {
        let report = "Driver/Main.swift 3 0 100.00% 1 0 100.00% 5 0 100.00% 0 0 -\nx.rs 1 1 0% 1 1 0% 1 1 0%\n";
        let files = parse_report(report, "swift");
        assert_eq!(
            files,
            [FileCoverage {
                file: "Driver/Main.swift".to_owned(),
                missed: [0, 0, 0]
            }]
        );
        let sources = [
            "app/Sources/Driver/Main.swift".to_owned(),
            "app/Sources/New/main.swift".to_owned(),
        ];
        assert_eq!(
            unreported(&sources, &files),
            ["app/Sources/New/main.swift: not in the coverage report"]
        );
    }

    #[test]
    fn executables_come_from_artifact_lines_only() {
        let json = concat!(
            "{\"reason\":\"compiler-artifact\",\"executable\":\"/t/deps/makiniri_layout-1\",\"x\":1}\n",
            "{\"reason\":\"compiler-artifact\",\"executable\":null}\n",
            "{\"reason\":\"build-finished\",\"executable\":\"/t/nope\"}\n",
            "running 3 tests\n",
            "{\"reason\":\"compiler-artifact\",\"executable\":\"/t/unterminated\n",
        );
        assert_eq!(executables(json), ["/t/deps/makiniri_layout-1"]);
    }
}
