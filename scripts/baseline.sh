#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Record the capability report from the signed app, launched through
# LaunchServices so macOS judges Makiniri's own grants. Run from a
# terminal, the report would show the terminal's grant instead (F53).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
build="$(sw_vers -productVersion)-$(sw_vers -buildVersion)"
out="$root/docs/research/baseline/$build-launchservices.txt"
mkdir -p "$(dirname "$out")"
/usr/bin/open -n -W --stdout "$out" "$root/build/Makiniri.app" --args --report
echo "binary sha256: $(cut -d' ' -f1 "$root/build/Makiniri.sha256")" >> "$out"
echo "wrote $out"
