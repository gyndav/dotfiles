#!/usr/bin/env sh
# Source fish/config.fish against a fixture HOME. Universal variables go to a
# temporary XDG_CONFIG_HOME so the real fish_variables file stays untouched.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
real_home="$HOME"
vars="$real_home/.config/fish/fish_variables"
before="$(stat -f '%m %z' "$vars")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/xdg"

if [ "$tmp/home" = "$real_home" ]; then
  echo "fixture home collided with the real home" >&2
  exit 1
fi

XDG_CONFIG_HOME="$tmp/xdg" HOME="$tmp/home" fish "$ROOT/tests/localrc-source.fish"

after="$(stat -f '%m %z' "$vars")"
if [ "$before" != "$after" ]; then
  echo "fish universal variables were modified" >&2
  exit 1
fi
