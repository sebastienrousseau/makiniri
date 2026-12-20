// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The software bill of materials (scorecard Security and C7): an SPDX
//! 2.3 JSON document of what a release ships, written from `Cargo.lock`
//! by our own code (no SBOM tool, D13). The app is the Swift package,
//! which has no package dependencies; it contains every crate in the
//! lockfile but the development tools. A third-party crate, which D13's
//! baseline would have to approve first, is listed with what the lockfile
//! says and no assertion about its licence. The same commit gives the
//! same document: the time in it is the commit's.

use std::fmt::Write as _;

/// The repository, as the SBOM names where the source comes from.
const REPOSITORY: &str = "https://github.com/sebastienrousseau/makiniri";
/// Crates that build or check the release but are not in it.
const DEVELOPMENT: &[&str] = &["xtask"];

/// One `[[package]]` of `Cargo.lock`.
#[derive(Debug, PartialEq, Eq)]
pub struct Locked {
    pub name: String,
    pub version: String,
    /// Where it comes from; `None` for a workspace member.
    pub source: Option<String>,
}

/// The packages of a `Cargo.lock`, in the file's order.
pub fn locked(lock: &str) -> Vec<Locked> {
    lock.split("[[package]]")
        .skip(1)
        .filter_map(|entry| {
            let field = |key: &str| {
                entry.lines().find_map(|line| {
                    let value = line.strip_prefix(key)?.trim_start().strip_prefix('=')?;
                    Some(value.trim().trim_matches('"').to_owned())
                })
            };
            Some(Locked {
                name: field("name")?,
                version: field("version")?,
                source: field("source"),
            })
        })
        .collect()
}

/// A JSON string literal.
fn quoted(text: &str) -> String {
    let mut out = String::from("\"");
    for c in text.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            c if u32::from(c) < 0x20 => {
                let _ = write!(out, "\\u{:04x}", u32::from(c));
            }
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

/// One package entry, as JSON members.
fn package(id: &str, name: &str, version: &str, ours: bool, location: &str) -> String {
    let (licence, supplier) = if ours {
        ("GPL-3.0-or-later", "Person: Sebastien Rousseau")
    } else {
        ("NOASSERTION", "NOASSERTION")
    };
    let copyright = if ours { "2026 Sebastien Rousseau" } else { "NOASSERTION" };
    format!(
        "    {{\n      \"SPDXID\": {},\n      \"name\": {},\n      \"versionInfo\": {},\n      \
         \"supplier\": {},\n      \"downloadLocation\": {},\n      \"filesAnalyzed\": false,\n      \
         \"licenseConcluded\": {},\n      \"licenseDeclared\": {},\n      \"copyrightText\": {}\n    }}",
        quoted(id),
        quoted(name),
        quoted(version),
        quoted(supplier),
        quoted(location),
        quoted(licence),
        quoted(licence),
        quoted(copyright),
    )
}

/// The SPDX document for release `version`, written at `created`
/// (`YYYY-MM-DDThh:mm:ssZ`), from the text of `Cargo.lock`.
pub fn document(version: &str, created: &str, lock: &str) -> String {
    let source = format!("git+{REPOSITORY}@v{version}");
    let crates: Vec<Locked> = locked(lock)
        .into_iter()
        .filter(|c| !DEVELOPMENT.contains(&c.name.as_str()))
        .collect();
    let mut packages = vec![package("SPDXRef-Package-Makiniri", "Makiniri", version, true, &source)];
    let mut relationships = vec![relationship(
        "SPDXRef-DOCUMENT",
        "DESCRIBES",
        "SPDXRef-Package-Makiniri",
    )];
    for c in &crates {
        let id = format!("SPDXRef-Package-crate-{}", c.name);
        let location = c.source.as_ref().map_or(source.as_str(), |_| "NOASSERTION");
        packages.push(package(&id, &c.name, &c.version, c.source.is_none(), location));
        relationships.push(relationship("SPDXRef-Package-Makiniri", "CONTAINS", &id));
    }
    format!(
        "{{\n  \"spdxVersion\": \"SPDX-2.3\",\n  \"dataLicense\": \"CC0-1.0\",\n  \
         \"SPDXID\": \"SPDXRef-DOCUMENT\",\n  \"name\": {},\n  \"documentNamespace\": {},\n  \
         \"creationInfo\": {{\n    \"created\": {},\n    \"creators\": [\"Tool: makiniri-xtask-{}\"]\n  }},\n  \
         \"packages\": [\n{}\n  ],\n  \"relationships\": [\n{}\n  ]\n}}\n",
        quoted(&format!("makiniri-{version}")),
        quoted(&format!("{REPOSITORY}/sbom/{version}")),
        quoted(created),
        version,
        packages.join(",\n"),
        relationships.join(",\n"),
    )
}

fn relationship(from: &str, kind: &str, to: &str) -> String {
    format!(
        "    {{\"spdxElementId\": {}, \"relationshipType\": {}, \"relatedSpdxElement\": {}}}",
        quoted(from),
        quoted(kind),
        quoted(to)
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    const LOCK: &str = "# generated\nversion = 4\n\n[[package]]\nname = \"makiniri-layout\"\nversion = \"0.0.2\"\n\n\
                        [[package]]\nname = \"xtask\"\nversion = \"0.0.2\"\n";

    #[test]
    fn the_lockfile_is_read_package_by_package() {
        let third = format!("{LOCK}\n[[package]]\nname = \"left-pad\"\nversion = \"1.0.0\"\nsource = \"registry+x\"\n");
        let packages = locked(&third);
        assert_eq!(packages.len(), 3);
        assert_eq!(
            packages[0],
            Locked {
                name: "makiniri-layout".into(),
                version: "0.0.2".into(),
                source: None
            }
        );
        assert_eq!(packages[2].source.as_deref(), Some("registry+x"));
        assert!(
            locked("[[package]]\nversion = \"1\"\n").is_empty(),
            "no name, no package"
        );
        assert!(
            locked("[[package]]\nname = \"a\"\n").is_empty(),
            "no version, no package"
        );
        let longer = locked("[[package]]\nnamespace\nname = \"a\"\nversion = \"1\"\n");
        assert_eq!(longer[0].name, "a", "a longer key is not the name");
    }

    #[test]
    fn the_document_lists_what_ships_and_nothing_else() {
        let sbom = document("0.0.2", "2026-12-18T12:00:00Z", LOCK);
        assert!(sbom.starts_with("{\n  \"spdxVersion\": \"SPDX-2.3\""));
        assert!(sbom.contains("\"created\": \"2026-12-18T12:00:00Z\""));
        assert!(sbom.contains("\"name\": \"Makiniri\""));
        assert!(sbom.contains("\"SPDXRef-Package-crate-makiniri-layout\""));
        assert!(!sbom.contains("xtask\""), "development tools are not in the release");
        assert!(sbom.contains("\"downloadLocation\": \"git+https://github.com/sebastienrousseau/makiniri@v0.0.2\""));
        assert_eq!(sbom.matches("\"relationshipType\": \"CONTAINS\"").count(), 1);
        assert_eq!(
            sbom,
            document("0.0.2", "2026-12-18T12:00:00Z", LOCK),
            "the same input, the same bytes"
        );
    }

    #[test]
    fn a_third_party_crate_is_listed_without_a_claim_about_it() {
        let third = format!("{LOCK}\n[[package]]\nname = \"left-pad\"\nversion = \"1.0.0\"\nsource = \"registry+x\"\n");
        let sbom = document("0.0.2", "2026-12-18T12:00:00Z", &third);
        let entry = sbom.split("SPDXRef-Package-crate-left-pad").nth(1).unwrap_or_default();
        assert!(entry.contains("\"licenseDeclared\": \"NOASSERTION\""));
        assert!(entry.contains("\"downloadLocation\": \"NOASSERTION\""));
        assert!(entry.contains("\"supplier\": \"NOASSERTION\""));
    }

    #[test]
    fn strings_are_escaped() {
        assert_eq!(quoted("a\"b\\c\nd"), "\"a\\\"b\\\\c\\u000ad\"");
    }
}
