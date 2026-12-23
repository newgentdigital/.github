#!/usr/bin/env bash
set -euo pipefail

if [ "$RUNNER_ARCH" != X64 ]; then
  echo "::error::install-tool supports x64 runners only, not $RUNNER_ARCH."
  exit 1
fi
asset="${ASSET//\{version\}/${VERSION#v}}"
binary="${BINARY//\{version\}/${VERSION#v}}"
work="$(mktemp -d "$RUNNER_TEMP/tool.XXXXXX")"
bin="$RUNNER_TEMP/bin"

curl -fsSL --retry 3 -o "$work/$asset" "https://github.com/$REPO/releases/download/$VERSION/$asset"
echo "$SHA256  $work/$asset" | sha256sum --check --quiet -
tar -xzf "$work/$asset" -C "$work" "$binary"
mkdir -p "$bin"
install -m 0755 "$work/$binary" "$bin/"
rm -rf "$work"
echo "$bin" >> "$GITHUB_PATH"
