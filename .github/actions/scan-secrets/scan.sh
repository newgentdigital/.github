#!/usr/bin/env bash
# Scans the commits between BASE and HEAD, or everything when BASE is empty or unknown (a new branch
# or a forced push). Needs the full history. Logs can be public, so findings never show the secret.
set -euo pipefail

args=()
if [[ "${BASE:-}" =~ [1-9a-f] ]] && base="$(git merge-base "$BASE" HEAD 2> /dev/null)"; then
  if [ "$base" = "$(git rev-parse HEAD)" ]; then
    echo "No new commits to scan."
    exit 0
  fi
  args+=(--since-commit "$base")
fi

out="$(mktemp)"
trap 'rm -f "$out" "$out.log"' EXIT
status=0
trufflehog git "file://$PWD" --results=verified,unknown --json --no-update \
  --fail --fail-on-scan-errors "${args[@]}" > "$out" 2> "$out.log" || status=$?

case "$status" in
  0) echo "No secrets found." ;;
  183)
    # @json keeps a crafted file name from starting a new workflow command.
    jq -r 'select(.DetectorName) | .SourceMetadata.Data.Git as $g
      | "::error title=Secret found::\(.DetectorName) (\(if .Verified then "verified" else "not verified" end)) in \($g.file | @json) line \($g.line), commit \($g.commit)"' "$out"
    echo "Revoke the secret first; removing the commit is not enough."
    exit 1
    ;;
  *)
    jq -r 'select(.level == "error") | .msg' "$out.log" 2> /dev/null || true
    echo "::error::TruffleHog failed with exit code $status."
    exit "$status"
    ;;
esac
