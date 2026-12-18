#!/bin/bash
#
# Installs the latest release of Tally, or updates the copy you have:
#
#   curl -fsSL https://raw.githubusercontent.com/minhtu2501/tally/main/install.sh | bash
#
# It downloads the DMG from GitHub, checks it, copies Tally.app to /Applications
# (or ~/Applications if you can't write there), and opens it. It never uses sudo,
# changes security settings, or touches your notes and preferences.
#
# For testing:
#   TALLY_INSTALL_DIR=/some/folder   install there instead
#   TALLY_NO_OPEN=1                  don't open Tally at the end

set -euo pipefail

REPO="https://github.com/minhtu2501/tally"
BUNDLE_ID="io.github.minhtu2501.tally"

TMP=""    # temporary folder: the download and the mounted image
STAGE=""  # hidden folder beside the destination: the new copy, then the old one
APP=""    # where Tally.app goes

say() { printf '%s\n' "$*"; }
die() { printf 'Tally was not installed: %s\n' "$*" >&2; exit 1; }

download() { curl -fsSL --proto '=https' --connect-timeout 20 "$@"; }

bundle_id() {
  /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true
}

# Runs on every exit, including errors and Ctrl-C.
cleanup() {
  trap '' INT TERM HUP
  set +e
  if [ -n "$STAGE" ]; then
    # The old app was moved aside but the new one never arrived: put it back.
    if [ -d "$STAGE/old/Tally.app" ] && [ ! -e "$APP" ]; then
      mv "$STAGE/old/Tally.app" "$APP" && say "Your previous copy of Tally is back in place." >&2
    fi
    if [ -d "$STAGE/old/Tally.app" ] && [ ! -e "$APP" ]; then
      say "Could not restore your previous copy. It is in $STAGE/old" >&2
    else
      rm -rf "$STAGE" || say "Could not remove $STAGE. You can delete it." >&2
    fi
  fi
  if [ -n "$TMP" ]; then
    hdiutil detach -quiet "$TMP/mount" >/dev/null 2>&1 ||
      hdiutil detach -quiet -force "$TMP/mount" >/dev/null 2>&1
    rm -rf "$TMP" || say "Could not remove $TMP. You can delete it." >&2
  fi
}

# Stops unless the destination is free, or holds a copy of Tally that isn't running.
check_destination() {
  if [ -e "$APP" ] || [ -L "$APP" ]; then
    if [ -L "$APP" ] || [ "$(bundle_id "$APP")" != "$BUNDLE_ID" ]; then
      die "$APP is a different app. Move or rename it, then run the line again."
    fi
  fi
  if ps -axo comm= | grep -Fx "$APP/Contents/MacOS/Tally" >/dev/null; then
    die "Tally is running. Quit it, then run the line again."
  fi
}

check_app() {
  codesign --verify --deep --strict "$1" || die "the app's code signature is not valid."
  [ "$(bundle_id "$1")" = "$BUNDLE_ID" ] || die "the download does not contain the expected app."
}

main() {
  # Use only the tools that come with macOS.
  PATH=/usr/bin:/bin:/usr/sbin:/sbin

  [ "$(uname -s)" = Darwin ] || die "Tally only runs on macOS."
  local macos
  macos=$(sw_vers -productVersion)
  [ "${macos%%.*}" -ge 14 ] || die "Tally needs macOS 14 or later. This Mac has macOS $macos."

  trap cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP

  # Choose the destination.
  local dir="${TALLY_INSTALL_DIR:-}"
  if [ -z "$dir" ]; then
    dir=/Applications
    [ -w "$dir" ] || dir="$HOME/Applications"
  fi
  mkdir -p "$dir" || die "could not create $dir."
  [ -w "$dir" ] || die "you don't have permission to write to $dir."
  dir=$(cd "$dir" && pwd -P)
  APP="$dir/Tally.app"
  check_destination

  # Find the latest version. GitHub redirects this address to .../releases/tag/v<version>.
  local url tag version
  url=$(download --head -o /dev/null -w '%{url_effective}' "$REPO/releases/latest") ||
    die "could not reach GitHub. Check your connection and try again."
  tag="${url##*/}"
  [[ "$tag" =~ ^v[0-9]+(\.[0-9]+){1,3}$ ]] || die "could not find the latest release on GitHub."
  version="${tag#v}"

  # Download the DMG and compare it with the published SHA-256.
  say "Downloading Tally $version..."
  TMP=$(mktemp -d "${TMPDIR:-/tmp}/tally-install.XXXXXX")
  local dmg="$TMP/Tally-$version.dmg" expected actual
  download -o "$dmg" "$REPO/releases/download/$tag/Tally-$version.dmg" ||
    die "the download failed. Try again."
  download -o "$dmg.sha256" "$REPO/releases/download/$tag/Tally-$version.dmg.sha256" ||
    die "the checksum download failed. Try again."
  expected=$(awk 'NR == 1 { print $1 }' "$dmg.sha256")
  actual=$(shasum -a 256 "$dmg" | awk '{ print $1 }')
  [ "$actual" = "$expected" ] || die "the download does not match its published SHA-256. Try again."

  # Mount the DMG out of sight and check the app inside.
  mkdir "$TMP/mount"
  hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$TMP/mount" "$dmg" </dev/null ||
    die "could not open the downloaded DMG."
  check_app "$TMP/mount/Tally.app"

  # Copy it beside the destination, then swap. The cleanup step deletes the old
  # copy, or puts it back if the swap did not finish.
  say "Installing..."
  STAGE=$(mktemp -d "$dir/.tally-install.XXXXXX")
  mkdir "$STAGE/new" "$STAGE/old"
  ditto "$TMP/mount/Tally.app" "$STAGE/new/Tally.app" || die "could not copy the app to $dir."
  check_app "$STAGE/new/Tally.app"
  check_destination
  if [ -e "$APP" ]; then
    mv "$APP" "$STAGE/old/Tally.app" || die "could not replace $APP."
  fi
  mv "$STAGE/new/Tally.app" "$APP" || die "could not move the new copy to $APP."

  say "Tally $version is installed at $APP"
  if xattr -p com.apple.quarantine "$APP" >/dev/null 2>&1; then
    say "macOS marked this copy as a download. If it won't open, go to"
    say "System Settings > Privacy & Security and click Open Anyway."
  fi
  if [ "${TALLY_NO_OPEN:-}" != 1 ]; then
    open "$APP" || say "Tally could not be opened automatically. Open it from $dir."
  fi
}

# Keep this last, so a download that is cut off runs nothing.
main
