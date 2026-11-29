# rsigma-action

GitHub Action for Detection-as-Code (DaC) powered by [RSigma](https://github.com/timescale/rsigma): lint, format check, validate, fields-drift, backtest, and ATT&CK coverage in one CI gate.

This composite action turns a Sigma rule repository into a pull-request gate. It installs a verified rsigma release, runs the detection-as-code checks, annotates findings on the diff, keeps a single sticky summary comment up to date, and uploads the backtest and ATT&CK Navigator reports as artifacts.

## Quick start

```yaml
name: Detection-as-Code
on:
  pull_request:
permissions:
  contents: read
  pull-requests: write # the sticky summary comment
jobs:
  rsigma:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0 # required for the merge-base fields-drift diff
      - uses: timescale/rsigma-action@v1
        with:
          rules: rules/
```

The minimal run lints, validates, and diffs rule fields. Set `fmt: "true"` to require the canonical rule layout, `corpus` to add backtesting, and `coverage: "true"` to add ATT&CK coverage.

## Full example

```yaml
- uses: timescale/rsigma-action@v1
  with:
    version: v0.27.0 # pin a release; the default `latest` resolves once then caches
    rules: rules/
    pipelines: |
      ecs_windows
    lint-fail-level: warning
    fmt: "true"
    sources: |
      sources/threat-intel.yml
    corpus: tests/corpus
    expectations: tests/expectations.yml
    unexpected: fail
    coverage: "true"
    coverage-atomics: "true" # `true` uses the upstream Atomic Red Team index
    coverage-baseline: "true" # `true` uses the SigmaHQ baseline heatmap
    coverage-targets: tests/targets.txt
    fail-on-gaps: "true"
```

## What it runs

The action wraps shipped rsigma subcommands. Each step is independent and gated by an input toggle; a non-zero rsigma exit is recorded and surfaced by a final gate step, so the comment and artifacts always publish before the run fails.

1. Lint: `rsigma rule lint <rules> --fail-level <level> --output-format json`. Findings become PR annotations generated from the stable JSON envelope (not text-scraping problem matchers), so each annotation carries the lint rule name as its title.
2. Format check: `rsigma rule fmt --check <rules>`. Runs only when `fmt` is `true`. Each file that is not in rsigma's canonical layout gets a warning annotation and fails the gate with exit `1`; run `rsigma rule fmt --write <rules>` locally to fix them. The formatter keeps comments and refuses any rewrite that would change what a rule means. With an rsigma older than `v0.27.0`, which has no `rule fmt`, the step prints a notice and skips. The canonical layout uses LF line endings, so on a Windows runner, where git checks files out with CRLF by default, add `*.yml text eol=lf` to the repository's `.gitattributes` or every rule is reported.
3. Validate: `rsigma rule validate <rules> --resolve-sources [--source ...] [-p ...]`. Proves rules parse, compile, and that dynamic source references resolve.
4. Fields drift: `rule fields` has no native diff, so the action runs it on HEAD and on the PR merge-base (in a temporary git worktree) and diffs the field-name sets. Non-blocking; it surfaces coverage drift in the comment. Runs on pull requests only.
5. Backtest: `rsigma rule backtest --rules <rules> --corpus <corpus> [--expectations ...] [--unexpected ...] [-p ...] --junit backtest.xml --report backtest.json`. Runs only when `corpus` is set. The JUnit XML and JSON report upload as artifacts.
6. Coverage: `rsigma rule coverage --rules <rules> --navigator layer.json [--targets ...] [--baseline ...] [--atomics ...] [--fail-on-gaps]`. The Navigator layer (format 4.5) uploads as an artifact, ready to load into the [ATT&CK Navigator](https://mitre-attack.github.io/attack-navigator/).

Exit codes follow the rsigma house scheme: `1` is findings (fails the gate), `2` is a rule error, and `3` is a config error. A `2`/`3` gets a distinct fail-fast annotation, so a broken expectations or rule file is never reported as a rule regression.

## Inputs

| Input | Default | Description |
|---|---|---|
| `version` | `latest` | rsigma release tag to install (e.g. `v0.28.0`), or `latest`. `latest` resolves the newest release once, and the resolved tag selects the download, the cache key, and the attestation signer. Pinning a tag is recommended. |
| `rules` | `rules/` | Rule file or directory, passed to every step. |
| `pipelines` | unset | Pipeline names or paths (one per line), forwarded as repeated `-p`. |
| `working-directory` | `.` | Repo-relative root for all paths. |
| `lint` | `true` | Run the lint step. |
| `fmt` | `false` | Run the format check step (`rsigma rule fmt --check`, rsigma `v0.27.0` or later). Off by default so existing workflows see no new failures. |
| `validate` | `true` | Run the validate step. |
| `fields-diff` | `true` | Run the merge-base fields-drift diff (pull requests only). |
| `lint-fail-level` | `warning` | Forwarded to `rule lint --fail-level` (`error`/`warning`/`info`). The rsigma default is `error`; this action is deliberately stricter. |
| `sources` | unset | Dynamic-source files or directories (one per line) for `--resolve-sources --source`. |
| `corpus` | unset | Backtest corpus file or directory (one per line). The backtest step runs only when set. |
| `expectations` | unset | Expectations YAML, forwarded to `rule backtest --expectations`. |
| `unexpected` | `warn` | Forwarded to `rule backtest --unexpected` (`fail`/`warn`/`ignore`). |
| `coverage` | `false` | Run the ATT&CK coverage step. |
| `coverage-targets` | unset | Target technique list, forwarded to `rule coverage --targets`. |
| `coverage-baseline` | unset | Baseline Navigator layer. `true` selects the upstream SigmaHQ default; otherwise a path or URL. |
| `coverage-atomics` | unset | Atomic Red Team index. `true` selects the upstream default; otherwise a path, URL, or `atomics/` directory. |
| `fail-on-gaps` | `false` | Forwarded to `rule coverage --fail-on-gaps`. |
| `annotations` | `true` | Emit workflow-command annotations on the PR diff. |
| `pr-comment` | `true` | Maintain the sticky summary comment on pull requests. |
| `github-token` | `${{ github.token }}` | Token used to download the release, verify its attestation, and upsert the comment. |

## Outputs

| Output | Description |
|---|---|
| `rsigma-version` | The resolved rsigma version that ran. |
| `lint-errors` | Lint error count from the JSON envelope summary. |
| `lint-warnings` | Lint warning count from the JSON envelope summary. |
| `fmt-unformatted` | Number of rule files that are not in canonical format, from the format check step. |
| `backtest-passed` | `true` when the backtest ran and all expectations passed, `false` otherwise. |
| `junit-path` | Path to the backtest JUnit XML report, if produced. |
| `report-path` | Path to the backtest JSON report, if produced. |
| `navigator-path` | Path to the coverage ATT&CK Navigator layer, if produced. |
| `fields-added` | Number of rule fields added relative to the merge-base. |
| `fields-removed` | Number of rule fields removed relative to the merge-base. |

## Permissions

The action needs `contents: read` to check out the rules and download the public rsigma release. The sticky PR comment additionally needs `pull-requests: write`. If you do not want the comment, set `pr-comment: "false"` and `contents: read` is enough.

```yaml
permissions:
  contents: read
  pull-requests: write
```

## Binary verification

The install step downloads the `rsigma-<target>` archive and the `SHA256SUMS` manifest from the [timescale/rsigma releases](https://github.com/timescale/rsigma/releases) and verifies them before anything is extracted or executed, with `vX.Y.Z` set to the resolved release tag:

```bash
gh attestation verify SHA256SUMS \
  --repo timescale/rsigma \
  --cert-identity 'https://github.com/timescale/rsigma/.github/workflows/release-binaries.yml@refs/tags/vX.Y.Z' \
  --deny-self-hosted-runners
gh attestation verify rsigma-<target>.tar.gz \
  --repo timescale/rsigma \
  --cert-identity 'https://github.com/timescale/rsigma/.github/workflows/release-binaries.yml@refs/tags/vX.Y.Z' \
  --deny-self-hosted-runners
```

A pass proves that each file is covered by build provenance that Sigstore signed for the `release-binaries.yml` workflow of `timescale/rsigma`, running on a GitHub-hosted runner for that exact release tag. Files from another repository, another workflow, another release, a branch, or a self-hosted runner fail. The archive's digest must then match its entry in the verified `SHA256SUMS`. Any failure stops the action, and there is no insecure fallback.

The `version` input accepts only `latest` or a `vX.Y.Z` tag, the only tags rsigma releases from. `latest` is resolved to its tag first, and that tag selects the download, the cache key, and the signer identity, so a run never verifies against a different release than the one it installs.

The cache holds the downloaded release files per version and target, not the unpacked binary, so a cache hit skips only the download: the files are verified again on every run. A cache entry that fails verification fails the step instead of being replaced by a fresh download; delete the entry from the repository's Actions caches to recover.

## Requirements

- The fields-drift diff needs git history for the merge-base, so check out with `fetch-depth: 0`.
- The action supports the six rsigma release targets: Linux, macOS, and Windows on amd64 and arm64.
- Minimum rsigma version: `v0.17.0` (the release where `rule backtest` and `rule coverage` shipped). Versions from `v0.14.0`, the first release with an attested `SHA256SUMS`, install and work for lint, validate, and fields-drift only. The format check needs `v0.27.0`, the release where `rule fmt` shipped.
- The runner's GitHub CLI must support `gh attestation verify --cert-identity` and `--deny-self-hosted-runners`. GitHub-hosted runners do; on a self-hosted runner with an older `gh`, the install step fails.

## Pinning

For hardened consumers, pin the action by full commit SHA:

```yaml
- uses: timescale/rsigma-action@<full-sha> # v1.2.0
```

The floating `v1` major tag is moved to each `v1.x.y` release. The `version` input that selects the rsigma engine is independent of the action version, and pinning a concrete `version` (rather than `latest`) keeps runs reproducible.

## Development

- `bash tests/run-golden.sh` runs the golden tests for the annotation and comment renderers (pure functions over captured rsigma output, no rsigma binary needed). Regenerate with `bash tests/update-golden.sh` after an intentional formatting change.
- `shellcheck -x scripts/*.sh tests/*.sh` must pass.
- `.github/workflows/e2e.yml` runs the action against `fixtures/` on the ubuntu/macos/windows matrix, and runs `tests/assert-install-verification.sh`, which checks that the install step accepts a genuine release and refuses another release's files.
- `zizmor --pedantic` must pass on the workflows and `action.yml`.

## License

MIT. See [LICENSE](LICENSE).
