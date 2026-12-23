#!/bin/bash
# Keeps files in a draft release, which only people who can write to this repository see. Usage: draft.sh <tag> <title> <file>...
# NOTES=<file> gives it release notes. Replaces an earlier draft of the same name. It refuses to touch a release that has been published.
set -e; T=$1; N=$2; shift 2
W=(--notes "Made by a check run. Not published."); [ -z "$NOTES" ] || W=(--notes-file "$NOTES")
gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" --jq ".[]|select(.tag_name==\"$T\")|\"\(.id) \(.draft)\"" > drafts.txt
if grep -q false drafts.txt; then echo "$T is already published, so it was left alone."; exit 0; fi
while read -r id _; do gh api -X DELETE "repos/$GITHUB_REPOSITORY/releases/$id"; done < drafts.txt
gh release create "$T" --repo "$GITHUB_REPOSITORY" --draft --target "$GITHUB_SHA" --title "$N" "${W[@]}" "$@"
