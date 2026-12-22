#!/usr/bin/env bash
# Draws the README's pictures and animations from the app's own views and engine into docs/media.
#
#   scripts/render-readme-media.sh                 # everything
#   scripts/render-readme-media.sh hero trip       # only some scenes; see scripts/readme-media/Main.swift
#   OUTPUT=/tmp/media scripts/render-readme-media.sh
#
# Nothing appears on screen and nothing is recorded: the windows are drawn offscreen. The renderer has no
# network access and can't read Tally's own notes, and it keeps its settings in memory. Needs only Xcode.
set -euo pipefail

cd -- "$(dirname -- "$0")/.."
repo_root=$(pwd)
output=${OUTPUT:-"$repo_root/docs/media"}
mkdir -p -- "$output"
output=$(cd -- "$output" && pwd)

work=$(mktemp -d "${TMPDIR:-/tmp}/tally-media.XXXXXX")
trap 'rm -rf -- "$work"' EXIT

scenes=("$@")
if [[ ${#scenes[@]} -eq 0 ]]; then
    scenes=(hero vietnamese selection-total template salary-hover search settings copy-as-image update-available rates-status trip reference prices themes quick-notepad)
fi

sources() { find "$@" -name '*.swift' ! -name TallyApp.swift -print0; }
target="$(uname -m)-apple-macosx14.0"

echo "==> Building the engine"
sources TallyEngine/Sources | xargs -0 xcrun swiftc -O -wmo -parse-as-library -static -emit-library -emit-module \
    -module-name TallyEngine -target "$target" -emit-module-path "$work/TallyEngine.swiftmodule" -o "$work/libTallyEngine.a"

echo "==> Building the app's views"
sources Tally scripts/readme-media | xargs -0 xcrun swiftc -O -wmo -parse-as-library -module-name TallyMedia -target "$target" \
    -I "$work" -L "$work" -lTallyEngine \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker scripts/readme-media/Info.plist -o "$work/render"

profile="(version 1)(allow default)(deny network-outbound (remote ip))
(deny file-read* file-write* (subpath \"$HOME/Library/Application Support/Tally\"))"
mkdir "$work/notes"
sample_timestamp=${TALLY_MEDIA_TIMESTAMP:-$(date -u +"%Y-%m-%dT%H:%M:%SZ")}
for scene in "${scenes[@]}"; do
    echo "==> $scene"
    # Number formats follow the Region, so Vietnamese notes are drawn with a Vietnamese one.
    region=en_US
    [[ "$scene" == trip || "$scene" == vietnamese || "$scene" == copy-as-image || "$scene" == template || "$scene" == salary-hover ]] && region=vi_VN
    TZ=UTC TALLY_MEDIA_WORK="$work/notes" TALLY_MEDIA_TIMESTAMP="$sample_timestamp" sandbox-exec -p "$profile" "$work/render" "$scene" "$output" \
        -AppleLocale "$region" -AppleLanguages "(en)" -AppleInterfaceStyle Light -NSTextInsertionPointBlinkPeriodOn 1000000
done
