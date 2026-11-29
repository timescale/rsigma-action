#!/usr/bin/env bash
# Download, verify, and install the rsigma binary, then add it to PATH.
#
# The cache holds the downloaded release files, never the unpacked binary, so
# every run verifies them before anything is extracted or executed. There is no
# insecure fallback: each check below must pass, and a cached download that fails
# verification fails the step instead of being replaced.
#
# 1. SHA256SUMS carries a build-provenance attestation from the rsigma release
#    workflow at the tag being installed.
# 2. The archive carries the same attestation.
# 3. The archive's digest matches its SHA256SUMS entry.
set -euo pipefail

ext="tar.gz"
bin="rsigma"
if [[ "${RUNNER_OS}" == "Windows" ]]; then
  ext="zip"
  bin="rsigma.exe"
fi

if [[ ! "${RSIGMA_VERSION}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error title=rsigma-action::refusing to install rsigma '${RSIGMA_VERSION//[$'\r\n']/ }': not a vX.Y.Z release tag" >&2
  exit 1
fi

rm -rf "${RSIGMA_BIN_DIR}"

archive="rsigma-${RSIGMA_TARGET}.${ext}"
dl="${RSIGMA_DOWNLOAD_DIR}"
signer="https://github.com/${RSIGMA_REPO}/.github/workflows/release-binaries.yml@refs/tags/${RSIGMA_VERSION}"

if [[ -f "${dl}/${archive}" && -f "${dl}/SHA256SUMS" ]]; then
  echo "rsigma-action: verifying the cached ${archive} for ${RSIGMA_REPO}@${RSIGMA_VERSION}"
else
  rm -rf "${dl}"
  mkdir -p "${dl}"
  echo "rsigma-action: downloading ${archive} from ${RSIGMA_REPO}@${RSIGMA_VERSION}"
  gh release download "${RSIGMA_VERSION}" \
    --repo "${RSIGMA_REPO}" \
    --dir "${dl}" \
    --pattern "${archive}" \
    --pattern "SHA256SUMS"
fi

for f in SHA256SUMS "${archive}"; do
  if [[ ! -f "${dl}/${f}" ]]; then
    echo "::error title=rsigma-action::rsigma ${RSIGMA_VERSION} has no ${f} release asset (SHA256SUMS ships with v0.14.0 and later)" >&2
    exit 1
  fi
done

verify_attestation() {
  if ! gh attestation verify "$1" \
    --repo "${RSIGMA_REPO}" \
    --cert-identity "${signer}" \
    --deny-self-hosted-runners; then
    echo "::error title=rsigma-action::$(basename "$1") has no valid attestation from ${signer} on a GitHub-hosted runner" >&2
    exit 1
  fi
}

verify_attestation "${dl}/SHA256SUMS"
verify_attestation "${dl}/${archive}"
echo "rsigma-action: attestations verified for ${signer}"

# The manifest is generated with `shasum -a 256 ./*`, so entries are prefixed
# with `./`.
expected="$(awk -v f="./${archive}" '$2 == f {print $1}' "${dl}/SHA256SUMS" | head -n1)"
if [[ -z "${expected}" ]]; then
  expected="$(awk -v f="${archive}" '$2 == f {print $1}' "${dl}/SHA256SUMS" | head -n1)"
fi
if [[ -z "${expected}" ]]; then
  echo "::error title=rsigma-action::no checksum for ${archive} in SHA256SUMS" >&2
  exit 1
fi

# Hash from stdin: GNU sha256sum prefixes its output with `\` when the file
# name contains a backslash, as Windows RUNNER_TEMP paths do.
if command -v sha256sum >/dev/null 2>&1; then
  actual="$(sha256sum <"${dl}/${archive}" | awk '{print $1}')"
else
  actual="$(shasum -a 256 <"${dl}/${archive}" | awk '{print $1}')"
fi

if [[ "${expected}" != "${actual}" ]]; then
  echo "::error title=rsigma-action::checksum mismatch for ${archive} (expected ${expected}, got ${actual})" >&2
  exit 1
fi
echo "rsigma-action: checksum verified against the attested SHA256SUMS"

mkdir -p "${RSIGMA_BIN_DIR}"
if [[ "${ext}" == "zip" ]]; then
  unzip -o "${dl}/${archive}" -d "${RSIGMA_BIN_DIR}" >/dev/null
else
  tar -xzf "${dl}/${archive}" -C "${RSIGMA_BIN_DIR}"
fi
chmod +x "${RSIGMA_BIN_DIR}/${bin}" 2>/dev/null || true

# PATH is per-job and never cached, so export it on every run, and only once
# the binary is verified.
echo "${RSIGMA_BIN_DIR}" >>"${GITHUB_PATH}"

echo "rsigma-action: installed $("${RSIGMA_BIN_DIR}/${bin}" --version 2>/dev/null || echo "${bin}")"
