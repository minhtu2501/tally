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
mnt=""
publish_tmp=""
attached_dev=""
attach_attempted=0

# Prints "mounted", "unmounted", or "unknown" (when stat cannot confirm).
mount_state() {
    local path=$1
    [[ -n "$path" && -d "$path" ]] || { echo unmounted; return 0; }
    local parent d_path d_parent
    parent=$(dirname -- "$path")
    d_path=$(stat -f '%d' "$path" 2>/dev/null) || d_path=""
    d_parent=$(stat -f '%d' "$parent" 2>/dev/null) || d_parent=""
    if [[ -z "$d_path" || -z "$d_parent" ]]; then
        echo unknown
    elif [[ "$d_path" != "$d_parent" ]]; then
        echo mounted
    else
        echo unmounted
    fi
}

cleanup() {
    local rc=$?
    set +e
    local retain_work=0

    # Detach before removing staging or work directories so an earlier cleanup
    # failure can never skip detachment. $mnt lives outside $work and is only
    # removed with rmdir (never rm -rf).
    if [[ "$attach_attempted" -eq 1 ]]; then
        local state
        state=$(mount_state "$mnt")
        if [[ "$state" != "unmounted" || -n "$attached_dev" ]]; then
            local target="$attached_dev"
            # Only query df when stat positively confirmed $mnt is a mountpoint.
            if [[ -z "$target" && "$state" == "mounted" ]]; then
                target=$(df -P "$mnt" 2>/dev/null | awk 'NR==2 {print $1}') || target=""
            fi
            target=${target:-"$mnt"}
            local detach_ok=0
            if hdiutil detach -quiet "$target" 2>/dev/null; then
                detach_ok=1
            fi
            state=$(mount_state "$mnt")
            if [[ "$detach_ok" -eq 0 || "$state" != "unmounted" ]]; then
                echo "warning: DMG volume may still be mounted ($target at $mnt; state=$state); retaining $mnt and $work for manual recovery" >&2
                retain_work=1
            else
                rmdir -- "$mnt" 2>/dev/null || echo "warning: could not remove mount dir $mnt" >&2
            fi
        else
            rmdir -- "$mnt" 2>/dev/null || echo "warning: could not remove mount dir $mnt" >&2
        fi
    elif [[ -n "$mnt" && -d "$mnt" ]]; then
        rmdir -- "$mnt" 2>/dev/null || echo "warning: could not remove mount dir $mnt" >&2
    fi

    if [[ -n "$publish_tmp" && -d "$publish_tmp" ]]; then
        rm -rf -- "$publish_tmp" || echo "warning: could not remove staging dir $publish_tmp" >&2
    fi

    if [[ "$retain_work" -eq 0 ]]; then
        rm -rf -- "$work" || echo "warning: could not remove work dir $work" >&2
    fi
    exit "$rc"
}
trap cleanup EXIT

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
publish_tmp=$(mktemp -d "$output_dir/.tally-publish.XXXXXX")
tmp_dmg="$publish_tmp/Tally-$version.dmg"
tmp_sha="$publish_tmp/Tally-$version.dmg.sha256"

if [[ -f "$app/Contents/Resources/AppIcon.icns" ]]; then
    cp "$app/Contents/Resources/AppIcon.icns" "$stage/.VolumeIcon.icns"
    rw_dmg="$work/Tally-$version-rw.dmg"
    hdiutil create -quiet -volname "Tally $version" -srcfolder "$stage" -fs HFS+ -format UDRW -ov "$rw_dmg"
    mnt=$(mktemp -d "${TMPDIR%/}/tally-release-mnt.XXXXXX")
    attach_out=""
    attach_attempted=1
    if attach_out=$(hdiutil attach -nobrowse -mountpoint "$mnt" "$rw_dmg"); then
        attached_dev=$(printf '%s\n' "$attach_out" | awk '/^\/dev\// {print $1; exit}')
    else
        attach_rc=$?
        attached_dev=$(printf '%s\n' "$attach_out" | awk '/^\/dev\// {print $1; exit}')
        exit "$attach_rc"
    fi
    xcrun SetFile -a C "$mnt"
    detach_target="${attached_dev:-$mnt}"
    hdiutil detach -quiet "$detach_target"
    detach_state=$(mount_state "$mnt")
    if [[ "$detach_state" != "unmounted" ]]; then
        echo "error: could not confirm DMG volume detached at $mnt ($detach_target; state=$detach_state)" >&2
        exit 1
    fi
    attached_dev=""
    attach_attempted=0
    rmdir -- "$mnt"
    mnt=""
    hdiutil convert -quiet "$rw_dmg" -format UDZO -o "$tmp_dmg"
else
    hdiutil create -quiet -volname "Tally $version" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$tmp_dmg"
fi
hdiutil verify -quiet "$tmp_dmg"

checksum=$(shasum -a 256 "$tmp_dmg" | awk '{print $1}')
echo "$checksum  $(basename "$dmg")" > "$tmp_sha"

if [[ -d "$dmg" || -d "$dmg.sha256" ]]; then
    echo "error: destination path is a directory ($dmg or $dmg.sha256)" >&2
    exit 1
fi

prev_dmg=""
if [[ -e "$dmg" || -L "$dmg" ]]; then
    prev_dmg="$publish_tmp/prev.dmg"
    cp -pP -- "$dmg" "$prev_dmg"
fi

mv -f -- "$tmp_dmg" "$dmg"
pub_rc=0
mv -f -- "$tmp_sha" "$dmg.sha256" || pub_rc=$?
if [[ "$pub_rc" -ne 0 ]]; then
    if [[ -n "$prev_dmg" ]]; then
        if ! mv -f -- "$prev_dmg" "$dmg"; then
            echo "warning: failed to restore previous $dmg; backup retained at $prev_dmg" >&2
            publish_tmp=""
        fi
    else
        rm -f -- "$dmg" || echo "warning: failed to remove partially published $dmg" >&2
    fi
    exit "$pub_rc"
fi

echo "==> $dmg"
echo "    size:    $(du -h "$dmg" | awk '{print $1}') ($(stat -f %z "$dmg") bytes)"
echo "    SHA-256: $checksum"
