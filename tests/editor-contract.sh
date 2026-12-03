#!/usr/bin/env sh
# EDITOR and VISUAL must be one executable path. "subl --wait" is a single argv0.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cfg="$ROOT/fish/config.fish"
subl="$ROOT/bin/subl-wait"

fail() {
  printf 'editor-contract: %s\n' "$1" >&2
  exit 1
}

# $HOME is literal text in the fish assignment, not a shell expansion.
# shellcheck disable=SC2016
grep -q '^set -gx EDITOR $HOME/.dotfiles/bin/subl-wait$' "$cfg" ||
  fail "EDITOR is not the subl-wait path"
# shellcheck disable=SC2016
grep -q '^set -gx VISUAL $HOME/.dotfiles/bin/subl-wait$' "$cfg" ||
  fail "VISUAL is not the subl-wait path"

if grep -E '^[[:space:]]*set[[:space:]].*(EDITOR|VISUAL).*subl --wait' "$cfg" >/dev/null; then
  fail "EDITOR or VISUAL is the string subl --wait"
fi

grep -q '^set -eu$' "$subl" || fail "subl-wait does not set -eu"
grep -q '^exec /opt/homebrew/bin/subl --wait "$@"' "$subl" ||
  fail "subl-wait does not exec the absolute subl --wait"
