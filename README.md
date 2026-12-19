# git-pre-commit-gitleaks

A tiny, reusable installer that adds a [Gitleaks](https://github.com/gitleaks/gitleaks)
pre-commit hook to any Git repository, so secrets never reach your history.

One command installs a verified Gitleaks binary, a pre-commit hook and a
ready-to-use configuration. Protection can be switched on and off per
repository with a single `git config` setting.

## Features

- One-command installation and uninstallation
- Automatic OS/architecture detection (Linux, macOS, Windows Git Bash; amd64, arm64)
- Gitleaks download with SHA-256 verification against the official checksums
- Gitleaks built-in rules plus a custom Telegram Bot token rule (`.gitleaks.toml`)
- Existing pre-commit hooks are backed up, never silently overwritten
- Respects `core.hooksPath` and works in any repository layout
- Per-repository on/off switch via `git config`
- Safe to re-run: the existing config is preserved and no duplicate backups are created

## Requirements

- `bash` (3.2 or newer, so the macOS default works)
- `git`
- `curl`
- `tar` (and `unzip` on Windows)

## Quick start

Run inside the target Git repository:

```bash
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/git-pre-commit-gitleaks/main/install.sh | bash
```

> Use `bash`, not `sh`: the scripts rely on Bash features.

To pin a specific release instead of the moving `main` branch, replace `main`
in the URL with a tag, for example `v1.0.0`. The installer downloads the
remaining files from `main`, so for strict pinning clone the repository and run
`./install.sh` from a checked-out tag.

### What the installer does

1. Checks that `git` and `curl` exist and that you are inside a Git repository.
2. Downloads the project files into a temporary directory (removed on exit).
3. Installs Gitleaks into `~/.local/bin` after verifying its SHA-256 checksum.
4. Installs the hook into the repository's hooks directory. An existing hook is
   backed up as `pre-commit.backup.<timestamp>`.
5. Adds `.gitleaks.toml` to the repository root if it does not exist yet.
6. Enables protection with `git config --local gitleaks.enabled true`.

> `~/.local/bin` does not have to be in your `PATH` for the hook to work: it
> falls back to `~/.local/bin/gitleaks`. Add it to `PATH` only if you want to
> run `gitleaks` manually.

## Usage

After installation every `git commit` runs
`gitleaks git --pre-commit --staged` and is rejected if a secret is found.

```bash
git config --local --get gitleaks.enabled   # check status
git config --local gitleaks.enabled false   # disable
git config --local gitleaks.enabled true    # enable
```

If a commit is rejected, remove the secret from the staged files (and rotate it
if it was ever real). In an emergency you can skip the hook once with
`git commit --no-verify`, but this is not recommended.

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/git-pre-commit-gitleaks/main/uninstall.sh | bash
```

The uninstaller removes the Gitleaks hook, restores the most recent backup of
your previous hook (if any) and removes the `gitleaks.enabled` setting. A hook
that was not installed by this project is never deleted. The Gitleaks binary
and `.gitleaks.toml` are preserved.

## Configuration

Edit `.gitleaks.toml` in your repository. It extends the default Gitleaks rules
(`useDefault = true`) and adds custom ones:

```toml
[extend]
useDefault = true

[[rules]]
id = "telegram-bot-token"
description = "Telegram Bot API Token"
regex = '''\b[0-9]{8,10}:[A-Za-z0-9_-]{35}(?:\b|$)'''
tags = ["telegram", "token", "secret"]
```

An existing `.gitleaks.toml` is never overwritten by the installer.

## Testing

Run in a throwaway repository. The fake token is generated at runtime, so no
secret-like string is stored in this README.

```bash
mkdir /tmp/demo && cd /tmp/demo && git init
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/git-pre-commit-gitleaks/main/install.sh | bash

# 1. A secret must be blocked (exit code 1)
echo "TELEGRAM_BOT_TOKEN=123456789:$(printf 'A%.0s' {1..35})" > leak.txt
git add leak.txt
git commit -m "should fail"

# 2. Clean up the staged secret
git rm --cached -f leak.txt && rm -f leak.txt

# 3. A clean commit must pass
echo "hello" > ok.txt
git add ok.txt
git commit -m "clean commit"

# 4. Disabling protection must allow the commit
echo "TELEGRAM_BOT_TOKEN=123456789:$(printf 'A%.0s' {1..35})" > leak.txt
git add leak.txt
git config --local gitleaks.enabled false
git commit -m "bypass works"
git config --local gitleaks.enabled true
```

## Troubleshooting

| Problem | Solution |
|---|---|
| `Current directory is not a Git repository` | Run the installer from inside a Git repository. |
| Hook does not run | Check `git config --get core.hooksPath` and that the hook file is executable. |
| `Checksum not found` or download errors | Check your network; GitHub API rate limits may apply to unauthenticated requests. |
| Previous hook no longer runs | It was backed up as `pre-commit.backup.*`; call it manually or run the uninstaller to restore it. |

## Project structure

```text
.
├── install.sh               # installer (run via curl | bash)
├── uninstall.sh             # removes the hook, restores the old one
├── hooks/pre-commit         # the pre-commit hook
├── scripts/
│   ├── detect-platform.sh   # OS and architecture detection
│   └── install-gitleaks.sh  # verified Gitleaks installation
├── .gitleaks.toml           # default configuration
├── LICENSE
└── README.md
```

## License

[MIT](LICENSE)