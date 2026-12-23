#!/bin/bash
# Downloads the projects behind this skill, each at the exact version that was read. Nothing in them is run.
# usage: library.sh [folder] [all]   ("all" adds the two very large ones: three.js and Orca)
D=$(realpath -m "${1:-$HOME/motion-library}"); L=$(cd "$(dirname "$0")" && pwd)/library.txt; mkdir -p "$D"; bad=0
while read -r kind r h; do
  [ "$kind" = all ] && [ "$2" != all ] && continue
  p="$D/$r"; [ "$(git -C "$p" rev-parse HEAD 2>/dev/null)" = "$h" ] && [ -n "$(ls "$p")" ] && { echo "have $r"; continue; }
  [ -d "$p/.git" ] || { git init -q "$p" && git -C "$p" remote add origin "https://github.com/$r"; }
  if GIT_LFS_SKIP_SMUDGE=1 git -C "$p" fetch -q --depth 1 origin "$h" && GIT_LFS_SKIP_SMUDGE=1 git -C "$p" -c advice.detachedHead=false checkout -q FETCH_HEAD; then echo "got  $r"; else echo "FAILED $r"; bad=1; fi
done < "$L"
exit $bad
