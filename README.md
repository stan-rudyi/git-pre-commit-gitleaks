# git-pre-commit-gitleaks

A tiny, reusable installer that adds a [Gitleaks](https://github.com/gitleaks/gitleaks)
pre-commit hook to any Git repository, so secrets never reach your history.

## Features

- One-command installation
- Automatic OS/architecture detection (Linux, macOS, Windows Git Bash; amd64, arm64)
- Gitleaks download with SHA-256 verification against the official checksums
- Gitleaks built-in rules plus a custom Telegram Bot token rule (`.gitleaks.toml`)
- Existing pre-commit hooks are backed up, never silently overwritten
- Per-repository on/off switch via `git config`
- Clean uninstall that restores the previous hook

## Requirements

`bash`, `git`, `curl`, `tar` (and `unzip` on Windows).

## Quick start

Run inside the target Git repository:

```bash
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/git-pre-commit-gitleaks/main/install.sh | bash
```

> Use `bash`, not `sh`: the scripts rely on Bash features.

The installer will:

1. Download the project scripts into a temporary directory.
2. Install Gitleaks to `~/.local/bin` (make sure it is in your `PATH`).
3. Install the hook into the repository's hooks directory
   (respects `core.hooksPath`); an existing hook is backed up as
   `pre-commit.backup.<timestamp>`.
4. Add `.gitleaks.toml` to the repository root if it does not exist.
5. Enable protection with `git config --local gitleaks.enabled true`.

## Usage

```bash
git config --local --get gitleaks.enabled   # check status
git config --local gitleaks.enabled false   # disable
git config --local gitleaks.enabled true    # enable
```

Every `git commit` runs `gitleaks git --pre-commit --staged`; the commit is
rejected if a secret is found.

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/git-pre-commit-gitleaks/main/uninstall.sh | bash
```

Removes the hook (restoring the latest backup, if any) and the
`gitleaks.enabled` setting. The Gitleaks binary and `.gitleaks.toml` are kept.

## Configuration

Edit `.gitleaks.toml` in your repository. It extends Gitleaks' default rules
(`useDefault = true`) and adds custom ones, for example:

```toml
[[rules]]
id = "telegram-bot-token"
description = "Telegram Bot API Token"
regex = '''\b[0-9]{8,10}:[A-Za-z0-9_-]{35}(?:\b|$)'''
```

## Testing

```bash
# Generate a fake token at runtime (8-10 digits, ":", 35 chars)
echo "TELEGRAM_BOT_TOKEN=123456789:$(printf 'A%.0s' {1..35})" > test-secret.txt
git add -f test-secret.txt
git commit -m "test"        # must be rejected
git rm --cached -f test-secret.txt && rm test-secret.txt
```

## License

[MIT](LICENSE)
