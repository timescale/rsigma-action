# Changelog

All notable changes to this action are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). The action versions independently of the rsigma engine; each release declares its minimum supported rsigma version.

## [1.2.0] - 2026-11-30

### Changed

- The action's pinned `actions/cache` moves to v6.1.0 and `actions/upload-artifact` to v7.0.2. ([#7](https://github.com/timescale/rsigma-action/pull/7))

### Security

- The install step verified the archive's attestation with `gh attestation verify --repo timescale/rsigma` only, which accepts provenance from any workflow of the repository, any ref, and self-hosted runners. It now pins the signer to `https://github.com/timescale/rsigma/.github/workflows/release-binaries.yml@refs/tags/<version>`, the release workflow at the exact tag being installed, and passes `--deny-self-hosted-runners`. `SHA256SUMS` is verified the same way before the archive's checksum is checked against it. ([#6](https://github.com/timescale/rsigma-action/pull/6))
- A cache hit restored the unpacked binary and ran it without verification. The cache now holds the downloaded release files, which are verified on every run before anything is extracted, and a cached download that fails verification fails the step. The cache key changes, so the first run after upgrading downloads again. ([#6](https://github.com/timescale/rsigma-action/pull/6))
- The `version` input accepts only `latest` or a `vX.Y.Z` tag, and `latest` is resolved to its tag before the download, the cache key, and the signer identity are derived from it. ([#6](https://github.com/timescale/rsigma-action/pull/6))
- The release workflow's major-tag update requires the whole tag to be `vX.Y.Z`, not only its prefix. ([#6](https://github.com/timescale/rsigma-action/pull/6))
- Dependabot keeps the SHA-pinned actions in the workflows and `action.yml` current. ([#6](https://github.com/timescale/rsigma-action/pull/6))
- Minimum supported rsigma version: `v0.17.0`. The format check needs `v0.27.0`.

## [1.1.0] - 2026-11-12

### Added

- A format check step, enabled with `fmt: "true"`, that runs `rsigma rule fmt --check` on the rules. Each file that is not in canonical format gets a warning annotation, the sticky PR comment lists the files, the new `fmt-unformatted` output reports the count, and the gate fails with exit `1`. The step needs rsigma `v0.27.0` or later and skips with a notice on older versions. It is off by default. ([#4](https://github.com/timescale/rsigma-action/pull/4))
- Minimum supported rsigma version: `v0.17.0`. The format check needs `v0.27.0`.

## [1.0.0] - 2026-06-26

### Added

- Initial composite action `timescale/rsigma-action`: a one-step Detection-as-Code CI gate wrapping `rsigma rule lint`, `rule validate --resolve-sources`, a merge-base fields-drift diff, `rule backtest`, and `rule coverage`.
- Verified binary acquisition: downloads the `rsigma-<target>` release archive, checks it against `SHA256SUMS`, and verifies the SLSA build-provenance attestation with `gh attestation verify`, with per-version-and-target caching. No insecure fallback.
- PR annotations generated from the stable `rule lint --output-format json` envelope via workflow commands, carrying the lint rule name as the annotation title.
- A sticky PR summary comment (marker-based upsert) covering lint, validate, fields drift, the backtest expectations table, and ATT&CK coverage gaps, with links to the uploaded reports.
- JUnit XML and JSON backtest reports plus the ATT&CK Navigator layer uploaded as artifacts; action outputs for the resolved version, lint counts, backtest result, report paths, and fields-drift counts.
- Cross-platform support for the six rsigma release targets (Linux, macOS, Windows on amd64 and arm64).
- Golden tests for the annotation and comment renderers, a fixture rule set with corpus, expectations, and targets, and an ubuntu/macos/windows e2e workflow.
- Minimum supported rsigma version: `v0.17.0`.
