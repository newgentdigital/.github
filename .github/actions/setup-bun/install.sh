#!/usr/bin/env bash
# Runs the install command. With a token, git fetches newgentdigital repos over HTTPS with it.
# The rewrite lives in this process's environment, so later steps can't read the token from disk.
set -euo pipefail

if [ -n "${GIT_TOKEN:-}" ]; then
  n="${GIT_CONFIG_COUNT:-0}"
  for prefix in "ssh://git@github.com/" "git@github.com:" "https://github.com/"; do
    export "GIT_CONFIG_KEY_$n=url.https://x-access-token:${GIT_TOKEN}@github.com/newgentdigital/.insteadOf"
    export "GIT_CONFIG_VALUE_$n=${prefix}newgentdigital/"
    n=$((n + 1))
  done
  export GIT_CONFIG_COUNT="$n"
fi
unset GIT_TOKEN
exec bash -euo pipefail -c "$INSTALL"
