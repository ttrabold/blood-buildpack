#!/usr/bin/env bash
# scripts/package.sh [--cached] [OUTPUT.zip]
# Zips the buildpack for `cf create-buildpack`. --cached adds Blood and Clang, so that staging does
# not download them.
set -euo pipefail
. "$(dirname "$0")/../lib/common.sh"

export XZ_DEFAULTS=${XZ_DEFAULTS:--T0} # unpack Clang on all cores
cached=
if [ "${1:-}" = --cached ]; then cached=-cached; shift; fi
out=$(realpath -m "${1:-blood-buildpack$cached-v$(cat "$BUILDPACK_DIR/VERSION").zip}")

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -r "$BUILDPACK_DIR"/{bin,lib,VERSION,README.md,LICENSE,NOTICE} "$work"
if [ -n "$cached" ]; then
  mkdir "$work/dependencies"
  step "Fetching Blood $DEFAULT_BLOOD_VERSION"
  fetch_blood "$DEFAULT_BLOOD_VERSION" "$work/dependencies/$(blood_archive "$DEFAULT_BLOOD_VERSION")"
  step "Fetching Clang $CLANG_VERSION (about 1 GB)"
  fetch_clang "$work/dependencies/$(clang_archive)"
fi
rm -f "$out"
(cd "$work" && zip -qr "$out" .)
step "Wrote $out ($(du -h "$out" | cut -f1))"
