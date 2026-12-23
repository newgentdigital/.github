#!/usr/bin/env bash
# Writes the exact Bun version to GITHUB_OUTPUT. A range would make runs differ over time, so it fails.
set -euo pipefail

version="${VERSION:-}"
if [ -z "$version" ] && [ -f package.json ]; then
  version="$(jq -r '.packageManager // "" | select(startswith("bun@")) | ltrimstr("bun@") | split("+")[0]' package.json)"
fi
if [ -z "$version" ] && [ -f .bun-version ]; then
  version="$(tr -d '[:space:]' < .bun-version)"
fi
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo '::error title=No exact Bun version::Set "packageManager": "bun@x.y.z" in package.json.'
  exit 1
fi
echo "version=$version" >> "$GITHUB_OUTPUT"
