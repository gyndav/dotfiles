# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Personal macOS dotfiles (Fish shell, Git, mise, Homebrew, macOS defaults). The repo is expected to live at `~/.dotfiles`. The `bin/` scripts locate the repo from their own path. Machine-specific `maintenance.repo` entries and `user.signingkey` live in untracked `~/.gitconfig_local`, which `.gitconfig` includes. `tests/` holds fixture checks; `lefthook.yml` runs them with the linters.

## How files reach the system

Config files are not read from the repo; `bin/symlink-dotfiles` symlinks them into `$HOME` (the `bin/` scripts themselves run in place):

- `.editorconfig`, `.gemrc`, `.gitconfig`, `.gitignore_global` → `~/.<name>` (explicit list in the script — a new top-level dotfile must be added to that list)
- `mise/config.toml` → `~/.config/mise/config.toml`
- `fish/config.fish` → `~/.config/fish/config.fish`
- `fish/conf.d/*.fish` and `fish/functions/*.fish` → per-file symlinks into `~/.config/fish/{conf.d,functions}/` (a new file there needs `bin/symlink-dotfiles` re-run to be picked up)

`symlink-dotfiles` is idempotent: it replaces existing symlinks and moves a real file in the way to `<name>.backup-<timestamp>`.

Not symlinked: `.gitignore` and `.prettierrc` (repo-local), `Brewfile` (read in place by `brew bundle`), `limit.maxfiles.plist` (copied to `/Library/LaunchDaemons/` and bootstrapped by `bin/osx` when it differs; it raises the hard limit that the `ulimit -n 65536` in `fish/config.fish` depends on).

`bin/rocknroll` is the full bootstrap: installs Homebrew from the pinned commit in `bin/install-homebrew.sh`, runs `brew bundle` on the `Brewfile`, runs `symlink-dotfiles`, installs the git hooks, sets Fish as the login shell, and creates `~/.localrc.fish`. A failed Brewfile entry is reported and the rest of the bootstrap still runs; `rocknroll` then exits non-zero and does not replace the shell. Missing `fish`, `gh`, `git-lfs`, or `gpg` fails the same way. `bin/osx` applies macOS `defaults` and installs the maxfiles LaunchDaemon: it lints the plist, installs the new file aside, and only then bootouts and bootstraps. `mac_migration.sh` writes a passphrase-encrypted backup; `bin/restore-mac.sh` restores it.

Homebrew packages live only in the `Brewfile`, grouped by comment headers — add new packages under the matching section (and a `tap` line for a third-party tap), not as `brew install` lines in scripts. Language runtimes stay in mise, not the Brewfile. `brew bundle check --verbose` / `brew bundle cleanup` (dry run) show drift between the Brewfile and the machine.

## Commands

```sh
lefthook run pre-commit --all-files      # every lint check, same as CI
lefthook run pre-commit --all-files --job shellcheck    # a single check
fish_indent -w <file>                    # fix fish formatting
shfmt -w <file>                          # fix shell formatting
bin/symlink-dotfiles                     # re-link after adding/renaming files
exec fish                                # reload shell (abbr: reload)
```

## Linting and CI

`lefthook.yml` defines the checks: `fish_indent --check`, `fish -n` and `.lefthook/check-fish-path` (rejects `export PATH`, `set PATH`, and universal `fish_add_path` / `fish_user_paths`) on fish files, `brew bundle list` on the `Brewfile`, `plutil -lint` on plists, `shellcheck` + `shfmt` on shell scripts (`bin/*`, `*.sh`, `tests/*.sh`, `.lefthook/*`), `editorconfig-checker` on everything, `actionlint` on workflows, and a `commit-msg` hook (`.lefthook/check-commit-msg`) enforcing Conventional Commits. Lint tool versions are pinned in the root `mise.toml` (separate from `mise/config.toml`, which is the global toolchain symlinked into `$HOME`); `fish` itself comes from Homebrew. CI installs that formula and fails unless `fish --version` is `fish, version 4.9.3`. `bin/rocknroll` installs the hooks.

`.github/workflows/lint.yml` runs the same pre-commit jobs on macOS. It checks commit messages on pull requests and on push ranges (`github.event.before..github.sha`, skipped when `before` is all zeros), and checks the PR title (the squash-merge subject). It installs `gnupg` so the migration fixture can encrypt a temporary home. Actions are pinned by commit SHA; Dependabot (`.github/dependabot.yml`) bumps them monthly with `ci(deps):` commits. mise tool versions are bumped by hand (`mise outdated`). When adding a new kind of file, add its check to `lefthook.yml` rather than to the workflow.

## Conventions

- `fish/config.fish` is the single source of truth for `PATH`: it erases universal `fish_user_paths` on every start and rebuilds it with `fish_add_path --global`. Never use universal `fish_add_path` or `set -U` for paths; add entries to the ordered list in `config.fish` (mise shims first, then `/usr/local/bin` ahead of Homebrew so GPG Suite's `gpg` wins; bun/docker appended at lowest priority).
- Machine-specific settings go in `~/.localrc.fish` (unversioned). `fish/config.fish` sources it last, and only when the current user owns it and group and other cannot write it.
- `fish/conf.d/aliases.fish` returns early when not interactive so aliases like `cat → bat` never affect scripts or `fish -c`. Use `abbr` for plain shortcuts and `alias` for command wrappers.
- Formatting follows each language's standard tool, encoded in `.editorconfig`: fish files are `fish_indent` output (4 spaces), shell scripts are 2-space (`shfmt`), `.gitconfig` uses tabs. LF everywhere.
- Language versions are managed by mise (`mise/config.toml`), not Homebrew or asdf.
- Commits and PR titles follow [Conventional Commits](https://www.conventionalcommits.org/) with the area as scope: `fix(fish): …`, `feat(mise): …`, `chore(gitconfig): …`, `docs(readme): …`. Older history uses a bare `<area>: …` prefix or plain sentences; don't copy those.
- The README's Structure tree lists every file under `fish/functions/`; add a line there when adding a function.
