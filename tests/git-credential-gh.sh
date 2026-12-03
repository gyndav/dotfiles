#!/usr/bin/env sh
# The helper must exec the chosen gh and fail closed when that path is missing.
# Do not run it without GIT_CREDENTIAL_GH_BIN: a real gh can print a token.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
helper="$ROOT/bin/git-credential-gh"

out="$(printf 'url=https://example.test\n\n' | GIT_CREDENTIAL_GH_BIN=/bin/echo "$helper")"
printf '%s\n' "$out" | grep -qx 'auth git-credential'

if GIT_CREDENTIAL_GH_BIN="$ROOT/bin/does-not-exist" "$helper" >/dev/null 2>&1; then
  echo "expected a missing gh path to fail" >&2
  exit 1
fi
