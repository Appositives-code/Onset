#!/bin/bash
# Runs every check on a built Tide at the same time. Usage: check.sh <Tide.app> [snapshots]
C="$1/Contents/MacOS/Tide"; cd "$(dirname "$0")"; P=()
for k in self-test live-check idle-check; do ( "$C" --$k > build/f-$k.log 2>&1; echo "$k exit $?" >> build/f-$k.log ) & P+=($!); done
[ -n "$2" ] && { rm -rf build/shots; "$C" --snapshots "$PWD/build/shots" > build/shots.log 2>&1 & P+=($!); }
wait "${P[@]}"; cat build/f-self-test.log build/f-live-check.log build/f-idle-check.log | grep -E "FAIL|exit|CPU use|battery details|INFO|ALL"; grep -hc PASS build/f-*.log | paste -sd+ - | sed 's/$/ checks passed/'
