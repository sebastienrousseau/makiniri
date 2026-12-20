# SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# ClusterFuzzLite's build image for Rust (~/Code/AGENTS.md 6.1), pinned by
# digest so the tag cannot change what builds; Dependabot moves it.
FROM gcr.io/oss-fuzz-base/base-builder-rust:v1@sha256:6dcc9747714999670c3e4d03fdbd598f39161f6a3dc7424d694e1ea8c097d8f2
COPY . $SRC/makiniri
WORKDIR $SRC/makiniri
COPY .clusterfuzzlite/build.sh $SRC/
