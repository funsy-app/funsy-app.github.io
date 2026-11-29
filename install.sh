#!/bin/sh
# Installs or updates Funsy on a Mac:
#
#   curl -fsSL https://funsy-app.github.io/install.sh | sh
#
# A file a browser downloads is marked as coming from the internet, and macOS refuses
# to open an app from it unless Apple signed it ("Funsy is damaged"). curl doesn't mark
# what it downloads, so the app this installs opens like any other. FUNSY_DMG_URL
# installs that dmg instead of the latest release's.
set -eu

repo=funsy-app/funsy-app
page=https://funsy-app.github.io/#download
bundle_id=io.github.funsy-app.desktop

fail() {
  printf 'Funsy: %s\n' "$*" >&2
  exit 1
}

[ "$(uname -s)" = Darwin ] || fail "this installer is for macOS. Other systems: $page"
[ "$(uname -m)" = arm64 ] || fail "Funsy needs a Mac with Apple silicon (M1 or later)."

url=${FUNSY_DMG_URL:-}
if [ -z "$url" ]; then
  url=$(curl -fsL "https://api.github.com/repos/$repo/releases/latest" </dev/null |
    grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -n 1 | sed 's/.*"\(http[^"]*\)"$/\1/') || true
  [ -n "$url" ] || fail "couldn't find the latest release. Download it from $page"
fi

tmp=$(mktemp -d)
mnt=$tmp/volume
cleanup() {
  hdiutil detach -quiet "$mnt" </dev/null 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT INT TERM

printf 'Downloading %s\n' "${url##*/}"
curl -fL --progress-bar -o "$tmp/Funsy.dmg" "$url" </dev/null || fail "the download failed."

mkdir "$mnt"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$tmp/Funsy.dmg" </dev/null ||
  fail "couldn't open the downloaded disk image."
[ -d "$mnt/Funsy.app" ] || fail "the disk image has no Funsy.app."

# /Applications when this account may write there, else the account's own Applications.
dir=/Applications
if [ ! -w "$dir" ]; then
  dir=$HOME/Applications
  mkdir -p "$dir"
fi
app=$dir/Funsy.app

running() { pgrep -f "Funsy.app/Contents/MacOS/funsy" >/dev/null 2>&1; }
if running; then
  printf 'Quitting Funsy\n'
  osascript -e "tell application id \"$bundle_id\" to quit" </dev/null >/dev/null 2>&1 || true
  i=0
  while running && [ "$i" -lt 20 ]; do
    sleep 1
    i=$((i + 1))
  done
  running && fail "Funsy is still running. Quit it from its menu bar icon, then run this again."
fi

# Copied next to the old one first, so a failed copy leaves the installed Funsy alone.
# Settings and devices live in ~/Library/Application Support, not in the app.
rm -rf "$app.new"
ditto "$mnt/Funsy.app" "$app.new" || fail "couldn't copy Funsy into $dir."
rm -rf "$app"
mv "$app.new" "$app"
xattr -dr com.apple.quarantine "$app" 2>/dev/null || true

printf 'Funsy is installed in %s. Starting it.\n' "$dir"
open "$app"
