#!/bin/bash
# Packs build/Onset.app into Onset.dmg with a shortcut to Applications.
set -euo pipefail
cd "$(dirname "$0")"
S=build/dmg; rm -rf "$S"; mkdir -p "$S"
codesign -dvv build/Onset.app 2>&1 | grep -q '^Authority=' || echo "Careful: this copy has no certificate, so an update to it makes macOS ask for permissions again. Run certificate.sh, then build again."
ditto build/Onset.app "$S/Onset.app"; ln -s /Applications "$S/Applications"; rm -f ../Onset.dmg
hdiutil create -quiet -volname Onset -srcfolder "$S" -fs HFS+ -format UDZO ../Onset.dmg
hdiutil verify -quiet ../Onset.dmg; ls -lh ../Onset.dmg
