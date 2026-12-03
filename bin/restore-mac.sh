#!/usr/bin/env bash
# Restore a backup created by mac_migration.sh.
# Usage: restore-mac.sh /path/to/mac_backup_YYYYmmdd_HHMMSS
# MIGRATE_HOME overrides the destination home (tests).
# MIGRATE_PASSPHRASE_FILE is a file holding the archive passphrase (tests).
# MIGRATE_ASSUME_YES=1 restores shell startup files without a prompt (tests).
# MIGRATE_SKIP_PACKAGES=1 skips brew bundle and extension installs (tests).
set -euo pipefail
umask 077

BACKUP_DIR="${1:-.}"
BACKUP_DIR="$(cd "$BACKUP_DIR" && pwd)"
HOME_DIR="${MIGRATE_HOME:-$HOME}"
HERE="$(cd "$(dirname "$0")" && pwd)"

log_info() { printf '[INFO] %s\n' "$1" >&2; }
log_warn() { printf '[WARN] %s\n' "$1" >&2; }

confirm() {
  if [[ "${MIGRATE_ASSUME_YES:-}" == 1 ]]; then
    return 0
  fi
  if [[ ! -t 0 ]]; then
    log_warn "No terminal; leaving $1 untouched"
    return 1
  fi
  printf 'Restore %s? [y/N] ' "$1"
  read -r ans
  [[ "$ans" == y || "$ans" == Y ]]
}

safe_restore() {
  local src="$1" dest="$2"
  if [[ ! -e "$src" ]]; then
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  if [[ -e "$dest" ]]; then
    log_warn "Exists, moving aside: $dest"
    mv "$dest" "${dest}.backup_$(date +%s)"
  fi
  cp -R "$src" "$dest"
  log_info "Restored: $dest"
}

lock_down() {
  local dir="$1"
  if [[ ! -d "$dir" ]]; then
    return 0
  fi
  chmod 700 "$dir"
  find "$dir" -type d -exec chmod 700 {} +
  find "$dir" -type f -exec chmod 600 {} +
}

decrypt_payload() {
  local archive payload plain
  archive="$BACKUP_DIR/secrets.tar.gz.gpg"
  if [[ ! -f "$archive" ]]; then
    printf '[ERROR] Missing encrypted archive: %s\n' "$archive" >&2
    exit 1
  fi
  payload="$(mktemp)"
  plain="$(mktemp -d)"
  chmod 700 "$plain"
  if [[ -n "${MIGRATE_PASSPHRASE_FILE:-}" ]]; then
    if ! gpg --batch --yes --pinentry-mode loopback \
      --passphrase-file "$MIGRATE_PASSPHRASE_FILE" \
      --decrypt -o "$payload" "$archive"; then
      rm -f "$payload"
      rm -rf "$plain"
      exit 1
    fi
  elif ! gpg --decrypt -o "$payload" "$archive"; then
    rm -f "$payload"
    rm -rf "$plain"
    exit 1
  fi
  if ! tar -xzf "$payload" -C "$plain"; then
    rm -f "$payload"
    rm -rf "$plain"
    exit 1
  fi
  rm -f "$payload"
  printf '%s\n' "$plain"
}

if [[ "${MIGRATE_SKIP_PACKAGES:-}" != 1 && -x "$HERE/install-homebrew.sh" && -f "$BACKUP_DIR/homebrew/Brewfile" ]]; then
  "$HERE/install-homebrew.sh"
  if command -v brew >/dev/null 2>&1; then
    brew bundle --file="$BACKUP_DIR/homebrew/Brewfile" ||
      log_warn "brew bundle reported failures"
  fi
fi

plain="$(decrypt_payload)"
trap 'rm -rf "$plain"' EXIT

safe_restore "$plain/ssh" "$HOME_DIR/.ssh"
lock_down "$HOME_DIR/.ssh"
safe_restore "$plain/gnupg" "$HOME_DIR/.gnupg"
lock_down "$HOME_DIR/.gnupg"

safe_restore "$plain/git/git-credentials" "$HOME_DIR/.git-credentials"
if [[ -f "$HOME_DIR/.git-credentials" ]]; then
  chmod 600 "$HOME_DIR/.git-credentials"
fi

safe_restore "$plain/cloud/aws" "$HOME_DIR/.aws"
mkdir -p "$HOME_DIR/.config"
safe_restore "$plain/cloud/gh" "$HOME_DIR/.config/gh"
safe_restore "$plain/cloud/gcloud" "$HOME_DIR/.config/gcloud"
safe_restore "$plain/cloud/firebase" "$HOME_DIR/Library/Application Support/firebase"
safe_restore "$plain/node/npmrc" "$HOME_DIR/.npmrc"

if confirm "shell startup files ($HOME_DIR/.localrc and $HOME_DIR/.localrc.fish)"; then
  safe_restore "$plain/shell/localrc" "$HOME_DIR/.localrc"
  safe_restore "$plain/shell/localrc.fish" "$HOME_DIR/.localrc.fish"
fi

if [[ -d "$plain/vscode" ]]; then
  vscode_user="$HOME_DIR/Library/Application Support/Code/User"
  mkdir -p "$vscode_user"
  safe_restore "$plain/vscode/settings.json" "$vscode_user/settings.json"
  safe_restore "$plain/vscode/keybindings.json" "$vscode_user/keybindings.json"
  safe_restore "$plain/vscode/snippets" "$vscode_user/snippets"
fi

if [[ "${MIGRATE_SKIP_PACKAGES:-}" != 1 && -f "$BACKUP_DIR/vscode/extensions.txt" ]] && command -v code >/dev/null 2>&1; then
  log_info "Installing VS Code extensions"
  while IFS= read -r ext; do
    [[ -n "$ext" ]] || continue
    code --install-extension "$ext" || log_warn "extension failed: $ext"
  done <"$BACKUP_DIR/vscode/extensions.txt"
fi

restore_archive() {
  local archive="$1" dest_dir="$2"
  if [[ ! -f "$archive" ]]; then
    return 0
  fi
  if [[ -d "$dest_dir" ]] && [[ -n "$(find "$dest_dir" -mindepth 1 -print -quit)" ]]; then
    log_warn "Moving aside existing $(basename "$dest_dir")"
    mv "$dest_dir" "${dest_dir}.backup_$(date +%s)"
  fi
  mkdir -p "$(dirname "$dest_dir")"
  tar -xzf "$archive" -C "$HOME_DIR"
  log_info "Restored: $dest_dir"
}

if [[ -d "$plain/user_data" ]]; then
  restore_archive "$plain/user_data/Documents.tar.gz" "$HOME_DIR/Documents"
  restore_archive "$plain/user_data/Downloads.tar.gz" "$HOME_DIR/Downloads"
fi

if [[ -d "$plain/env_files" ]] && [[ -n "$(find "$plain/env_files" -type f -print -quit)" ]]; then
  log_info "Env files are listed below. Copy what you need before this script exits; they are not written back into projects."
  find "$plain/env_files" -type f -print
fi

log_info "Restore complete"
