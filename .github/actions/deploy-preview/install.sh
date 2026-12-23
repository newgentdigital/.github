#!/usr/bin/env bash
# npm is on the runner. Setting up Bun would restore it from a cache that a build could have changed.
set -euo pipefail

mkdir -p "$RUNNER_TEMP/cf"
cp "$(dirname "$0")"/package*.json "$RUNNER_TEMP/cf/"
npm ci --prefix "$RUNNER_TEMP/cf" --ignore-scripts --no-audit --no-fund
