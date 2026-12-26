#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT

# Keep tests independent of the user's Git configuration and Gitleaks binary.
export HOME="$TEST_DIR/home"
export PATH="$HOME/.local/bin:$PATH"
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
mkdir -p "$HOME"

# Use the checked-out files, including changes in a pull request.
# Encode the path to support spaces and other special characters in file URLs.
GITLEAKS_HOOK_BASE_URL="$(python3 -c 'import pathlib, sys; print(pathlib.Path(sys.argv[1]).as_uri())' "$PROJECT_ROOT")"
export GITLEAKS_HOOK_BASE_URL

init_repo() {
    mkdir -p "$1"
    cd "$1"
    git init -q --template=""
    git config --local user.name "Smoke Test"
    git config --local user.email "test@example.invalid"
    git config --local commit.gpgsign false
}

install_hook() {
    bash "$PROJECT_ROOT/install.sh"
}

uninstall_hook() {
    bash "$PROJECT_ROOT/uninstall.sh"
}

write_fake_secret() {
    printf 'TELEGRAM_BOT_TOKEN=123456789:%s\n' \
        "$(printf 'A%.0s' {1..35})" > leak.txt
    git add leak.txt
}



assert_secret_blocked() {
    local fake_secret

    fake_secret="123456789:$(printf 'A%.0s' {1..35})"

    if git commit -m "test: synthetic secret" > "$TEST_DIR/commit.log" 2>&1; then
        echo "[FAIL] Secret was not blocked" >&2
        return 1
    fi

    # Strip ANSI escape sequences before checking log output.
    LC_ALL=C sed -E $'s/\033\\[[0-?]*[ -/]*[@-~]//g' \
        "$TEST_DIR/commit.log" > "$TEST_DIR/commit.clean.log"

    # The original secret must never appear in the scan output.
    if grep -Fq "$fake_secret" "$TEST_DIR/commit.clean.log"; then
        echo "[FAIL] Unredacted secret found in output" >&2
        return 1
    fi

    cat "$TEST_DIR/commit.clean.log"

    if ! grep -q 'SECRETS DETECTED' "$TEST_DIR/commit.clean.log"; then
        echo "[FAIL] Secret detection message not found" >&2
        return 1
    fi

    if ! grep -Eq 'RuleID:[[:space:]]+telegram-bot-token([[:space:]]|$)' \
        "$TEST_DIR/commit.clean.log"; then
        echo "[FAIL] Custom Telegram rule not triggered" >&2
        return 1
    fi

    if ! grep -Eq '^Secret:[[:space:]]+(\*{3})?REDACTED(\*{3})?[[:space:]]*$' \
        "$TEST_DIR/commit.clean.log"; then
        echo "[FAIL] Secret redaction not found" >&2
        return 1
    fi
}


init_repo "$TEST_DIR/repo"

echo '=== TEST 1: Installation (default hooks path) ==='
install_hook
test -x "$HOME/.local/bin/gitleaks"
test -x .git/hooks/pre-commit
test -f .gitleaks.toml
test "$(git config --local --get gitleaks.enabled)" = true
"$HOME/.local/bin/gitleaks" version
echo '[PASS] Installation'

echo '=== TEST 2: Secret detection ==='
write_fake_secret
assert_secret_blocked
if git rev-parse --verify HEAD >/dev/null 2>&1; then
    echo '[FAIL] Unexpected commit created' >&2
    exit 1
fi
git rm --cached -f leak.txt
rm -f leak.txt
echo '[PASS] Secret blocked and redacted'

echo '=== TEST 3: Clean commit ==='
printf 'hello\n' > ok.txt
git add ok.txt
git commit -m 'test: clean commit'
echo '[PASS] Clean commit'

echo '=== TEST 4: Disable and re-enable protection ==='
git config --local gitleaks.enabled false
write_fake_secret
git commit -m 'test: protection disabled'
git config --local gitleaks.enabled true
# Remove the synthetic secret from the index and worktree using a clean commit.
git rm leak.txt
git commit -m 'test: remove synthetic secret'
write_fake_secret
assert_secret_blocked
git rm --cached -f leak.txt
rm -f leak.txt
echo '[PASS] Protection switch'

echo '=== TEST 5: Idempotency and custom config preservation ==='
printf '\n# local customization\n' >> .gitleaks.toml
cp .gitleaks.toml "$TEST_DIR/config.before"
cp .git/hooks/pre-commit "$TEST_DIR/hook.before"
install_hook
cmp .gitleaks.toml "$TEST_DIR/config.before"
cmp .git/hooks/pre-commit "$TEST_DIR/hook.before"
test -z "$(find .git/hooks -name 'pre-commit.backup.*' -print)"
echo '[PASS] Idempotency'

echo '=== TEST 6: Uninstallation ==='
uninstall_hook
test ! -e .git/hooks/pre-commit
cmp .gitleaks.toml "$TEST_DIR/config.before"
test -x "$HOME/.local/bin/gitleaks"
if git config --local --get gitleaks.enabled >/dev/null; then
    echo '[FAIL] Protection setting still exists' >&2
    exit 1
fi
echo '[PASS] Uninstallation'

echo '=== TEST 7: Custom hooks path and previous hook restoration ==='
init_repo "$TEST_DIR/custom-repo"
git config --local core.hooksPath .custom-hooks
mkdir -p .custom-hooks
printf '#!/usr/bin/env bash\nprintf "previous hook executed\\n" > previous-hook-ran\n' > .custom-hooks/pre-commit
chmod +x .custom-hooks/pre-commit
cp .custom-hooks/pre-commit "$TEST_DIR/previous-hook"
install_hook
test -x .custom-hooks/pre-commit
grep -q 'Gitleaks Pre-Commit Hook' .custom-hooks/pre-commit
test "$(find .custom-hooks -name 'pre-commit.backup.*' -print | wc -l | tr -d '[:space:]')" = 1
uninstall_hook
cmp .custom-hooks/pre-commit "$TEST_DIR/previous-hook"
test -x .custom-hooks/pre-commit
test -z "$(find .custom-hooks -name 'pre-commit.backup.*' -print)"
test "$(git config --local --get core.hooksPath)" = .custom-hooks
printf 'hello\n' > ok.txt
git add ok.txt
git commit -m 'test: previous hook restored'
test -f previous-hook-ran
# A second uninstall must leave a foreign hook untouched.
uninstall_hook
cmp .custom-hooks/pre-commit "$TEST_DIR/previous-hook"
echo '[PASS] Custom hooks path and restoration'

echo '========================================'
echo ' ALL SMOKE TESTS PASSED'
echo '========================================'
