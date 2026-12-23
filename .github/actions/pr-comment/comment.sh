#!/usr/bin/env bash
set -euo pipefail

[[ "$KEY" =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "::error::Invalid comment key."; exit 1; }
marker="<!-- newgent-ci:$KEY -->"
body="$marker"$'\n'"$BODY"
comments="repos/$GITHUB_REPOSITORY/issues"

ids="$(gh api --paginate "$comments/$PR/comments?per_page=100" --jq \
  ".[] | select(.user.login == \"github-actions[bot]\" and (.body | startswith(\"$marker\"))) | .id")"
id="${ids%%$'\n'*}"

if [ -n "$id" ]; then
  gh api --silent -X PATCH "$comments/comments/$id" -f body="$body"
else
  gh api --silent -X POST "$comments/$PR/comments" -f body="$body"
fi
