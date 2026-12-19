#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo " GITLEAKS PRE-COMMIT UNINSTALLER"
echo "========================================"

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "[ERROR] Not inside a Git repository." >&2
    exit 1
fi

GIT_HOOKS_DIR="$(git rev-parse --git-path hooks)"
case "$GIT_HOOKS_DIR" in
    /*) ;;
    *) GIT_HOOKS_DIR="$(pwd)/${GIT_HOOKS_DIR}" ;;
esac

HOOK_PATH="${GIT_HOOKS_DIR}/pre-commit"

if [[ -f "$HOOK_PATH" ]]; then
    if grep -q "Gitleaks Pre-Commit Hook" "$HOOK_PATH"; then
        rm "$HOOK_PATH"
        echo "[SUCCESS] Gitleaks hook removed."

        # Restore the most recent backup of a previous hook, if any
        LATEST_BACKUP="$(ls -1t "${HOOK_PATH}".backup.* 2>/dev/null | head -n 1 || true)"

        if [[ -n "$LATEST_BACKUP" ]]; then
            mv "$LATEST_BACKUP" "$HOOK_PATH"
            echo "[INFO] Previous hook restored from: $LATEST_BACKUP"
        fi
    else
        echo "[WARNING] Existing hook does not appear to belong to Gitleaks."
        echo "[WARNING] It was not removed."
    fi
else
    echo "[INFO] No pre-commit hook found."
fi

git config --local --unset gitleaks.enabled 2>/dev/null || true

echo "[SUCCESS] Gitleaks protection disabled."
echo
echo "Note: Gitleaks binary and .gitleaks.toml were preserved."
