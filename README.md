# Shared CI

Reusable GitHub Actions workflows and a Renovate preset for Bun sites and packages. Repositories under any owner can call them.

| Workflow | What it does | Permissions the caller grants |
| --- | --- | --- |
| [`bun-ci`](#bun-ci) | Format, lint, typecheck, test, build | `contents: read` |
| [`coverage`](#coverage) | Sends the coverage from `bun-ci` to DeepSource | `contents: read`, `id-token: write` |
| [`crawl`](#crawl) | Builds and serves a site, then checks every page | `contents: read` |
| [`browser-tests`](#browser-tests) | Playwright tests, optionally sharded | `contents: read` |
| [`preview`](#preview) | Cloudflare Worker Preview with a comment on the pull request | `contents: read`, `pull-requests: write` |
| [`security`](#security) | Secret scan, workflow lint, dependency audit | `contents: read` |
| [`pr-title`](#pr-title) | Requires a Conventional Commits title | none |
| [`maintenance`](#maintenance) | Closes stale issues and pull requests, deletes old runs | `actions: write`, `issues: write`, `pull-requests: write` |
| [`release-please`](#release-please) | Release pull request, tag and GitHub release | `contents: write`, `issues: write`, `pull-requests: write` |

## Using a workflow

Pin the commit of a release and name the release in a comment:

```yaml
uses: newgentdigital/.github/.github/workflows/bun-ci.yml@<sha> # v1.0.0
```

Get the commit with `gh api repos/newgentdigital/.github/commits/v1.0.0 --jq .sha`.

- **Why a commit and not a tag:** a tag can be moved, and these workflows receive your secrets. A commit can't change. The workflows use this repository's own actions through `$/`, which follows the same commit, so one pin covers everything.
- **How it stays current:** Renovate reads the comment and updates the commit and the version together. The [preset](#renovate) does this without the usual three-day wait. Without the comment, Renovate leaves the pin alone.
- **Versions:** a major version means a caller may have to change something, such as an input, a secret or a permission.

Also good to know:

- Grant the permissions in the table on the calling job. GitHub refuses to start the run if one is missing.
- The workflows set their own timeouts, and a new push cancels the pull request's older run.
- To call `bun-ci`, `coverage`, `crawl` or `browser-tests` more than once in a file, give each call its own short `key`. Without it, calls for the same directory cancel each other.
- Pin Bun in `package.json` with `"packageManager": "bun@1.5.0"`. A version range is refused. `.bun-version` and the `bun-version` input work too.
- Commands run in Bash. Set a check to `""` to skip it.
- Pull requests from forks get no secrets, so `preview` and `coverage` skip them, and an install that needs `git-token` fails.

### Private dependencies

If the project installs private `newgentdigital` packages from git, pass `git-token`: a fine-grained token with read-only access to the contents of those repositories. The workflows give it to the install step only and don't write it to disk. A malicious dependency could still take it from the runner's memory, so let it read those repositories and nothing else.

Write the dependency with a colon after `github.com`:

```json
"@newgentdigital/web-base": "git+ssh://git@github.com:newgentdigital/web-base.git#v0.1.0"
```

Renovate skips the form with a slash (`git@github.com/newgentdigital`), and Bun downloads `https` and `github:` URLs from the GitHub API, which this token isn't used for.

## Workflows

Inputs that several workflows share:

| Input | Default | |
| --- | --- | --- |
| `working-directory` | `.` | Directory of the Bun project |
| `bun-version` | | Exact version. Empty reads the project's pin. |
| `timeout-minutes` | 20 or 30 | Per job. Not in `security`. |
| `key` | | Tells apart several calls in one file. Not in `security` or `preview`. |

### bun-ci

A check that fails doesn't stop the others, so one run shows every problem.

| Input | Default | |
| --- | --- | --- |
| `install-command` | `bun install --frozen-lockfile` | |
| `prepare-command` | | Runs before the checks, for example to generate types |
| `format-command` | `bun run format:check` | |
| `lint-command` | `bun run lint` | |
| `typecheck-command` | `bun run typecheck` | |
| `test-command` | `bun test` | |
| `build-command` | `bun run build` | |
| `extra-command` | | Runs last, if everything passed |
| `coverage-file` | | lcov file to keep for `coverage`, for example `coverage/lcov.info` |

Secret: `git-token` (optional).

```yaml
name: ci

on:
  pull_request:
  push:
    branches: [main]

permissions: {}

jobs:
  ci:
    permissions:
      contents: read
    uses: newgentdigital/.github/.github/workflows/bun-ci.yml@<sha> # v1.0.0
    with:
      prepare-command: bunx astro sync
      test-command: bun test --coverage --coverage-reporter=lcov
      coverage-file: coverage/lcov.info
    secrets:
      git-token: ${{ secrets.UI_REPO_TOKEN }}

  coverage:
    needs: ci
    permissions:
      contents: read
      id-token: write
    uses: newgentdigital/.github/.github/workflows/coverage.yml@<sha> # v1.0.0

  security:
    permissions:
      contents: read
    uses: newgentdigital/.github/.github/workflows/security.yml@<sha> # v1.0.0
```

### coverage

Input: `key`, the same as in the `bun-ci` call it belongs to. No secrets. It signs in to DeepSource with OIDC, in its own job so that the project's code never runs next to that permission. Call it after `bun-ci` with `coverage-file` set, as above.

### crawl

Runs `web-base crawl` on the built site. The project needs `@newgentdigital/web-base`, `@playwright/test` and `axe-core`.

| Input | Default | |
| --- | --- | --- |
| `build-command` | `bun run build` | |
| `server-command` | `bun run preview --host 127.0.0.1 --port 4321` | |
| `url` | `http://localhost:4321` | |
| `config` | | Crawl config file |
| `setup` | | Module that prepares the browser context |

Secret: `git-token` (optional).

```yaml
name: crawl

on:
  pull_request:

permissions: {}

jobs:
  crawl:
    permissions:
      contents: read
    uses: newgentdigital/.github/.github/workflows/crawl.yml@<sha> # v1.0.0
    secrets:
      git-token: ${{ secrets.UI_REPO_TOKEN }}
```

### browser-tests

| Input | Default | |
| --- | --- | --- |
| `install-command` | `bun install --frozen-lockfile` | |
| `prepare-command` | | Runs before the tests, for example a build |
| `test-command` | `bun run test:e2e` | Has to pass `--shard` on to Playwright. Put a long command in a script: over about 300 characters, GitHub starts no jobs. |
| `browsers` | `chromium` | Space-separated for one job with all of them, or a JSON array for one job per browser |
| `shards` | `1` | Jobs to split the tests over, 1 to 6. Per browser, with a JSON array. |
| `results-path` | `test-results` | Kept for 7 days when the tests fail |

With a JSON array, each job runs the Playwright project named like its browser, so the config needs projects called `chromium`, `firefox` and so on. The example starts six jobs. Every failing job keeps its traces in an artifact of its own.

Secret: `git-token` (optional).

```yaml
name: browser-tests

on:
  pull_request:

permissions: {}

jobs:
  browser-tests:
    permissions:
      contents: read
    uses: newgentdigital/.github/.github/workflows/browser-tests.yml@<sha> # v1.0.0
    with:
      browsers: '["chromium", "firefox", "webkit"]'
      shards: 2
```

### preview

Builds the site and deploys it with `cf previews deploy`. The build has no Cloudflare credentials: they exist only in a second job, which runs nothing from the project. The project needs `cf` and a committed `cloudflare.config.ts`. Previews have their own variables and secrets, never production's. `WEB_BASE_ENV` is `preview` during the build.

Input: `prepare-command`, which runs before the build. Output: `url`.

Secrets: `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` (required), `git-token` (optional). Limit the API token to one account and to Workers. The build decides the Worker's name and bindings, so a malicious dependency can still deploy a preview that reads the account's data. Keep previews and production in separate accounts if that matters.

```yaml
name: preview

on:
  pull_request:

permissions: {}

jobs:
  preview:
    permissions:
      contents: read
      pull-requests: write
    uses: newgentdigital/.github/.github/workflows/preview.yml@<sha> # v1.0.0
    secrets:
      CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
      git-token: ${{ secrets.UI_REPO_TOKEN }}
```

### security

| Input | Default | |
| --- | --- | --- |
| `secrets` | `true` | TruffleHog on the new commits. On a schedule or a manual run, on the full history. |
| `workflows` | `true` | actionlint, and zizmor from medium severity |
| `audit` | `true` | `bun audit`. Turn it off in a repository without `bun.lock`. |
| `audit-level` | `high` | Lowest severity that fails |

The log names the file, line and commit of a secret, never its value. Explain an accepted zizmor finding on its line with `# zizmor: ignore[rule] reason`.

A caller is in the [`bun-ci`](#bun-ci) example.

### pr-title

Checks for `type(scope): subject`, with a lowercase subject and no final period. Input: `types`, by default `feat fix docs refactor perf test build ci chore revert`.

```yaml
name: pr-title

on:
  pull_request:
    types: [opened, edited, reopened, synchronize]

permissions: {}

jobs:
  title:
    uses: newgentdigital/.github/.github/workflows/pr-title.yml@<sha> # v1.0.0
```

### maintenance

| Input | Default | |
| --- | --- | --- |
| `days-before-stale` | `60` | |
| `days-before-close` | `14` | Counted from the stale mark |
| `exempt-labels` | `pinned,security,blocked,help wanted,good first issue,release,wip` | Drafts and anything in a milestone are exempt too |
| `retain-days` | `30` | Age at which workflow runs are deleted |
| `keep-minimum-runs` | `6` | Newest runs to keep per workflow |

```yaml
name: maintenance

on:
  schedule:
    - cron: "17 3 * * 1"
  workflow_dispatch:

permissions: {}

jobs:
  maintenance:
    permissions:
      actions: write
      issues: write
      pull-requests: write
    uses: newgentdigital/.github/.github/workflows/maintenance.yml@<sha> # v1.0.0
```

### release-please

Needs `release-please-config.json` and `.release-please-manifest.json`; the inputs `config-file` and `manifest-file` change the paths. Outputs: `release-created` and `tag-name`.

The repository has to allow GitHub Actions to create pull requests (Settings, Actions, General). A pull request made with the default token doesn't start other workflows, so its checks don't run by themselves. Close and reopen it to start them, or pass a token of your own as the secret `token`.

```yaml
name: release

on:
  push:
    branches: [main]

permissions: {}

jobs:
  release:
    permissions:
      contents: write
      issues: write
      pull-requests: write
    uses: newgentdigital/.github/.github/workflows/release-please.yml@<sha> # v1.0.0
```

## Renovate

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>newgentdigital/.github"]
}
```

Astro sites extend `github>newgentdigital/.github:astro` instead. It adds one rule: TypeScript stays below 7, which `astro check` doesn't support yet.

- Updates come on Monday mornings, grouped by tool, once a version is three days old. Security fixes don't wait.
- Patches of linters, formatters, type checkers and test tools merge themselves when the checks pass. Everything else waits for a review, above all what builds, deploys or runs install scripts.
- Updates of Newgent packages and of these workflows share one pull request.
- The images `mcr.microsoft.com/playwright` and `oven/bun` follow `@playwright/test` and `packageManager`, in the same pull request. Write them with a version and without a digest, such as `oven/bun:1.5.0`.

Set `baseBranchPatterns` in the repository if updates should go to another branch than the default one.

## Changing this repository

- `self-*.yml` are this repository's own workflows. `self-ci` lints everything, runs `tests/run.sh` and calls the shared workflows on `tests/fixture`.
- Scripts of more than a few lines live next to their action in `.github/actions` and have tests in `tests/run.sh`.
- Pass inputs to scripts through `env`. Never put `${{ }}` in a `run`.
- Pin actions to a commit with the version in a comment, and binaries to a SHA-256 through the `install-tool` action.
- Title a pull request `fix` or `feat` when callers should get the change, with `!` when they have to adapt. Other types make no release.

## License

[Mozilla Public License 2.0](LICENSE.md). Copyright 2025-2026 Newgent AB
(https://newgent.digital).

You may use, change and share this code, also commercially and as part of a
closed-source project. If you distribute it, you must keep the MPL-covered files,
including your changes to them, under the MPL, make their source available and
keep the license notices. You may not use our names or trademarks under this
license. It comes without warranty.

Versions published earlier under AGPL-3.0 stay available under that
license to anyone who received them.
