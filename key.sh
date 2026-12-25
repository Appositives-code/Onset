#!/bin/bash
# Builds the key keeper: bash key.sh. A release never needs this. A new build is a new program to macOS, and everyone would have to save their face and password again.
set -euo pipefail
cd "$(dirname "$0")"; K=Sources/Key/Key.xpc
ID=$(security find-identity -p codesigning 2>/dev/null | awk '/"Onset Signing"/{print $2; exit}'); [ -n "$ID" ] || { echo "No \"Onset Signing\" certificate here. Run: bash certificate.sh"; exit 1; }
rm -rf "$K"; mkdir -p "$K/Contents/MacOS"; cp Sources/Key/Info.plist "$K/Contents/"
clang -O2 -fobjc-arc -Wall -DLEAF="\"$ID\"" -arch x86_64 -arch arm64 -mmacosx-version-min=14.0 -framework Foundation -framework Security Sources/Key/key.m -o "$K/Contents/MacOS/Key"
strip -Sx "$K/Contents/MacOS/Key"; codesign -f -o runtime -s "$ID" "$K"; echo "built $K for $ID"
