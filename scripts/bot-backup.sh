#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

BOT_PATH="${BOT_PATH:-${HOME:-}/telegram-bot}"
BOT_NAME="${BOT_NAME:-telegram-bot}"
BACKUP_DIR="${BACKUP_DIR:-${HOME:-}/telegram-bot-backups}"

usage() {
  cat <<'USAGE'
bot-backup.sh

Creates a timestamped archive of the bot folder.

Options:
  --bot-path PATH   Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME   Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --backup-dir DIR  Backup directory. Default: ~/telegram-bot-backups (private to Termux).
                    Shared storage such as /sdcard/TermuxBackups works too, after
                    termux-setup-storage, but other apps with storage access can read it.
  --help            Show this help.

Left out of the archive: .env, __pycache__, *.pyc and *.pyo in any folder, and
venv, logs, build, dist and .telegram-kit-backups at the top of the bot folder.
Everything else in the bot folder goes in, so look through an archive
(tar -tzf FILE) before you share or upload it.
A file that ends in .partial is a backup that was broken off. Delete it.
This creates a backup only. Restore is manual.
USAGE
}

info(){ printf '[INFO] %s\n' "$*"; }
pass(){ printf '[PASS] %s\n' "$*"; }
warn(){ printf '[WARN] %s\n' "$*"; }
fail(){ printf '[FAIL] %s\n' "$*" >&2; exit 1; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --bot-path) [[ $# -ge 2 ]] || fail "--bot-path requires PATH"; BOT_PATH="$2"; shift 2 ;;
      --bot-name) [[ $# -ge 2 ]] || fail "--bot-name requires NAME"; BOT_NAME="$2"; shift 2 ;;
      --backup-dir) [[ $# -ge 2 ]] || fail "--backup-dir requires DIR"; BACKUP_DIR="$2"; shift 2 ;;
      --help|-h) usage; exit 0 ;;
      *) printf '[FAIL] Unknown option: %s\n' "$1" >&2; exit 2 ;;
    esac
  done
}

normalize_path() {
  local raw="$1"
  [[ -n "$raw" ]] || fail "BOT_PATH cannot be empty."
  case "$raw" in "~") raw="${HOME:-}" ;; "~/"*) raw="${HOME:-}/${raw#~/}" ;; esac
  if [[ "$raw" != /* ]]; then raw="${PWD}/${raw}"; fi
  python - "$raw" <<'PY'
import os, sys
print(os.path.normpath(sys.argv[1]))
PY
}

# Follows symlinks: Termux's own ~/storage/downloads points to shared storage.
resolve_path() {
  python - "$1" <<'PY'
import os, sys
print(os.path.realpath(sys.argv[1]))
PY
}

is_shared_storage() {
  case "$1" in
    /sdcard|/sdcard/*|/storage|/storage/*|*/storage/shared|*/storage/shared/*) return 0 ;;
  esac
  return 1
}

validate_common() {
  [[ "$BOT_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{1,62}$ ]] || fail "BOT_NAME must be service-safe."
  BOT_PATH="$(normalize_path "$BOT_PATH")"
  [[ -d "$BOT_PATH" ]] || fail "BOT_PATH does not exist: ${BOT_PATH}"
  [[ -n "$BACKUP_DIR" ]] || fail "Backup directory cannot be empty."
  BACKUP_DIR="$(normalize_path "$BACKUP_DIR")"
  local real_bot real_backup
  real_bot="$(resolve_path "$BOT_PATH")"
  real_backup="$(resolve_path "$BACKUP_DIR")"
  if [[ "$real_backup" == "$real_bot" || "$real_backup" == "$real_bot"/* ]]; then
    fail "Backup directory must be outside the bot folder: ${BACKUP_DIR}"
  fi
  if is_shared_storage "$BACKUP_DIR" || is_shared_storage "$real_backup"; then
    [[ -d /sdcard ]] || fail "/sdcard is not available. Run termux-setup-storage, then retry."
    warn "Writing to shared storage. Other apps with storage access can read this archive."
  fi
  mkdir -p "$BACKUP_DIR"
  [[ -w "$BACKUP_DIR" ]] || fail "Backup directory is not writable: ${BACKUP_DIR}"
}

archive_clean_check() {
  local backup_file="$1" listing
  # An archive that can't be read back is deleted, not trusted.
  if ! listing="$(tar -tzf "$backup_file")"; then
    rm -f "$backup_file"
    fail "Could not read back the new archive to check it, so it was deleted. Run the backup again."
  fi
  if grep -qE '(^|/)\.env$' <<<"$listing"; then
    rm -f "$backup_file"
    fail "Backup archive contained .env. Deleted unsafe archive."
  fi
}

human_size() {
  if command -v du >/dev/null 2>&1; then
    du -h "$1" | awk '{print $1}'
  else
    wc -c < "$1"
  fi
}

main(){
  parse_args "$@"
  validate_common

  local timestamp backup_file
  timestamp="$(date +%Y%m%d-%H%M%S)"
  backup_file="${BACKUP_DIR}/${BOT_NAME}-${timestamp}.tar.gz"
  # The archive gets its real name only when it is complete and checked. Not
  # local: the EXIT trap also runs after this function has returned.
  PARTIAL_FILE="${backup_file}.partial"
  trap 'rm -f "$PARTIAL_FILE"' EXIT

  info "Creating backup (leaves out .env, venv, logs, caches and kit backups)."
  if ! tar \
    --exclude='.env' \
    --exclude='./venv' \
    --exclude='./venv/*' \
    --exclude='./logs' \
    --exclude='./logs/*' \
    --exclude='__pycache__' \
    --exclude='./*.pyc' \
    --exclude='./*.pyo' \
    --exclude='./.telegram-kit-backups' \
    --exclude='./.telegram-kit-backups/*' \
    --exclude='./build' \
    --exclude='./build/*' \
    --exclude='./dist' \
    --exclude='./dist/*' \
    -czf "$PARTIAL_FILE" \
    -C "$BOT_PATH" .; then
    fail "tar failed while creating the backup, so the partial archive was deleted. Run it again; if it keeps failing, stop the bot first (sv down telegram-${BOT_NAME})."
  fi

  archive_clean_check "$PARTIAL_FILE"
  chmod 600 "$PARTIAL_FILE"
  mv "$PARTIAL_FILE" "$backup_file"
  pass "Backup created: ${backup_file}"
  info "Backup size: $(human_size "$backup_file")"
  info "Only the files listed in --help are left out. Anything else in the bot folder (databases, session files, extra config) is in the archive."
  info "Look through it before sharing: tar -tzf \"${backup_file}\""
  warn "Restore is manual. No restore script was created."
}

main "$@"
