#!/usr/bin/env bash
# Installs what a build needs: the official Swift toolchain and its WebAssembly SDK. Safe to run again.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(cat .swift-version)"
SDK="swift-$VERSION-RELEASE_wasm"
CHECKSUM=01e9c7af493f398d545050d5279901fff0fd9f3d0bd2fb345fd5ea862063a734 # for 6.4.4, from swift.org; change it with .swift-version

command -v swiftly >/dev/null || brew install swiftly
[[ -f ~/.swiftly/config.json ]] || swiftly init --assume-yes --skip-install --no-modify-profile
. ~/.swiftly/env.sh
swiftly install "$VERSION" --assume-yes
swift sdk list | grep -qx "$SDK" ||
  swift sdk install "https://download.swift.org/swift-$VERSION-release/wasm-sdk/swift-$VERSION-RELEASE/$SDK.artifactbundle.tar.gz" --checksum "$CHECKSUM"
python3 -c 'import sys; sys.path.insert(0, "tools"); import web_build; web_build.check_node()' 2>/dev/null ||
  echo "Needed: Node 22.18 or newer, to compile engine/web: brew install node"
command -v wasm-opt >/dev/null || echo "Optional: 'brew install binaryen' makes downloads about a quarter smaller."
