#!/usr/bin/env bash
# Resolve the rsigma version and target triple, and lay out the work dirs.
# Runs before the cache step so the cache key pins a concrete version even when
# the consumer passed `latest`.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/lib.sh"

target="$(rsigma_target)"

version="${RSIGMA_VERSION_INPUT}"
if [[ "${version}" == "latest" ]]; then
  version="$(gh release view --repo "${RSIGMA_REPO}" --json tagName --jq .tagName)"
  if [[ -z "${version}" || "${version}" == "null" ]]; then
    echo "::error title=rsigma-action::could not resolve the latest rsigma release" >&2
    exit 1
  fi
fi

# rsigma releases only from vX.Y.Z tags, and the version becomes part of the
# attestation signer identity the install step verifies against.
if [[ ! "${version}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error title=rsigma-action::version must be latest or an rsigma release tag such as v0.28.0, not '${version//[$'\r\n']/ }'" >&2
  exit 1
fi

download_dir="${RUNNER_TEMP}/rsigma-action/download"
bin_dir="${RUNNER_TEMP}/rsigma-action/bin"
work="${RUNNER_TEMP}/rsigma-action/work"
artifacts="${work}/artifacts"
mkdir -p "${download_dir}" "${bin_dir}" "${artifacts}" "${work}/status"

{
  echo "version=${version}"
  echo "target=${target}"
} >>"${GITHUB_OUTPUT}"

{
  echo "RSIGMA_TARGET=${target}"
  echo "RSIGMA_DOWNLOAD_DIR=${download_dir}"
  echo "RSIGMA_BIN_DIR=${bin_dir}"
  echo "RSIGMA_WORK=${work}"
  echo "RSIGMA_ARTIFACTS=${artifacts}"
} >>"${GITHUB_ENV}"

echo "rsigma-action: resolved rsigma ${version} for ${target}"
