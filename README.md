# gitleaks-pre-commit

[![CI](https://github.com/stan-rudyi/gitleaks-pre-commit/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/stan-rudyi/gitleaks-pre-commit/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A tiny, reusable installer that adds a [Gitleaks](https://github.com/gitleaks/gitleaks)
pre-commit hook to a Git repository to help prevent accidental commits of secrets.

One command installs Gitleaks (the latest stable release by default or a
specified version), a pre-commit hook and a ready-to-use configuration.
The release archive is checked against its published SHA-256 checksum.
Protection can be switched on and off per repository with a single `git config` setting.

## Features

- One-command installation and uninstallation
- Automatic OS/architecture detection (Linux, macOS, Windows Git Bash; amd64, arm64)
- Gitleaks download with SHA-256 verification against the official checksums
- Optional Gitleaks version pinning without a Releases API lookup
- Gitleaks built-in rules plus a custom Telegram Bot token rule (`.gitleaks.toml`)
- Existing pre-commit hooks are backed up, never silently overwritten
- Respects `core.hooksPath` (use a dedicated hooks directory for each repository)
- Per-repository on/off switch via `git config`
- Safe to re-run: the existing config is preserved and no duplicate backups are created for the installed hook
- Redacted scan output and automated Linux/macOS CI checks

## Requirements

- `bash` (3.2 or newer; older Bash versions are not explicitly tested by CI)
- `git`
- `curl`
- `tar` (and `unzip` on Windows)
- `sha256sum` or `shasum` for checksum verification
- Standard command-line utilities such as `awk`, `sed`, `grep` and `install`

Ubuntu 24.04 (x64) and `macos-latest` (arm64) are covered by the CI matrix.
Other detected platform combinations, including Windows Git Bash, are not
covered by this workflow and require matching upstream release assets.

## Quick start

Run inside the target Git repository:

```bash
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/gitleaks-pre-commit/main/install.sh | bash
```

> Use `bash`, not `sh`: the scripts rely on Bash features.

The command above uses the moving `main` branch. Review remote scripts before
executing them. Run the installer from the target repository root. Avoid shared
or global hooks directories (including hooks shared by Git worktrees), since
installing or uninstalling a hook there can affect other working trees or repositories.

### Version pinning

By default, the installer queries the GitHub Releases API for the latest release.
To select a stable Gitleaks version instead, set `GITLEAKS_VERSION`:

```bash
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/gitleaks-pre-commit/main/install.sh |
  GITLEAKS_VERSION=8.30.1 bash
```

Both `8.30.1` and `v8.30.1` are accepted. The version must use the numeric
`X.Y.Z` format; prerelease suffixes are not supported. This skips the Releases
API lookup, but still downloads the release archive and checksum from GitHub.

To pin the project scripts and configuration as well, use a full commit SHA
from a revision that supports `GITLEAKS_VERSION`:

```bash
REF="<full-commit-sha>"
BASE_URL="https://raw.githubusercontent.com/stan-rudyi/gitleaks-pre-commit/$REF"
curl -fsSL "$BASE_URL/install.sh" |
  GITLEAKS_HOOK_BASE_URL="$BASE_URL" GITLEAKS_VERSION=8.30.1 bash
```

Replace the placeholder with a real commit SHA. `GITLEAKS_HOOK_BASE_URL` keeps
all downloaded project files on the same revision, while `GITLEAKS_VERSION`
selects the upstream Gitleaks release. These are independent settings.

### What the installer does

1. Checks that `git` and `curl` exist and that you are inside a Git repository.
2. Downloads the project files into a temporary directory (removed on exit).
3. Downloads the selected Gitleaks release archive, verifies its SHA-256
   checksum and installs the binary into `~/.local/bin` (replacing an existing
   binary at that path, if present).
4. Installs the hook into the repository's hooks directory. An existing hook is
   backed up as `pre-commit.backup.<timestamp>` and does not run while the
   Gitleaks hook is installed.
5. Adds `.gitleaks.toml` to the repository root if it does not exist yet.
6. Enables protection with `git config --local gitleaks.enabled true`.

> The hook first looks for `gitleaks` on `PATH`. If not found, it tries
> `~/.local/bin/gitleaks`. On Windows Git Bash, add `~/.local/bin` to `PATH`
> to make the installed `gitleaks.exe` discoverable.
> Version pinning selects the installed binary, not the executable used by the
> hook if another Gitleaks version is earlier on `PATH`. Put `~/.local/bin`
> first on `PATH` when you want the hook to use the installed version.

## Usage

When the installed hook runs and protection is enabled, it scans staged changes
with `gitleaks git --pre-commit --staged`. A non-zero scanner exit status blocks
the commit. Missing Gitleaks or a missing configuration also blocks the
commit. Detected secrets are redacted in the output. A scanner error can also
produce the secret-detection error message, so inspect the scan output.

```bash
git config --local --get gitleaks.enabled   # check status
git config --local gitleaks.enabled false   # disable
git config --local gitleaks.enabled true    # enable
```

If a commit is rejected, remove the secret from the staged files (and rotate it
if it was ever real). In an emergency you can skip the hook once with
`git commit --no-verify`, but this is not recommended.

> A local Git hook is a shift-left safety net, not an enforcement boundary.
> It can be disabled or bypassed and does not scan existing Git history. Use
> independent CI or server-side secret scanning for centralized enforcement.
> This project's CI tests the tool; it is not a centralized secret-scanning gate.

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/stan-rudyi/gitleaks-pre-commit/main/uninstall.sh | bash
```

The uninstaller removes the Gitleaks hook, restores the most recent backup of
your previous hook (if any) and removes the `gitleaks.enabled` setting. It
identifies its own hook by a marker in the file and leaves hooks without that
marker untouched. The Gitleaks binary and `.gitleaks.toml` are preserved.
Run the uninstaller from the target repository root.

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

An existing `.gitleaks.toml` is never overwritten by the installer. A token may
match both the built-in Telegram rule and the custom rule, resulting in two
findings for the same secret.

## Testing

[GitHub Actions CI](https://github.com/stan-rudyi/gitleaks-pre-commit/actions/workflows/ci.yml)
runs on pushes to `main`, pull requests targeting `main`, and manual dispatch.

- Bash syntax checks (`bash -n`) and ShellCheck (warnings and errors)
- End-to-end smoke tests on Ubuntu 24.04 (x64) and `macos-latest` (arm64)
- Read-only repository permissions; no repository secrets required

The smoke tests exercise the checked-out project files, not the moving `main`
branch. They use temporary repositories, an isolated `HOME`, and synthetic test
data. CI sets `GITLEAKS_VERSION=8.30.1` to make the scanner version consistent
across runners and avoid the unauthenticated Releases API lookup. Downloads
and checksum verification still require internet access. The pinned CI suite
does not exercise automatic latest-release discovery.

### Run locally

Clone the repository and run from the project root. The test harness also
requires `python3`; ShellCheck is required only for linting.

```bash
git clone https://github.com/stan-rudyi/gitleaks-pre-commit.git
cd gitleaks-pre-commit
GITLEAKS_VERSION=8.30.1 bash tests/smoke.sh
```

Run `bash tests/smoke.sh` without the version setting to exercise the default
latest-release lookup, or choose another compatible stable release explicitly.

To run the same lint checks as CI:

```bash
(
  set -e
  for script in install.sh uninstall.sh hooks/pre-commit scripts/*.sh tests/*.sh; do
    bash -n "$script"
  done
  shellcheck -x -P SCRIPTDIR --severity=warning \
    install.sh uninstall.sh hooks/pre-commit scripts/*.sh tests/*.sh
)
```

The smoke suite checks installation, redacted secret detection, clean commits,
disabling and re-enabling protection, repeat installation and config preservation,
uninstallation, and restoration of a previous hook using a custom hooks path.
Temporary test files are removed when the script exits.

## Troubleshooting

| Problem | Solution |
|---|---|
| `Current directory is not a Git repository` | Run the installer from inside a Git repository. |
| Hook does not run | Check `git rev-parse --git-path hooks`, that the hook file is executable, and that protection is enabled. |
| HTTP 403 while checking the latest release | The unauthenticated GitHub API request may be rate-limited. Set `GITLEAKS_VERSION=8.30.1` as shown above to skip the lookup. |
| `Invalid Gitleaks version` | Use a stable version in `X.Y.Z` or `vX.Y.Z` format. |
| `Checksum not found` or download errors | Check network access and whether the selected release contains the required platform archive and checksum file. |
| Hook uses an unexpected Gitleaks version | Check `command -v gitleaks` and `gitleaks version`; the hook prefers the executable on `PATH`. |
| Previous hook no longer runs | It was backed up as `pre-commit.backup.*`; run the uninstaller to restore it. Hook chaining is not automatic. |

## Project structure

```text
.
├── .github/workflows/ci.yml  # CI workflow
├── tests/smoke.sh           # end-to-end smoke tests
├── install.sh               # installer (run via curl | bash)
├── uninstall.sh            # removes the hook, restores the old one
├── hooks/pre-commit         # the pre-commit hook
├── scripts/
│   ├── detect-platform.sh   # OS and architecture detection
│   └── install-gitleaks.sh  # verified Gitleaks installation
├── .gitleaks.toml           # default configuration
├── .gitignore
├── LICENSE
└── README.md
```

## License

[MIT](LICENSE)
