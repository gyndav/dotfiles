#!/usr/bin/env bash
# Copy an engineering Mac onto a destination volume.
# SSH keys, GPG keys, cloud credentials, shell startup files, editor
# settings, env files, Documents, and Downloads go into one passphrase-
# encrypted archive. The backup directory itself holds only the restore
# scripts and non-secret package lists.
#
# Usage: mac_migration.sh /path/to/destination
# MIGRATE_HOME overrides the source home (tests).
# MIGRATE_PASSPHRASE_FILE is a file holding the archive passphrase (tests).
# MIGRATE_SKIP_PACKAGES=1 skips Homebrew and VS Code extension exports (tests).
set -euo pipefail
umask 077

SRC_HOME="${MIGRATE_HOME:-$HOME}"
DEST="${1:-/Volumes/Migration}"
STAMP="$(date +%Y%m%d_%H%M%S)"
ROOT="$(cd "$(dirname "$0")" && pwd)"
stage=""
BACKUP_DIR=""
payload=""

log_info() { printf '[INFO] %s\n' "$1"; }
log_warn() { printf '[WARN] %s\n' "$1"; }
log_error() { printf '[ERROR] %s\n' "$1" >&2; }

cleanup() {
  status=$?
  if [[ -n "$stage" && -d "$stage" ]]; then
    rm -rf "$stage"
  fi
  if [[ -n "$payload" ]]; then
    rm -f "$payload"
  fi
  if [[ "$status" -ne 0 && -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
    rm -rf "$BACKUP_DIR"
  fi
}
trap cleanup EXIT

copy_required() {
  local src="$1" dest="$2"
  if [[ ! -e "$src" ]]; then
    log_error "Required path missing: $src"
    return 1
  fi
  mkdir -p "$(dirname "$dest")"
  if ! cp -R "$src" "$dest"; then
    log_error "Failed to copy: $src"
    return 1
  fi
  log_info "Copied: $src"
}

copy_optional() {
  local src="$1" dest="$2"
  if [[ ! -e "$src" ]]; then
    log_warn "Not found: $src"
    return 0
  fi
  copy_required "$src" "$dest"
}

if [[ ! -d "$DEST" ]]; then
  log_error "Destination '$DEST' does not exist."
  printf 'Usage: %s /path/to/destination\n' "$0" >&2
  exit 1
fi

stage="$(mktemp -d)"
chmod 700 "$stage"

log_info "Staging SSH and GPG keys"
copy_required "$SRC_HOME/.ssh" "$stage/ssh"
copy_required "$SRC_HOME/.gnupg" "$stage/gnupg"

log_info "Staging credentials and shell startup files"
copy_optional "$SRC_HOME/.git-credentials" "$stage/git/git-credentials"
copy_optional "$SRC_HOME/.localrc" "$stage/shell/localrc"
copy_optional "$SRC_HOME/.localrc.fish" "$stage/shell/localrc.fish"
copy_optional "$SRC_HOME/.npmrc" "$stage/node/npmrc"
copy_optional "$SRC_HOME/.aws" "$stage/cloud/aws"
copy_optional "$SRC_HOME/.config/gh" "$stage/cloud/gh"
copy_optional "$SRC_HOME/.config/gcloud" "$stage/cloud/gcloud"
copy_optional "$SRC_HOME/Library/Application Support/firebase" "$stage/cloud/firebase"

vscode_user="$SRC_HOME/Library/Application Support/Code/User"
if [[ -d "$vscode_user" ]]; then
  mkdir -p "$stage/vscode"
  copy_optional "$vscode_user/settings.json" "$stage/vscode/settings.json"
  copy_optional "$vscode_user/keybindings.json" "$stage/vscode/keybindings.json"
  copy_optional "$vscode_user/snippets" "$stage/vscode/snippets"
fi

log_info "Staging env files"
mkdir -p "$stage/env_files"
for proj in \
  "$SRC_HOME/Developer" \
  "$SRC_HOME/Projects" \
  "$SRC_HOME/Code" \
  "$SRC_HOME/Development" \
  "$SRC_HOME/repos" \
  "$SRC_HOME/work"; do
  if [[ ! -d "$proj" ]]; then
    continue
  fi
  while IFS= read -r -d '' env_file; do
    rel="${env_file#"$SRC_HOME"/}"
    cp "$env_file" "$stage/env_files/${rel//\//_}"
    log_info "Staged env file: $env_file"
  done < <(find "$proj" -maxdepth 3 -name '.env*' -type f -print0)
done

compress_directory() {
  local src_dir="$1" archive_name="$2"
  if [[ ! -d "$src_dir" ]]; then
    log_warn "Directory not found: $src_dir"
    return 0
  fi
  mkdir -p "$stage/user_data"
  tar -czf "$stage/user_data/$archive_name" -C "$(dirname "$src_dir")" "$(basename "$src_dir")"
  log_info "Staged $(basename "$src_dir")"
}

compress_directory "$SRC_HOME/Documents" "Documents.tar.gz"
compress_directory "$SRC_HOME/Downloads" "Downloads.tar.gz"

if ! command -v gpg >/dev/null 2>&1; then
  log_error "gpg is required to encrypt the backup; refusing to write plaintext secrets"
  exit 1
fi

BACKUP_DIR="$DEST/mac_backup_$STAMP"
mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"

if [[ "${MIGRATE_SKIP_PACKAGES:-}" != 1 ]] && command -v brew >/dev/null 2>&1; then
  mkdir -p "$BACKUP_DIR/homebrew"
  if brew bundle dump --file="$BACKUP_DIR/homebrew/Brewfile" --force &&
    brew list --formula >"$BACKUP_DIR/homebrew/formula_list.txt" &&
    brew list --cask >"$BACKUP_DIR/homebrew/cask_list.txt"; then
    log_info "Exported Homebrew package lists"
  else
    log_warn "Homebrew export failed; the encrypted archive is still written"
  fi
fi

if [[ "${MIGRATE_SKIP_PACKAGES:-}" != 1 ]] && command -v code >/dev/null 2>&1; then
  mkdir -p "$BACKUP_DIR/vscode"
  if code --list-extensions >"$BACKUP_DIR/vscode/extensions.txt"; then
    log_info "Exported VS Code extension list"
  else
    log_warn "Could not list VS Code extensions"
  fi
fi

payload="$(mktemp)"
tar -C "$stage" -czf "$payload" .
if [[ -n "${MIGRATE_PASSPHRASE_FILE:-}" ]]; then
  gpg --batch --yes --pinentry-mode loopback \
    --passphrase-file "$MIGRATE_PASSPHRASE_FILE" \
    --symmetric --cipher-algo AES256 \
    -o "$BACKUP_DIR/secrets.tar.gz.gpg" "$payload"
else
  log_info "Encrypting the backup. gpg will ask for a passphrase."
  gpg --symmetric --cipher-algo AES256 -o "$BACKUP_DIR/secrets.tar.gz.gpg" "$payload"
fi
rm -f "$payload"
payload=""

cp "$ROOT/bin/restore-mac.sh" "$BACKUP_DIR/restore.sh"
cp "$ROOT/bin/install-homebrew.sh" "$BACKUP_DIR/install-homebrew.sh"
chmod 700 "$BACKUP_DIR/restore.sh" "$BACKUP_DIR/install-homebrew.sh"

log_info "Backup complete: $BACKUP_DIR"
log_info "Secrets are in secrets.tar.gz.gpg. Restore with: $BACKUP_DIR/restore.sh"
log_warn "Delete this backup after the new machine is running."
