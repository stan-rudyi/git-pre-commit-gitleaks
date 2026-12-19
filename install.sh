#!/usr/bin/env bash

set -euo pipefail

# ==========================================
# Gitleaks Pre-Commit Installer
# ==========================================

REPOSITORY="stan-rudyi/git-pre-commit-gitleaks"
BRANCH="main"

# BASE_URL can be overridden (e.g. file:///path/to/project) for local testing
BASE_URL="${GITLEAKS_HOOK_BASE_URL:-https://raw.githubusercontent.com/${REPOSITORY}/${BRANCH}}"

echo "========================================"
echo " GITLEAKS PRE-COMMIT INSTALLER"
echo "========================================"

# Check dependencies
for cmd in git curl; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "[ERROR] Required command not found: $cmd" >&2
        exit 1
    fi
done

# Check Git repository
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "[ERROR] Current directory is not a Git repository." >&2
    exit 1
fi

REPO_ROOT="$(git rev-parse --show-toplevel)"
GIT_HOOKS_DIR="$(git rev-parse --git-path hooks)"

# Make the hooks path absolute (it may be relative to the current directory)
case "$GIT_HOOKS_DIR" in
    /*) ;;
    *) GIT_HOOKS_DIR="$(pwd)/${GIT_HOOKS_DIR}" ;;
esac

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "[INFO] Repository: $REPO_ROOT"
echo "[INFO] Hooks directory: $GIT_HOOKS_DIR"

# Download project files
download_file() {
    local remote_path="$1"
    local local_path="$2"

    echo "[INFO] Downloading ${remote_path}..."

    mkdir -p "$(dirname "$local_path")"

    curl -fsSL \
        "${BASE_URL}/${remote_path}" \
        -o "$local_path"
}

download_file \
    "scripts/detect-platform.sh" \
    "$TMP_DIR/scripts/detect-platform.sh"

download_file \
    "scripts/install-gitleaks.sh" \
    "$TMP_DIR/scripts/install-gitleaks.sh"

download_file \
    "hooks/pre-commit" \
    "$TMP_DIR/hooks/pre-commit"

download_file \
    ".gitleaks.toml" \
    "$TMP_DIR/.gitleaks.toml"

# Install Gitleaks
echo
echo "[INFO] Installing Gitleaks..."

bash "$TMP_DIR/scripts/install-gitleaks.sh"

# Install hook
mkdir -p "$GIT_HOOKS_DIR"

HOOK_PATH="${GIT_HOOKS_DIR}/pre-commit"

# Preserve an existing hook, unless it is already ours
if [[ -f "$HOOK_PATH" ]] && ! grep -q "Gitleaks Pre-Commit Hook" "$HOOK_PATH"; then
    BACKUP="${HOOK_PATH}.backup.$(date +%Y%m%d%H%M%S)"

    echo "[INFO] Existing pre-commit hook found."
    echo "[INFO] Creating backup: $BACKUP"
    echo "[WARNING] The previous hook will NOT run while Gitleaks hook is installed."

    cp "$HOOK_PATH" "$BACKUP"
fi

install -m 755 "$TMP_DIR/hooks/pre-commit" "$HOOK_PATH"

# Install configuration if it doesn't exist
CONFIG_PATH="${REPO_ROOT}/.gitleaks.toml"

if [[ ! -f "$CONFIG_PATH" ]]; then
    cp "$TMP_DIR/.gitleaks.toml" "$CONFIG_PATH"
    echo "[INFO] Gitleaks configuration installed."
else
    echo "[INFO] Existing Gitleaks configuration preserved."
fi

# Enable protection
git config --local gitleaks.enabled true

echo
echo "========================================"
echo " INSTALLATION COMPLETED"
echo "========================================"

echo "[SUCCESS] Gitleaks installed."
echo "[SUCCESS] Pre-commit hook installed."
echo "[SUCCESS] Gitleaks protection enabled."

echo
echo "Hook: $HOOK_PATH"
echo "Configuration: $CONFIG_PATH"
echo
echo "Check status:"
echo "  git config --local --get gitleaks.enabled"
echo
echo "Disable protection:"
echo "  git config --local gitleaks.enabled false"
echo
echo "Enable protection:"
echo "  git config --local gitleaks.enabled true"
echo
