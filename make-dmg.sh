#!/bin/bash
# Packs build/Onset.app into Onset.dmg with a shortcut to Applications, and the versions for one chip into images of their own.
set -euo pipefail
cd "$(dirname "$0")"
case "$(codesign -dvv build/Onset.app 2>&1)" in *Authority=*) ;; *) echo "Careful: this copy has no certificate, so an update to it makes macOS ask for permissions again. Run certificate.sh, then build again." ;; esac
pack() { local s=build/dmg-$2 o=../$2.dmg; rm -rf "$s"; mkdir -p "$s"; ditto "$1" "$s/Onset.app"; ln -s /Applications "$s/Applications"; rm -f "$o"
  hdiutil create -quiet -volname Onset -srcfolder "$s" -fs HFS+ -format UDZO "$o"; hdiutil verify -quiet "$o"; rm -rf "$s"; ls -lh "$o"; }
pack build/Onset.app Onset
for c in Apple-silicon Intel; do [ ! -d "build/$c/Onset.app" ] || pack "build/$c/Onset.app" "Onset-$c"; done
