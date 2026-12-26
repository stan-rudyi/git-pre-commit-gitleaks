#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Detect operating system and architecture
source "$SCRIPT_DIR/detect-platform.sh" >/dev/null

REPO="gitleaks/gitleaks"
INSTALL_DIR="${HOME}/.local/bin"

echo "========================================"
echo " GITLEAKS INSTALLER"
echo "========================================"

# Check dependencies
for cmd in curl tar awk; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "[ERROR] Required command not found: $cmd" >&2
        exit 1
    fi
done


# Resolve Gitleaks version
if [[ -n "${GITLEAKS_VERSION:-}" ]]; then
    VERSION="${GITLEAKS_VERSION#v}"
    echo "[INFO] Using pinned Gitleaks version: ${VERSION}"
else
    echo "[INFO] Checking latest Gitleaks release..."

    if ! VERSION=$(curl -fsSL \
        "https://api.github.com/repos/${REPO}/releases/latest" |
        grep '"tag_name":' |
        sed -E 's/.*"tag_name": "v?([^"]+)".*/\1/'); then
        echo "[ERROR] Unable to retrieve latest Gitleaks release." >&2
        echo "[ERROR] Set GITLEAKS_VERSION to install a specific version." >&2
        exit 1
    fi

    echo "[INFO] Latest version: ${VERSION}"
fi

# Validate release version
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "[ERROR] Invalid Gitleaks version: ${VERSION}" >&2
    exit 1
fi


# Determine release asset
case "${OS}/${ARCH}" in
    darwin/arm64)
        ASSET="gitleaks_${VERSION}_darwin_arm64.tar.gz"
        ;;
    darwin/amd64)
        ASSET="gitleaks_${VERSION}_darwin_x64.tar.gz"
        ;;
    linux/arm64)
        ASSET="gitleaks_${VERSION}_linux_arm64.tar.gz"
        ;;
    linux/amd64)
        ASSET="gitleaks_${VERSION}_linux_x64.tar.gz"
        ;;
    windows/arm64)
        ASSET="gitleaks_${VERSION}_windows_arm64.zip"
        ;;
    windows/amd64)
        ASSET="gitleaks_${VERSION}_windows_x64.zip"
        ;;
    *)
        echo "[ERROR] Unsupported platform: ${OS}/${ARCH}"
        exit 1
        ;;
esac

BASE_URL="https://github.com/${REPO}/releases/download/v${VERSION}"

TMP_DIR=$(mktemp -d)

trap 'rm -rf "$TMP_DIR"' EXIT

echo "[INFO] Downloading ${ASSET}..."

curl -fL \
    "${BASE_URL}/${ASSET}" \
    -o "${TMP_DIR}/${ASSET}"

# Download official checksums
CHECKSUM_FILE="gitleaks_${VERSION}_checksums.txt"

echo "[INFO] Downloading checksum file..."

curl -fsSL \
    "${BASE_URL}/${CHECKSUM_FILE}" \
    -o "${TMP_DIR}/${CHECKSUM_FILE}"

# Verify SHA-256
EXPECTED_HASH=$(awk -v asset="$ASSET" '
    $2 == asset || $2 == "*" asset {
        print $1
    }
' "${TMP_DIR}/${CHECKSUM_FILE}")

if [[ ! "$EXPECTED_HASH" =~ ^[a-fA-F0-9]{64}$ ]]; then
    echo "[ERROR] Checksum not found for ${ASSET}"
    exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
    ACTUAL_HASH=$(sha256sum "${TMP_DIR}/${ASSET}" | awk '{print $1}')
elif command -v shasum >/dev/null 2>&1; then
    ACTUAL_HASH=$(shasum -a 256 "${TMP_DIR}/${ASSET}" | awk '{print $1}')
else
    echo "[ERROR] SHA-256 utility not found."
    exit 1
fi

EXPECTED_HASH=$(printf '%s' "$EXPECTED_HASH" | tr '[:upper:]' '[:lower:]')
ACTUAL_HASH=$(printf '%s' "$ACTUAL_HASH" | tr '[:upper:]' '[:lower:]')

if [[ "$EXPECTED_HASH" != "$ACTUAL_HASH" ]]; then
    echo "[ERROR] SHA-256 verification failed!"
    exit 1
fi

echo "[INFO] SHA-256 verification successful."

# Extract archive
mkdir -p "$TMP_DIR/extracted"

if [[ "$ASSET" == *.zip ]]; then
    if ! command -v unzip >/dev/null 2>&1; then
        echo "[ERROR] unzip is required."
        exit 1
    fi

    unzip -q "${TMP_DIR}/${ASSET}" -d "$TMP_DIR/extracted"
else
    tar -xzf "${TMP_DIR}/${ASSET}" -C "$TMP_DIR/extracted"
fi

# Install binary
mkdir -p "$INSTALL_DIR"

if [[ "$OS" == "windows" ]]; then
    BINARY="gitleaks.exe"
else
    BINARY="gitleaks"
fi

if [[ ! -f "${TMP_DIR}/extracted/${BINARY}" ]]; then
    echo "[ERROR] Gitleaks binary not found in archive."
    exit 1
fi

install -m 755 \
    "${TMP_DIR}/extracted/${BINARY}" \
    "${INSTALL_DIR}/${BINARY}"

echo
echo "[SUCCESS] Gitleaks installed successfully!"
echo

"${INSTALL_DIR}/${BINARY}" version

echo
echo "Installation path: ${INSTALL_DIR}/${BINARY}"
echo
echo "Make sure ${INSTALL_DIR} is included in PATH."