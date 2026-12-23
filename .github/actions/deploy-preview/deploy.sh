#!/usr/bin/env bash
# Deploys the build in RUNNER_TEMP/preview with the cf that install.sh installed.
set -euo pipefail

cd "$RUNNER_TEMP/preview"
export CF_SEND_TELEMETRY=false
# The result is JSON on stdout, everything else goes to stderr.
"$RUNNER_TEMP/cf/node_modules/.bin/cf" previews deploy --prebuilt --preview-name "$NAME" > "$RUNNER_TEMP/preview.json"
url="$(jq -r '.preview_urls[0] // empty' "$RUNNER_TEMP/preview.json")"
# The URL ends up in a comment, and the build could influence it.
if [ -n "$url" ] && ! [[ "$url" =~ ^https://[A-Za-z0-9./_-]+$ ]]; then
  echo "::error::Unexpected preview URL."
  exit 1
fi
echo "url=$url" >> "$GITHUB_OUTPUT"
