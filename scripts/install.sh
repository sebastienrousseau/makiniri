#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Install or uninstall Makiniri.app (scorecard C3).
#
#   scripts/install.sh install     copy build/Makiniri.app into PREFIX
#   scripts/install.sh uninstall   remove it, its state and its settings
#
# PREFIX defaults to ~/Applications, so no administrator rights are
# needed. Nothing changes while Makiniri runs: quitting it puts every
# window back first. Uninstall keeps a recovery journal of windows not
# yet put back (the only record of where they belong) and stops; it also
# removes the Accessibility grant and settings for Makiniri's own bundle
# identifier, unless MAKINIRI_KEEP_SETTINGS is set (the tests set it).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
id="com.sebastienrousseau.makiniri"
app="${MAKINIRI_APP:-$root/build/Makiniri.app}"
prefix="${PREFIX:-$HOME/Applications}"
state="${MAKINIRI_STATE:-$HOME/Library/Application Support/Makiniri}"
process="${MAKINIRI_PROCESS:-Makiniri}"

fail() {
  echo "install.sh: $*" >&2
  exit 1
}

not_running() {
  if pgrep -x "$process" >/dev/null; then
    fail "Makiniri is running. Quit Makiniri from its menu first: that puts every window back."
  fi
}

install_app() {
  [[ -d "$app" ]] || fail "no $app: run make bundle first"
  codesign --verify --strict "$app" || fail "$app is not validly signed"
  not_running
  mkdir -p "$prefix"
  rm -rf "$prefix/Makiniri.app"
  ditto "$app" "$prefix/Makiniri.app"
  echo "Installed $prefix/Makiniri.app"
}

uninstall_app() {
  not_running
  for journal in journal.json journal.previous.json; do
    if [[ -e "$state/$journal" ]]; then
      fail "windows are not all back where they were ($state/$journal). Open Makiniri and choose Rescue Windows, then uninstall again."
    fi
  done
  rm -rf "$prefix/Makiniri.app" "$state"
  if [[ -z "${MAKINIRI_KEEP_SETTINGS:-}" ]]; then
    defaults delete "$id" 2>/dev/null || true
    tccutil reset Accessibility "$id" >/dev/null 2>&1 || true
  fi
  echo "Uninstalled Makiniri"
}

case "${1:-}" in
  install) install_app ;;
  uninstall) uninstall_app ;;
  *) fail "usage: scripts/install.sh install|uninstall" ;;
esac
