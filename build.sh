#!/bin/bash
# Builds Onset.app with Apple's command line tools only.
set -euo pipefail
cd "$(dirname "$0")"; B=build; A=$B/Onset.app; MIN=14.0
SDK=$(xcrun --show-sdk-path)
rm -rf "$A"; mkdir -p "$A/Contents/"{MacOS,Resources,Frameworks,XPCServices}
one() { local a=$1; mkdir -p $B/$a
  clang -c -O2 -arch $a -mmacosx-version-min=$MIN Sources/CSMC/smc.c -o $B/$a/smc.o
  clang -c -O2 -fobjc-arc -arch $a -mmacosx-version-min=$MIN Sources/CSMC/shim.m -o $B/$a/shim.o
  swiftc ${OPT:--O} -wmo -file-prefix-map "$PWD"=. -swift-version 5 -target $a-apple-macosx$MIN -sdk "$SDK" -module-name Onset -import-objc-header Sources/CSMC/shim.h Sources/App/*.swift Sources/Glance/*.swift $B/$a/smc.o $B/$a/shim.o -framework IOKit -framework ScreenCaptureKit -framework AVKit -framework MetalKit -framework Vision -framework CoreML -framework ApplicationServices -framework IOBluetooth -framework EventKit -framework CoreAudio -framework ServiceManagement -framework Carbon -framework AVFoundation -framework SceneKit -framework PDFKit -framework LocalAuthentication -framework LocalAuthenticationEmbeddedUI -framework Security -framework OpenDirectory -framework Speech -o $B/$a/Onset; }
P=(); for a in ${ARCHS:-x86_64 arm64}; do one $a > $B/$a.log 2>&1 & P+=($!); done
clang -O2 -fobjc-arc -dynamiclib -arch x86_64 -arch arm64 -arch arm64e -mmacosx-version-min=$MIN -framework Foundation -install_name @rpath/libonsetmedia.dylib Sources/Media/onsetmedia.m -o "$A/Contents/Frameworks/libonsetmedia.dylib"
clang -O2 -Wall -arch x86_64 -arch arm64 -mmacosx-version-min=$MIN Sources/Helper/helper.c Sources/CSMC/smc.c -framework IOKit -o "$A/Contents/MacOS/onset-helper"
[ -f $B/Onset.icns ] || { swiftc Sources/icon.swift -o $B/icon && $B/icon $B/Onset.iconset && iconutil -c icns $B/Onset.iconset -o $B/Onset.icns; }
# The model that tells faces apart, in the form macOS runs. Made once.
[ -d $B/SFace.mlmodelc ] && [ $B/SFace.mlmodelc -nt Sources/Model/SFace.mlpackage/Data/com.apple.CoreML/weights/weight.bin ] || { swiftc -framework CoreML Sources/Model/compile.swift -o $B/compile && $B/compile Sources/Model/SFace.mlpackage $B/SFace.mlmodelc; }
F=0; for p in "${P[@]}"; do wait $p || F=1; done
[ $F = 0 ] || { grep -hE "error:" $B/*.log | sort -u | head -40; exit 1; }
O=(); for a in ${ARCHS:-x86_64 arm64}; do O+=($B/$a/Onset); done
lipo -create "${O[@]}" -output "$A/Contents/MacOS/Onset"; strip -Sx "$A/Contents/MacOS/Onset"
cp Info.plist "$A/Contents/"; plutil -replace OnsetRepository -string "${REPO:-$(cat .repository 2>/dev/null || true)}" "$A/Contents/Info.plist"; cp $B/Onset.icns Sources/Media/onsetmedia.pl "$A/Contents/Resources/"
cp -R Sources/Art/* "$A/Contents/Resources/"; cp -R $B/SFace.mlmodelc "$A/Contents/Resources/"; mkdir -p "$A/Contents/Resources/Licenses"; cp Sources/Glance/LICENSE "$A/Contents/Resources/Licenses/glance.txt"; cp Sources/Model/LICENSE "$A/Contents/Resources/Licenses/SFace.txt"
# GitHub's upload page forgets which files are programs.
chmod +x Sources/Key/Key.xpc/Contents/MacOS/Key
# The key keeper goes in as it is, never built again and never signed again, so macOS keeps letting it at what it saved (see key.sh).
cp -R Sources/Key/Key.xpc "$A/Contents/XPCServices/"
# Signed with Onset's own certificate when there is one (see certificate.sh), so macOS keeps its permissions from one version to the next.
bash sign.sh "$A"
codesign --verify --deep --strict "$A" && echo "built $A"
# The same app cut down to one chip, a smaller download for each. The updater picks the one that suits the Mac it runs on.
[ "$(lipo -archs "$A/Contents/MacOS/Onset" | wc -w)" -gt 1 ] || exit 0
part() { local d=$B/$1/Onset.app; shift; rm -rf "$d"; mkdir -p "$(dirname "$d")"; ditto "$@" "$A" "$d"; rm -rf "$d/Contents/XPCServices/Key.xpc"; cp -R Sources/Key/Key.xpc "$d/Contents/XPCServices/"; [ "$*" != "--arch x86_64" ] || plutil -remove LSRequiresNativeExecution "$d/Contents/Info.plist"; bash sign.sh "$d"; codesign --verify --deep --strict "$d" && echo "built $d for $(lipo -archs "$d/Contents/MacOS/Onset")"; }
part Apple-silicon --arch arm64 --arch arm64e
part Intel --arch x86_64
