#!/usr/bin/env bash
# Regenerates Tally/Assets.xcassets/AppIcon.appiconset and docs/media/app-icon.png
# from scripts/app-icon/render.swift. Needs only Xcode command line tools.
set -euo pipefail

cd -- "$(dirname -- "$0")/../.."
repo_root=$(pwd)

work=$(mktemp -d "${TMPDIR:-/tmp}/tally-app-icon.XXXXXX")
trap 'rm -rf -- "$work"' EXIT

target="$(uname -m)-apple-macosx14.0"
xcrun swiftc -O -target "$target" "$repo_root/scripts/app-icon/render.swift" -o "$work/render-icon"
"$work/render-icon" "$repo_root" "$@"
