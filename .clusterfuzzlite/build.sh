#!/bin/bash
# SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds every cargo-fuzz target in fuzz/ for ClusterFuzzLite
# (~/Code/AGENTS.md 6.1), each with its committed seeds as
# <target>_seed_corpus.zip and its dictionary as <target>.dict. The gate
# replays the same seeds (crates/makiniri-layout/tests/fuzz_seeds.rs).
#
# `set` is in the body: the build runs this through `bash`, which drops
# shebang flags.
set -euo pipefail
cd "${SRC:?}/makiniri"
: "${OUT:?}"

# The base image's nightly wins over any stable pin; cargo-fuzz needs it.
cargo fuzz build -O

triple="$(rustc -vV | sed -n 's/^host: //p')"
built=0
for source in fuzz/fuzz_targets/*.rs; do
  target="$(basename "$source" .rs)"
  cp "fuzz/target/${triple}/release/${target}" "${OUT}/"
  built=$((built + 1))
  if compgen -G "fuzz/seeds/${target}/*" > /dev/null; then
    (cd "fuzz/seeds/${target}" && zip -q -j "${OUT}/${target}_seed_corpus.zip" ./*)
  fi
  if [[ -f "fuzz/dictionaries/${target}.dict" ]]; then
    cp "fuzz/dictionaries/${target}.dict" "${OUT}/${target}.dict"
  fi
  echo "${target}: built"
done

# An empty target list would otherwise pass as a build.
if [[ $built -eq 0 ]]; then
  echo "error: no fuzz targets in fuzz/fuzz_targets" >&2
  exit 1
fi
