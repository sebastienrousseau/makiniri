// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The README against `~/Code/README-TEMPLATE.md` (`~/Code/AGENTS.md`
//! 7.3): its sections in the template's order, none missing, and no
//! template variable left unfilled.

/// The template's `##` sections, in order, with the project's name.
const SECTIONS: [&str; 17] = [
    "Contents",
    "Install",
    "Requirements",
    "Quick Start",
    "The Makiniri ecosystem",
    "Capabilities at a glance",
    "Ecosystem comparison",
    "Benchmarks",
    "Features",
    "Configuration",
    "Examples",
    "When not to use Makiniri",
    "Development",
    "Security",
    "Documentation",
    "Stability guarantees",
    "License",
];

/// What is wrong with `text` as the README; empty when nothing is.
pub fn check(text: &str) -> Vec<String> {
    let mut failures = Vec::new();
    let mut fenced = false;
    let mut found = Vec::new();
    for (n, line) in text.lines().enumerate() {
        if line.trim_start().starts_with("```") {
            fenced = !fenced;
            continue;
        }
        if fenced {
            continue;
        }
        if line.contains("{{") {
            failures.push(format!("README.md:{}: unfilled template variable", n + 1));
        }
        if let Some(heading) = line.strip_prefix("## ") {
            found.push(heading.trim());
        }
    }
    let mut rest = found.iter();
    for section in SECTIONS {
        if !rest.any(|h| *h == section) {
            failures.push(format!(
                "README.md: section `{section}` is missing or out of the template's order"
            ));
            rest = found.iter();
        }
    }
    failures
}

#[cfg(test)]
mod tests {
    use super::*;

    fn readme(sections: &[&str]) -> String {
        sections
            .iter()
            .fold(String::new(), |text, s| text + "## " + s + "\n\ntext\n\n")
    }

    #[test]
    fn the_template_order_passes() {
        assert_eq!(check(&readme(&SECTIONS)), Vec::<String>::new());
    }

    #[test]
    fn a_missing_or_moved_section_is_named() {
        let mut moved = SECTIONS.to_vec();
        moved.swap(0, 1);
        assert_eq!(
            check(&readme(&moved)),
            vec!["README.md: section `Install` is missing or out of the template's order"]
        );
        let missing = readme(&SECTIONS[1..]);
        assert_eq!(check(&missing).len(), 1);
    }

    #[test]
    fn a_variable_counts_outside_code_only() {
        let mut text = readme(&SECTIONS);
        text.push_str("```\n{{IN_CODE}}\n## Not a heading\n```\nsee {{PROJECT_NAME}}\n");
        let lines = text.lines().count();
        assert_eq!(
            check(&text),
            vec![format!("README.md:{lines}: unfilled template variable")]
        );
    }
}
