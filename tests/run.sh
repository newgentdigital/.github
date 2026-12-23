#!/usr/bin/env bash
# Tests the scripts behind the composite actions. Needs bash, git and jq.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
actions="$root/.github/actions"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
failed=0

# check <name> <expected exit code> <text the output must have> <command...>
check() {
  local name="$1" code="$2" text="$3" out status=0
  shift 3
  out="$("$@" 2>&1)" || status=$?
  if [ "$status" = "$code" ] && [[ "$out" == *"$text"* ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name (exit $status, wanted $code and \"$text\")"
    echo "$out" | sed 's/^/     /'
    failed=1
  fi
}

in_dir() (cd "$1" && shift && "$@")

# pr-title
title() { TITLE="$1" TYPES="feat fix chore" "$actions/pr-title/check.sh"; }
check "title: plain" 0 valid title "fix: keep focus"
check "title: scope and break" 0 valid title "feat(api)!: drop v1"
check "title: long is a warning" 0 "::warning" title "chore(deps): update $(printf 'x%.0s' {1..80})"
check "title: no type" 1 "type(scope): subject" title "Keep focus"
check "title: unknown type" 1 "Unknown type" title "wip: keep focus"
check "title: uppercase" 1 lowercase title "fix: Keep focus"
check "title: period" 1 period title "fix: keep focus."
# shellcheck disable=SC2016 # The point is that nothing expands it.
check "title: code stays text" 0 valid title 'fix: a $(touch '"$tmp"'/pwned) `id`'
check "title: nothing ran" 1 "" test -e "$tmp/pwned"

# setup-bun: version
project="$tmp/project"
mkdir "$project"
version() { : > "$tmp/output"; GITHUB_OUTPUT="$tmp/output" VERSION="$1" in_dir "$project" "$actions/setup-bun/resolve-version.sh" && cat "$tmp/output"; }
check "bun: nothing pinned" 1 "No exact Bun version" version ""
echo "1.4.5" > "$project/.bun-version"
check "bun: .bun-version" 0 "version=1.4.5" version ""
echo '{"packageManager":"bun@1.5.0+sha256.abc"}' > "$project/package.json"
check "bun: packageManager wins" 0 "version=1.5.0" version ""
check "bun: input wins" 0 "version=1.3.0" version 1.3.0
check "bun: range is refused" 1 "No exact Bun version" version "^1.5.0"
echo '{"packageManager":"npm@11.0.0"}' > "$project/package.json"
check "bun: other package manager" 0 "version=1.4.5" version ""

# setup-bun: install
install_cmd() { GIT_TOKEN="$1" INSTALL="$2" "$actions/setup-bun/install.sh"; }
for url in ssh://git@github.com/newgentdigital/ui.git git@github.com:newgentdigital/ui.git https://github.com/newgentdigital/ui.git; do
  check "install: rewrites $url" 0 "https://x-access-token:t0ken@github.com/newgentdigital/ui.git" \
    install_cmd t0ken "git ls-remote --get-url $url"
done
check "install: other owners keep their URL" 0 "ssh://git@github.com/other/ui.git" \
  install_cmd t0ken "git ls-remote --get-url ssh://git@github.com/other/ui.git"
check "install: no token, no rewrite" 0 "ssh://git@github.com/newgentdigital/ui.git" \
  install_cmd "" "git ls-remote --get-url ssh://git@github.com/newgentdigital/ui.git"
check "install: fails with the command" 3 "" install_cmd "" "exit 3"

# install-tool, with a stubbed curl
stubs="$tmp/stubs"
mkdir -p "$stubs" "$tmp/archive/tool-1.2.3"
printf '#!/bin/sh\necho tool ran\n' > "$tmp/archive/tool-1.2.3/tool"
tar -czf "$tmp/tool.tar.gz" -C "$tmp/archive" tool-1.2.3/tool
sum="$(sha256sum "$tmp/tool.tar.gz" | cut -d' ' -f1)"
cat > "$stubs/curl" <<'STUB'
#!/usr/bin/env bash
echo "${*: -1}" > "$TMP_TEST/url"
while [ "$1" != -o ]; do shift; done
cp "$TMP_TEST/tool.tar.gz" "$2"
STUB
chmod +x "$stubs/curl"
tool() {
  PATH="$stubs:$PATH" TMP_TEST="$tmp" RUNNER_TEMP="$tmp" RUNNER_ARCH="$1" GITHUB_PATH="$tmp/path" SHA256="$2" \
    REPO=o/tool VERSION=v1.2.3 ASSET="tool_{version}.tar.gz" BINARY="tool-{version}/tool" \
    "$actions/install-tool/install.sh"
}
check "tool: installs" 0 "" tool X64 "$sum"
check "tool: runs" 0 "tool ran" "$tmp/bin/tool"
check "tool: url" 0 "https://github.com/o/tool/releases/download/v1.2.3/tool_1.2.3.tar.gz" cat "$tmp/url"
check "tool: wrong checksum" 1 "FAILED" tool X64 "$(printf "0%.0s" {1..64})"
check "tool: other architecture" 1 "x64 runners only" tool ARM64 "$sum"

# scan-secrets, with a stubbed trufflehog
cat > "$stubs/trufflehog" <<'STUB'
#!/usr/bin/env bash
echo "$*" > "$TMP_TEST/args"
[ "$STUB_EXIT" != 183 ] || echo '{"DetectorName":"AWS","Verified":true,"Raw":"hunter2","SourceMetadata":{"Data":{"Git":{"file":"a\n::warning::b","line":3,"commit":"abc"}}}}'
exit "$STUB_EXIT"
STUB
chmod +x "$stubs/trufflehog"
repo="$tmp/repo"
git init -q "$repo"
commit() { git -C "$repo" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -q --allow-empty -m "$1"; }
commit one
commit two
first="$(git -C "$repo" rev-parse HEAD~1)"
scan() { PATH="$stubs:$PATH" TMP_TEST="$tmp" STUB_EXIT="$1" BASE="$2" in_dir "$repo" "$actions/scan-secrets/scan.sh"; }
no_match() { ! grep -qe "$1" "$2"; }
check "secrets: clean" 0 "No secrets found" scan 0 "$first"
check "secrets: only new commits" 0 "" grep -qe "--since-commit $first" "$tmp/args"
check "secrets: found" 1 'AWS (verified) in "a\n::warning::b" line 3' scan 183 "$first"
hides() { [[ "$(scan 183 "$first")" != *hunter2* ]]; }
check "secrets: value stays out of the log" 0 "" hides
check "secrets: tool error" 2 "exit code 2" scan 2 "$first"
check "secrets: new branch" 0 "No secrets found" scan 0 0000000000000000000000000000000000000000
check "secrets: scans everything then" 0 "" no_match "--since-commit" "$tmp/args"
check "secrets: unknown base" 0 "No secrets found" scan 0 deadbeefdeadbeefdeadbeefdeadbeefdeadbeef
check "secrets: nothing new" 0 "No new commits" scan 0 "$(git -C "$repo" rev-parse HEAD)"

# pr-comment, with a stubbed gh
cat > "$stubs/gh" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == *--paginate* ]]; then printf '%s' "$STUB_IDS"; else echo "$*"; fi
STUB
chmod +x "$stubs/gh"
comment() { PATH="$stubs:$PATH" STUB_IDS="$1" GITHUB_REPOSITORY=o/r PR=7 KEY="$2" BODY=hello "$actions/pr-comment/comment.sh"; }
check "comment: first" 0 "-X POST repos/o/r/issues/7/comments" comment "" preview
check "comment: update" 0 "-X PATCH repos/o/r/issues/comments/11" comment $'11\n12' preview
check "comment: key of a subdirectory" 0 "<!-- newgent-ci:preview-apps/web -->" comment "" preview-apps/web
check "comment: bad key" 1 "Invalid comment key" comment "" 'a"b'

# build-preview, with a stubbed bunx that writes the build
cat > "$stubs/bunx" <<'STUB'
#!/usr/bin/env bash
mkdir -p .cloudflare/output/v1
echo "{\"buildContext\":{\"isPreview\":$STUB_PREVIEW}}" > .cloudflare/output/v1/config.json
STUB
chmod +x "$stubs/bunx"
site="$tmp/site"
mkdir "$site"
build() { PATH="$stubs:$PATH" STUB_PREVIEW="$1" in_dir "$site" "$actions/build-preview/build.sh"; }
check "build: no config" 1 "cloudflare.config.ts is missing" build true
touch "$site/cloudflare.config.ts"
check "build: preview" 0 "" build true
check "build: not a preview" 1 "didn't make a preview build" build false

# deploy-preview, with a stubbed cf
mkdir -p "$tmp/preview" "$tmp/cf/node_modules/.bin"
cat > "$tmp/cf/node_modules/.bin/cf" <<'STUB'
#!/usr/bin/env bash
echo "args: $*" >&2
echo "$STUB_RESULT"
STUB
chmod +x "$tmp/cf/node_modules/.bin/cf"
deploy() { : > "$tmp/output"; RUNNER_TEMP="$tmp" GITHUB_OUTPUT="$tmp/output" NAME=pr-7 STUB_RESULT="$1" "$actions/deploy-preview/deploy.sh" && cat "$tmp/output"; }
check "deploy: only the finished build" 0 "args: previews deploy --prebuilt --preview-name pr-7" deploy "{}"
check "deploy: url" 0 "url=https://pr-7-worker.example.workers.dev" deploy '{"preview_urls":["https://pr-7-worker.example.workers.dev"]}'
check "deploy: strange url" 1 "Unexpected preview URL" deploy '{"preview_urls":["https://x.dev)\n@everyone"]}'

# workflows: a caller can tell its calls apart, and no command makes the group too long
group() { sed -n "s/^  group: //p" "$root/.github/workflows/$1.yml"; }
for name in bun-ci browser-tests crawl coverage; do
  check "group: $name has the key" 0 "inputs.key" group "$name"
done
for name in security pr-title; do
  check "group: $name has every input" 0 "toJSON(inputs)" group "$name"
done

exit "$failed"
