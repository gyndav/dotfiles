#!/usr/bin/env bash
# Fixture test for mac_migration.sh. Never points MIGRATE_HOME at the real home.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if ! command -v gpg >/dev/null 2>&1; then
  echo "gpg is required" >&2
  exit 1
fi

src="$work/src"
dest_vol="$work/vol"
restore_home="$work/restored"
marker="MIGRATE-TEST-SECRET-MARKER"

if [[ "$src" == "$HOME" || "$restore_home" == "$HOME" ]]; then
  echo "refusing to use the real home" >&2
  exit 1
fi

mkdir -p \
  "$src/.ssh/subdir" \
  "$src/.gnupg" \
  "$src/.aws" \
  "$src/.config/gh" \
  "$src/Developer/app" \
  "$dest_vol"

printf '%s\n' "$marker" >"$src/.ssh/id_ed25519"
chmod 644 "$src/.ssh/id_ed25519"
chmod 755 "$src/.ssh/subdir"
printf 'gpg-marker\n' >"$src/.gnupg/pubring.kbx"
printf 'protocol=https\nhost=example.test\n' >"$src/.git-credentials"
printf 'aws-marker\n' >"$src/.aws/credentials"
printf 'gh-marker\n' >"$src/.config/gh/hosts.yml"
printf 'echo localrc\n' >"$src/.localrc.fish"
printf 'SECRET_IN_ENV=1\n' >"$src/Developer/app/.env"

pass="$work/passphrase"
printf 'test-passphrase\n' >"$pass"
chmod 600 "$pass"

MIGRATE_HOME="$src" \
  MIGRATE_PASSPHRASE_FILE="$pass" \
  MIGRATE_SKIP_PACKAGES=1 \
  "$ROOT/mac_migration.sh" "$dest_vol"

backup="$(find "$dest_vol" -mindepth 1 -maxdepth 1 -type d -name 'mac_backup_*')"
if [[ -z "$backup" || ! -d "$backup" ]]; then
  echo "backup directory was not created" >&2
  exit 1
fi

cmp -s "$ROOT/bin/restore-mac.sh" "$backup/restore.sh"
cmp -s "$ROOT/bin/install-homebrew.sh" "$backup/install-homebrew.sh"
grep -q 'git/git-credentials' "$backup/restore.sh"
if grep -q 'git/gitconfig' "$backup/restore.sh"; then
  echo "restore script references git/gitconfig" >&2
  exit 1
fi
# shellcheck disable=SC2016 # literal text in the restore script
if grep -q 'safe_restore "$plain/.config"' "$backup/restore.sh"; then
  echo "restore script replaces all of ~/.config" >&2
  exit 1
fi

leaked=0
while IFS= read -r -d '' leaked_file; do
  if grep -a -q "$marker" "$leaked_file"; then
    echo "secret leaked into $leaked_file" >&2
    leaked=1
  fi
done < <(find "$backup" -type f ! -name '*.gpg' -print0)
if [[ "$leaked" -ne 0 ]]; then
  exit 1
fi
if grep -a -q "$marker" "$backup/secrets.tar.gz.gpg"; then
  echo "marker is visible inside the encrypted archive" >&2
  exit 1
fi

mkdir -p "$restore_home"
MIGRATE_HOME="$restore_home" \
  MIGRATE_PASSPHRASE_FILE="$pass" \
  MIGRATE_ASSUME_YES=1 \
  MIGRATE_SKIP_PACKAGES=1 \
  "$backup/restore.sh" "$backup"

key_mode="$(stat -f '%Lp' "$restore_home/.ssh/id_ed25519")"
dir_mode="$(stat -f '%Lp' "$restore_home/.ssh/subdir")"
ssh_mode="$(stat -f '%Lp' "$restore_home/.ssh")"
cred_mode="$(stat -f '%Lp' "$restore_home/.git-credentials")"
[[ "$key_mode" == 600 ]]
[[ "$dir_mode" == 700 ]]
[[ "$ssh_mode" == 700 ]]
[[ "$cred_mode" == 600 ]]
grep -q "$marker" "$restore_home/.ssh/id_ed25519"
grep -q 'example.test' "$restore_home/.git-credentials"
[[ -f "$restore_home/.config/gh/hosts.yml" ]]
[[ -f "$restore_home/.localrc.fish" ]]
[[ ! -e "$restore_home/Developer" ]]

src_missing="$work/src-missing"
dest_missing="$work/vol-missing"
mkdir -p "$src_missing/.gnupg" "$dest_missing"
printf 'gpg-marker\n' >"$src_missing/.gnupg/pubring.kbx"
set +e
MIGRATE_HOME="$src_missing" \
  MIGRATE_PASSPHRASE_FILE="$pass" \
  MIGRATE_SKIP_PACKAGES=1 \
  "$ROOT/mac_migration.sh" "$dest_missing"
status=$?
set -e
[[ "$status" -ne 0 ]]
if find "$dest_missing" -mindepth 1 -maxdepth 1 -name 'mac_backup_*' | grep -q .; then
  echo "failed backup left a directory behind" >&2
  exit 1
fi
