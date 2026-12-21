#!/bin/bash
# Packs build/Tide.app into Tide.dmg with a shortcut to Applications.
set -euo pipefail
cd "$(dirname "$0")"; S=build/dmg; rm -rf "$S"; mkdir -p "$S"
ditto build/Tide.app "$S/Tide.app"; ln -s /Applications "$S/Applications"; rm -f ../Tide.dmg
hdiutil create -quiet -volname Tide -srcfolder "$S" -fs HFS+ -format UDZO ../Tide.dmg
hdiutil verify -quiet ../Tide.dmg && ls -lh ../Tide.dmg
