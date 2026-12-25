#!/bin/bash
# Installs the newest Onset, or updates it:
#   curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
# It gets the disk image from Onset's GitHub releases, checks it against GitHub's checksum, and puts the app in Applications.
# Browsers mark what they download, and macOS then asks for approval in System Settings. A download made here has no such mark, so Onset simply opens. Nothing on your Mac is switched off.
set -euo pipefail
main() {
  local repo=Appositives-code/Onset dest=${ONSET_DEST:-/Applications} t m n u="" s="" i=0 v chip=Intel want
  say() { printf '%s\n' "$*"; }; stop() { say "$*" >&2; exit 1; }
  [ "$(uname)" = Darwin ] || stop "Onset for Mac needs a Mac."
  v=$(sw_vers -productVersion); [ "${v%%.*}" -ge 14 ] || stop "Onset needs macOS 14 or later. This Mac has $v."
  [ -w "$dest" ] || { dest=$HOME/Applications; mkdir -p "$dest"; }
  # Asked of the Mac itself, because a translated Terminal says Intel on Apple silicon.
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" != 1 ] || chip=Apple-silicon
  t=$(mktemp -d); m=$t/mount; trap 'hdiutil detach -quiet -force "'"$m"'" 2>/dev/null || true; rm -rf "'"$t"'"' EXIT
  say "Finding the newest Onset"
  curl -fsSL -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$repo/releases/latest" -o "$t/r.json" || stop "GitHub could not be reached. Try again later."
  # The version for this Mac's chip, or the one for both if a release has no other.
  for want in "Onset-$chip.dmg" Onset.dmg; do
    i=0; while [ -z "$u" ] && n=$(plutil -extract "assets.$i.name" raw -o - "$t/r.json" 2>/dev/null); do
      if [ "$n" = "$want" ]; then u=$(plutil -extract "assets.$i.browser_download_url" raw -o - "$t/r.json"); s=$(plutil -extract "assets.$i.digest" raw -o - "$t/r.json"); fi; i=$((i + 1))
    done
  done
  case $u in https://github.com/$repo/*) ;; *) stop "There is no Mac download in the newest release." ;; esac
  case $s in sha256:*) ;; *) stop "The release has no checksum, so it can't be checked." ;; esac
  say "Downloading $(plutil -extract tag_name raw -o - "$t/r.json") for $chip"; curl -fL --progress-bar "$u" -o "$t/Onset.dmg"
  [ "$(shasum -a 256 "$t/Onset.dmg" | cut -d' ' -f1)" = "${s#sha256:}" ] || stop "The download was damaged or changed. Nothing was installed."
  mkdir "$m"; hdiutil attach -quiet -nobrowse -readonly -mountpoint "$m" "$t/Onset.dmg"
  [ "$(plutil -extract CFBundleIdentifier raw "$m/Onset.app/Contents/Info.plist")" = app.cove.Cove ] && codesign --verify --deep --strict "$m/Onset.app" || stop "The app inside did not pass its check. Nothing was installed."
  rm -rf "$dest/.Onset-new.app"; ditto "$m/Onset.app" "$dest/.Onset-new.app"
  if [ -z "${ONSET_DEST:-}" ] && pgrep -xq Onset; then say "Closing the Onset that is open"; osascript -e 'quit app id "app.cove.Cove"' >/dev/null 2>&1 || true; for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq Onset || break; sleep 0.5; done; fi
  rm -rf "$dest/.Onset-old.app"; [ ! -e "$dest/Onset.app" ] || mv "$dest/Onset.app" "$dest/.Onset-old.app"
  mv "$dest/.Onset-new.app" "$dest/Onset.app" || { mv "$dest/.Onset-old.app" "$dest/Onset.app"; stop "The new app could not be put in place. The old one is still there."; }
  rm -rf "$dest/.Onset-old.app"; say "Onset is in $dest. Your settings are kept."
  [ -n "${ONSET_DEST:-}" ] || open "$dest/Onset.app"
}
main
