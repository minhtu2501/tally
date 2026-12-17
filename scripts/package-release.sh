#!/usr/bin/env bash
# Builds a universal (arm64 + x86_64) Release Tally.app, ad-hoc signs it, and packages
# Tally-<version>.dmg (Tally.app + an /Applications link) into the given output directory.
#
#   scripts/package-release.sh [output-dir]     # default: ./dist
#
# Uses only Xcode command line tools and hdiutil. The app is not notarized.
set -euo pipefail

cd -- "$(dirname -- "$0")/.."
repo_root=$(pwd)
output_dir=${1:-"$repo_root/dist"}
mkdir -p -- "$output_dir"
output_dir=$(cd -- "$output_dir" && pwd)

work=$(mktemp -d "${TMPDIR%/}/tally-release.XXXXXX")
trap 'rm -rf -- "$work"' EXIT

echo "==> Building Release (arm64 + x86_64)"
xcodebuild -project Tally.xcodeproj -scheme Tally -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$work/DerivedData" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
    -quiet build

app="$work/DerivedData/Build/Products/Release/Tally.app"
[[ -d "$app" ]] || { echo "error: $app was not built" >&2; exit 1; }

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$app/Contents/Info.plist")
echo "==> Tally $version ($build), architectures: $(lipo -archs "$app/Contents/MacOS/Tally")"

echo "==> Ad-hoc signing"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"

echo "==> Creating DMG"
stage="$work/dmg"
mkdir -p "$stage"
ditto "$app" "$stage/Tally.app"
ln -s /Applications "$stage/Applications"
dmg="$output_dir/Tally-$version.dmg"
rm -f -- "$dmg"
hdiutil create -quiet -volname "Tally $version" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg"
hdiutil verify -quiet "$dmg"

checksum=$(shasum -a 256 "$dmg" | awk '{print $1}')
echo "$checksum  $(basename "$dmg")" > "$dmg.sha256"
echo "==> $dmg"
echo "    size:    $(du -h "$dmg" | awk '{print $1}') ($(stat -f %z "$dmg") bytes)"
echo "    SHA-256: $checksum"
