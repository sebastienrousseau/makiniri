#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Build the host and the two fixtures as app bundles in build/, signed
# with the Developer ID and the hardened runtime (plan P0.1, P1.12).
# The bundle identifiers are permanent: macOS keys permission grants on
# them (docs/adr/0001-bundle-identity.md).
#
#   scripts/bundle.sh            sign with the Developer ID in the keychain
#   SIGN=- scripts/bundle.sh     ad-hoc signature (CI, no keychain)
#   MAKINIRI_BUILD=DIR ...       build into DIR (emptied) in place of build/
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${MAKINIRI_BUILD:-$root/build}" # emptied first: a scratch folder in tests
version="$(sed -n 's/^version = "\(.*\)"/\1/p' "$root/Cargo.toml" | head -1)"
sign="${SIGN:-Developer ID Application: Sebastien Rousseau (X46A93VJAG)}"

cargo build --manifest-path "$root/Cargo.toml" --release --locked --package makiniri-layout --bin makiniri-strip
strip_model="$root/target/release/makiniri-strip"
swift build --package-path "$root/app" -c release
bin="$(swift build --package-path "$root/app" -c release --show-bin-path)"
rm -rf "$out" && mkdir -p "$out"

# bundle <product> <bundle id> <display name> <agent: true|false> [helper]
# A helper is copied beside the executable and signed first, as nested
# code must be.
bundle() {
  local app="$out/$3.app"
  mkdir -p "$app/Contents/MacOS"
  cp "$bin/$1" "$app/Contents/MacOS/$1"
  sed -e "s|@EXECUTABLE@|$1|" -e "s|@IDENTIFIER@|$2|" -e "s|@NAME@|$3|" \
    -e "s|@VERSION@|$version|" -e "s|@AGENT@|$4|" \
    "$root/app/Support/Info.plist.in" > "$app/Contents/Info.plist"
  plutil -lint -s "$app/Contents/Info.plist"
  # The owner's public update key, once made (makiniri-update keygen):
  # the app believes only releases signed by its private half.
  local key="$root/app/Support/update-key.pub"
  if [[ "$4" == true && -f "$key" ]]; then
    plutil -insert MakiniriUpdateKey -string "$(tr -d '[:space:]' < "$key")" "$app/Contents/Info.plist"
  fi
  # A product with an Icon Composer document gets its icon: Assets.car,
  # the layered icon macOS 26 draws in light, dark, tinted and clear,
  # and an .icns for older readers, both compiled by Xcode's actool.
  local icon="$root/app/Support/$1.icon"
  if [[ -d "$icon" ]]; then
    mkdir -p "$app/Contents/Resources"
    xcrun actool "$icon" --compile "$app/Contents/Resources" --platform macosx \
      --minimum-deployment-target 26.0 --app-icon "$1" --errors --warnings \
      --output-partial-info-plist "$out/$1-icon.plist" > /dev/null
    rm "$out/$1-icon.plist"
    plutil -insert CFBundleIconFile -string "$1" "$app/Contents/Info.plist"
    plutil -insert CFBundleIconName -string "$1" "$app/Contents/Info.plist"
  fi
  local flags=(--force --options runtime --sign "$sign")
  [[ "$sign" == "-" ]] || flags+=(--timestamp)
  if [[ $# -ge 5 ]]; then
    cp "$5" "$app/Contents/MacOS/"
    codesign "${flags[@]}" "$app/Contents/MacOS/$(basename "$5")"
  fi
  codesign "${flags[@]}" "$app"
  codesign --verify --strict --verbose=1 "$app"
}

bundle Makiniri com.sebastienrousseau.makiniri Makiniri true "$strip_model"
bundle MakiniriFixtureA com.sebastienrousseau.makiniri.fixture.A "Makiniri Fixture A" false
bundle MakiniriFixtureB com.sebastienrousseau.makiniri.fixture.B "Makiniri Fixture B" false
bundle MakiniriFixtureC com.sebastienrousseau.makiniri.fixture.C "Makiniri Fixture C" false
bundle MakiniriFixtureD com.sebastienrousseau.makiniri.fixture.D "Makiniri Fixture D" false
cp "$bin/makiniri-fixture-driver" "$bin/makiniri-strip-preview" "$bin/makiniri-update" "$out/"
cp "$strip_model" "$out/"
shasum -a 256 "$out/Makiniri.app/Contents/MacOS/Makiniri" | tee "$out/Makiniri.sha256"
# The bill of materials for this commit, beside what it describes.
sbom="$(cargo run --quiet --locked --manifest-path "$root/Cargo.toml" -p xtask -- sbom)"
cp "$sbom" "$out/"

# The release set in build/dist (plan P1.12): the app as a zip (what is
# notarised and downloaded), its Corresponding Source, the bill of
# materials, and SHA256SUMS listing every one. The source is the commit,
# so a tree with uncommitted changes gets no source and no set: a
# release is built from a clean commit.
if [[ -n "$(git -C "$root" status --porcelain)" ]]; then
  echo "bundle.sh: uncommitted changes, so no release set in build/dist" >&2
  exit 0
fi
dist="$out/dist"
mkdir -p "$dist"
ditto -c -k --keepParent "$out/Makiniri.app" "$dist/Makiniri-$version.zip"
git -C "$root" archive --format=tar.gz --prefix="makiniri-$version/" \
  -o "$dist/makiniri-$version-source.tar.gz" HEAD
cp "$sbom" "$dist/"
(cd "$dist" && shasum -a 256 Makiniri-"$version".zip makiniri-"$version"-source.tar.gz \
  makiniri-"$version".spdx.json > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
