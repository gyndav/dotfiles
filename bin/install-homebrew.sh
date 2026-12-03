#!/usr/bin/env sh
# Install Homebrew from a pinned commit of the upstream installer.
# The pinned file is checked for a shell shebang before it is executed.
set -eu

if command -v brew >/dev/null 2>&1; then
  exit 0
fi

# https://github.com/Homebrew/install/commit/fd85e9884c1263aa12486391775880304aedf65c
SHA=fd85e9884c1263aa12486391775880304aedf65c
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

curl -fsSL "https://raw.githubusercontent.com/Homebrew/install/${SHA}/install.sh" -o "$tmp"

if ! head -n 1 "$tmp" | grep -q '^#!'; then
  echo "!!! Homebrew installer at ${SHA} is not a shell script" >&2
  exit 1
fi
if ! grep -q 'Homebrew' "$tmp"; then
  echo "!!! Homebrew installer at ${SHA} failed the content check" >&2
  exit 1
fi

/bin/bash "$tmp"
