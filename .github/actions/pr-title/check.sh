#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "::error title=PR title::$1 Example: fix(nav): keep focus in the open menu"
  exit 1
}

pattern='^([a-z]+)(\([^()]+\))?!?: ([^ ].*)$'
[[ "$TITLE" =~ $pattern ]] || fail "Use \"type(scope): subject\"."
type="${BASH_REMATCH[1]}"
subject="${BASH_REMATCH[3]}"

[[ " $TYPES " == *" $type "* ]] || fail "Unknown type \"$type\". Use one of: $TYPES."
[[ "$subject" =~ ^[[:upper:]] ]] && fail "Start the subject with a lowercase letter."
[[ "$subject" == *. ]] && fail "Drop the period at the end."
# Only a warning: Renovate writes longer titles, and they must not block its automerge.
[ "${#TITLE}" -le 72 ] || echo "::warning title=PR title::Longer than 72 characters (${#TITLE})."
echo "The title is valid."
