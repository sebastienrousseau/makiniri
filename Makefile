# SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Developer tasks. `make check` is the single gate: it runs
# `cargo xtask ci`, which is every check CI runs.

.PHONY: help check source swift standards bundle baseline install uninstall sbom soak perf clean

help: ## List the tasks
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

check: ## Run every gate CI runs (Rust, sources, Swift, licences)
	cargo xtask ci

source: ## Source checks only: SPDX, em dash, observation-only, dependency baseline
	cargo xtask source

swift: ## Build, test and lint the Swift package, with and without private symbols
	cargo xtask swift

standards: ## Fail when a newer sebastienrousseau/standards release exists (network)
	cargo xtask standards

bundle: ## Build and sign Makiniri.app and the two fixture apps into build/
	scripts/bundle.sh

baseline: bundle ## Record the capability report of the signed app, launched as itself
	scripts/baseline.sh

sbom: ## Write the SPDX bill of materials for this commit to target/sbom/
	cargo xtask sbom

soak: ## Long run on fixture windows (SOAK=3600 seconds by default); takes the keyboard, so on an unused Mac
	MAKINIRI_SOAK_SECONDS=$(or $(SOAK),3600) swift test --package-path app --filter 'soak|SoakCounts'

perf: bundle ## Real apps against .perf-budgets, on this Mac only (moves your windows and puts them back)
	cargo xtask perf

install: bundle ## Install Makiniri.app into ~/Applications (PREFIX=... for another folder)
	scripts/install.sh install

uninstall: ## Remove Makiniri.app, its state, settings and Accessibility grant
	scripts/install.sh uninstall

clean: ## Remove build output
	cargo clean
	rm -rf app/.build build
