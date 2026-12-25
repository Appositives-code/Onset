#!/bin/bash
# Runs every check on a built Onset. Usage: check.sh <Onset.app> [snapshots]
# ROUNDS=5 repeats them. TOOLS=1 also switches every optional tool on and off, which changes this Mac's settings while it runs, so it is meant for spare Macs.
C="$1/Contents/MacOS/Onset"; cd "$(dirname "$0")"; N=${ROUNDS:-1}; BAD=0; mkdir -p build; rm -f build/f-*.log
if [ -n "$2" ]; then rm -rf build/shots; "$C" --snapshots "$PWD/build/shots" > build/shots.log 2>&1; R=$?; echo "snapshots exit $R"; [ $R = 0 ] || BAD=1; fi
[ -d build/shots ] && export ONSET_PICTURES="$PWD/build/shots"
[ -n "$TOOLS" ] && export ONSET_KEYCHAIN_TEST=1
for ((r = 1; r <= N; r++)); do P=()
  for k in self-test live-check idle-check; do ( "$C" --$k > build/f-$k-$r.log 2>&1; echo "$k exit $?" >> build/f-$k-$r.log ) & P+=($!); done
  wait "${P[@]}"
  "$C" --memory-check > build/f-memory-check-$r.log 2>&1; echo "memory-check exit $?" >> build/f-memory-check-$r.log
  [ -n "$TOOLS" ] && { "$C" --tools-check > build/f-tools-check-$r.log 2>&1; echo "tools-check exit $?" >> build/f-tools-check-$r.log; }
  echo "round $r of $N: $(cat build/f-*-$r.log | grep -c '^PASS') passed, $(cat build/f-*-$r.log | grep -c '^FAIL') failed"
  cat build/f-*-$r.log | grep -E "FAIL|SKIP|exit|assertion|CPU use|battery details|INFO|ALL"
  cat build/f-*-$r.log | grep -qE "^FAIL|exit [1-9]" && BAD=1
done
exit $BAD
