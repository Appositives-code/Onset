#!/bin/bash
# Packs build/Onset.app into Onset.dmg with a shortcut to Applications.
# Also makes Onset.dmg. Onset 1.1 looks for that exact name, with Onset.app inside, so attach both to a release.
set -euo pipefail
cd "$(dirname "$0")"
pack() { local S=build/dmg-$1; rm -rf "$S"; mkdir -p "$S"
  ditto build/Onset.app "$S/$1.app"; ln -s /Applications "$S/Applications"; rm -f "../$1.dmg"
  hdiutil create -quiet -volname "$1" -srcfolder "$S" -fs HFS+ -format UDZO "../$1.dmg"
  hdiutil verify -quiet "../$1.dmg"; ls -lh "../$1.dmg"; }
pack Onset & A=$!; pack Onset & B=$!; wait $A; wait $B
