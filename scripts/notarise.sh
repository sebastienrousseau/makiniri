#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Notarise the release set scripts/bundle.sh wrote to build/dist (plan
# P1.12): send the app zip to Apple's notary service, staple the ticket
# to the app, zip it again, check that zip as a quarantined download is
# accepted by Gatekeeper, and write SHA256SUMS again. The release
# workflow and the maintainer's Mac run the same steps.
#
#   NOTARY_PROFILE=makiniri scripts/notarise.sh
#       a notarytool keychain profile (the maintainer's Mac)
#   NOTARY_KEY=FILE NOTARY_KEY_ID=ID NOTARY_ISSUER=UUID scripts/notarise.sh
#       an App Store Connect API key (the release workflow)
#   MAKINIRI_BUILD=DIR ...   the build folder, if not build/
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${MAKINIRI_BUILD:-$root/build}"
version="$(sed -n 's/^version = "\(.*\)"/\1/p' "$root/Cargo.toml" | head -1)"
app="$out/Makiniri.app"
dist="$out/dist"
zip="$dist/Makiniri-$version.zip"

if [[ -n "${NOTARY_KEY:-}" ]]; then
  credentials=(--key "$NOTARY_KEY" --key-id "${NOTARY_KEY_ID:?}" --issuer "${NOTARY_ISSUER:?}")
else
  credentials=(--keychain-profile "${NOTARY_PROFILE:-makiniri}")
fi

[[ -f "$zip" ]] || { echo "notarise.sh: no $zip; run scripts/bundle.sh from a clean commit" >&2; exit 1; }
codesign --verify --strict --deep "$app"

xcrun notarytool submit "$zip" "${credentials[@]}" --wait --timeout 30m
xcrun stapler staple "$app"
xcrun stapler validate "$app"

rm "$zip"
ditto -c -k --keepParent "$app" "$zip"

# The zip as a browser leaves it: unpacked, quarantined, then judged.
check="$(mktemp -d)"
trap 'rm -rf "$check"' EXIT
ditto -x -k "$zip" "$check"
xattr -w com.apple.quarantine "0081;$(printf %x "$(date +%s)");Safari;" "$check/Makiniri.app"
spctl --assess --verbose=2 --type exec "$check/Makiniri.app"
codesign --verify --strict --deep "$check/Makiniri.app"

(cd "$dist" && shasum -a 256 "Makiniri-$version.zip" "makiniri-$version-source.tar.gz" \
  "makiniri-$version.spdx.json" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
echo "notarised: $dist"
