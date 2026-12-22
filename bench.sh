#!/bin/bash
# Measures Onset beside other free Mac apps on the same Mac: size on disk, memory and processor time while idle.
# Usage: bench.sh <Onset.app>. Every app is opened as a new user would see it, one at a time, in turn. Meant for a spare Mac: it downloads the other apps.
D=$(mktemp -d); OUT="$PWD/bench.txt"; N=${ROUNDS:-5}; : > "$OUT"; mkdir "$D/apps"; cp -R "$1" "$D/apps/"
for r in vorssaint/vorssaint-utils TheBoredTeam/boring.notch; do
  mkdir "$D/get"; gh release download -R $r --pattern '*.dmg' -D "$D/get" || echo "INFO no download for $r" >> "$OUT"
  for f in "$D/get"/*.dmg; do [ -f "$f" ] || continue; hdiutil attach -nobrowse -readonly -mountpoint "$D/m" "$f" > /dev/null && { cp -R "$D/m"/*.app "$D/apps/"; hdiutil detach "$D/m" > /dev/null; break; }; done
  rm -rf "$D/get"
done
pids() { ps -axo pid=,comm= | awk -v a="$1/" 'index($0, a) { print $1 }'; }
cpu() { for p in $(pids "$1"); do ps -o cputime= -p $p; done | awk -F: '{ s = 0; for (i = 1; i <= NF; i++) s = s * 60 + $i; t += s } END { printf "%.2f", t }'; }
mem() { for p in $(pids "$1"); do footprint -p $p -f bytes 2>/dev/null | sed -n 's/.*Footprint: \([0-9]*\) B.*/\1/p' | head -1; done | awk '{ t += $1 } END { printf "%.1f", t / 1048576 }'; }
sw_vers -productVersion >> "$OUT"; sysctl -n machdep.cpu.brand_string hw.memsize >> "$OUT"
for a in "$D"/apps/*.app; do echo "SIZE|$(basename "$a")|$(defaults read "$a/Contents/Info" CFBundleShortVersionString)|$(du -sk "$a" | cut -f1) KB|$(lipo -archs "$a/Contents/MacOS/"* 2>/dev/null | head -1)" >> "$OUT"; done
for ((i = 1; i <= N; i++)); do for a in "$D"/apps/*.app; do
  open -n "$a" || { echo "INFO $(basename "$a") did not open" >> "$OUT"; continue; }
  sleep 30; c=$(cpu "$a"); sleep 30; e=$(cpu "$a"); m=$(mem "$a")
  echo "RUN $i|$(basename "$a")|processes $(pids "$a" | wc -l | tr -d ' ')|memory $m MB|cpu $(echo "$c $e" | awk '{ printf "%.2f", ($2 - $1) / 30 * 100 }')%" >> "$OUT"
  [ $i = 1 ] && screencapture -x "bench-$(basename "$a" .app | tr ' ' '-').png"
  for p in $(pids "$a"); do kill $p 2>/dev/null; done; sleep 3; for p in $(pids "$a"); do kill -9 $p 2>/dev/null; done
done; done
cat "$OUT"
