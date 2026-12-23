#!/usr/bin/env bash
set -euo pipefail

# Without this file cf sets the project up by itself in CI.
if [ ! -f cloudflare.config.ts ]; then
  echo "::error::cloudflare.config.ts is missing."
  exit 1
fi
rm -rf .cloudflare/output
bunx --no-install cf build
if ! jq -e '.buildContext.isPreview == true' .cloudflare/output/v*/config.json > /dev/null; then
  echo "::error::cf didn't make a preview build. CLOUDFLARE_PREVIEW_BUILD may have changed in this version of cf."
  exit 1
fi
