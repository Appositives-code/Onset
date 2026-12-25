#!/bin/bash
# Signs a built Onset: bash sign.sh build/Onset.app
# Uses the certificate from certificate.sh. Without one the app still runs, but macOS sees every version as a new app and forgets its permissions.
set -euo pipefail
A=$1; ID=${SIGN:-$(security find-identity -p codesigning 2>/dev/null | awk '/"Onset Signing"/{print $2; exit}')}
if [ -z "$ID" ]; then
  [ -z "${NEEDS_CERTIFICATE:-}" ] || { echo "No \"Onset Signing\" certificate here. Run: bash certificate.sh"; exit 1; }
  echo "Signed without a certificate, so macOS will ask for permissions again after this version. Run: bash certificate.sh"; ID=-
fi
# From the inside out, because each signature covers what is inside it. "restrict" keeps other programs from loading code into Onset, which may ask the key keeper for what it saved.
codesign -f -s "$ID" "$A/Contents/Frameworks/libonsetmedia.dylib"; codesign -f -s "$ID" -i app.cove.helper "$A/Contents/MacOS/onset-helper"; codesign -f -o restrict -s "$ID" "$A"
