#!/usr/bin/env bash
# Installs everything a build needs: SwiftUIWeb at the pinned commit, then the Swift toolchain
# and WebAssembly SDK that commit asks for. Safe to run again.
set -euo pipefail
cd "$(dirname "$0")"
PIN="$(cat swiftuiweb.pin)"
VENDOR=.vendor/swiftui-web

if [[ ! -d $VENDOR/.git ]]; then
  mkdir -p "$VENDOR"
  git -C "$VENDOR" init -q
  git -C "$VENDOR" remote add origin https://github.com/iamcgn/swiftui-web.git
fi
if [[ "$(git -C "$VENDOR" rev-parse HEAD 2>/dev/null)" != "$PIN" ]]; then
  git -C "$VENDOR" fetch -q --depth 1 origin "$PIN"
  git -C "$VENDOR" checkout -q --detach "$PIN"
fi
"$VENDOR/scripts/bootstrap.sh"
