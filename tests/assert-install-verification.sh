#!/usr/bin/env bash
# Assert that scripts/install.sh installs a genuine release and refuses release
# files signed for another tag, as a poisoned cache entry would supply. Needs
# GH_TOKEN, RUNNER_OS, and RUNNER_ARCH. Consumed by .github/workflows/e2e.yml.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${ROOT}/scripts/lib.sh"

GOOD="v0.28.0"
OTHER="v0.27.0"

export RSIGMA_REPO="timescale/rsigma"
RSIGMA_TARGET="$(rsigma_target)"
export RSIGMA_TARGET
ext="tar.gz"
bin="rsigma"
if [[ "${RUNNER_OS}" == "Windows" ]]; then
  ext="zip"
  bin="rsigma.exe"
fi

# On a runner, stage under RUNNER_TEMP as the action does, so Windows exercises
# its `D:\a\_temp` style paths.
if [[ -n "${RUNNER_TEMP:-}" ]]; then
  scratch="${RUNNER_TEMP}/rsigma-install-test"
  rm -rf "${scratch}"
  mkdir -p "${scratch}"
else
  scratch="$(mktemp -d)"
fi
trap 'rm -rf "${scratch}"' EXIT

fail=0

# run_install <name> <version> <download dir>: runs install.sh in a fresh
# layout and prints its exit code.
run_install() {
  local name="$1" version="$2" dl="$3" rc=0
  export RSIGMA_VERSION="${version}"
  export RSIGMA_DOWNLOAD_DIR="${dl}"
  export RSIGMA_BIN_DIR="${scratch}/${name}/bin"
  export GITHUB_PATH="${scratch}/${name}/path"
  mkdir -p "${scratch}/${name}"
  : >"${GITHUB_PATH}"
  bash "${ROOT}/scripts/install.sh" >"${scratch}/${name}/log" 2>&1 || rc=$?
  echo "${rc}"
}

# A genuine download installs.
rc="$(run_install good "${GOOD}" "${scratch}/good/download")"
if [[ "${rc}" == "0" && -x "${scratch}/good/bin/${bin}" && -s "${scratch}/good/path" ]]; then
  echo "ok: ${GOOD} verified and installed"
else
  echo "FAIL: ${GOOD} did not install (exit ${rc})"
  cat "${scratch}/good/log"
  fail=1
fi

# Release files from another tag, served as a cached download for GOOD, are
# refused before anything is extracted or added to PATH.
poisoned="${scratch}/poisoned/download"
mkdir -p "${poisoned}"
gh release download "${OTHER}" --repo "${RSIGMA_REPO}" --dir "${poisoned}" \
  --pattern "rsigma-${RSIGMA_TARGET}.${ext}" --pattern SHA256SUMS
rc="$(run_install poisoned "${GOOD}" "${poisoned}")"
if [[ "${rc}" != "0" && ! -e "${scratch}/poisoned/bin/${bin}" && ! -s "${scratch}/poisoned/path" ]] &&
  grep -q "no valid attestation" "${scratch}/poisoned/log"; then
  echo "ok: ${OTHER} files refused when installing ${GOOD} (exit ${rc})"
else
  echo "FAIL: ${OTHER} files were not refused when installing ${GOOD} (exit ${rc})"
  cat "${scratch}/poisoned/log"
  fail=1
fi

# A version that is not a release tag is refused before any download.
rc="$(run_install branch "main" "${scratch}/branch/download")"
if [[ "${rc}" != "0" && ! -e "${scratch}/branch/download" ]]; then
  echo "ok: non-tag version refused (exit ${rc})"
else
  echo "FAIL: non-tag version was not refused (exit ${rc})"
  cat "${scratch}/branch/log"
  fail=1
fi

exit "${fail}"
