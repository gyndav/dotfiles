#!/usr/bin/env sh
# Source fish/config.fish against a fixture HOME. Universal variables go to a
# temporary XDG_CONFIG_HOME so the real fish_variables file stays untouched.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
real_home="$HOME"
vars="$real_home/.config/fish/fish_variables"
# A new fish install has no universal-variable file. Record absence the same
# way as a snapshot so CI fails if the test creates one in the real home.
if [ -e "$vars" ]; then
  before="$(stat -f '%m %z' "$vars")"
else
  before="absent"
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/xdg"

if [ "$tmp/home" = "$real_home" ]; then
  echo "fixture home collided with the real home" >&2
  exit 1
fi

XDG_CONFIG_HOME="$tmp/xdg" HOME="$tmp/home" fish "$ROOT/tests/localrc-source.fish"

if [ -e "$vars" ]; then
  after="$(stat -f '%m %z' "$vars")"
else
  after="absent"
fi
if [ "$before" != "$after" ]; then
  printf 'fish universal variables changed (%s -> %s)\n' "$before" "$after" >&2
  exit 1
fi
