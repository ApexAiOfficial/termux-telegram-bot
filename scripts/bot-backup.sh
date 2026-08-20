#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

BOT_PATH="${BOT_PATH:-${HOME:-}/telegram-bot}"
BOT_NAME="${BOT_NAME:-telegram-bot}"
BACKUP_DIR="${BACKUP_DIR:-/sdcard/TermuxBackups}"

usage() {
  cat <<'USAGE'
bot-backup.sh

Creates a timestamped bot backup archive excluding secrets and runtime caches.

Options:
  --bot-path PATH   Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME   Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --backup-dir DIR  Backup directory. Default: /sdcard/TermuxBackups.
  --help            Show this help.

This creates a backup only. Restore is manual and documented later.
.env is excluded. .env.example is allowed.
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

validate_common() {
  [[ "$BOT_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{1,62}$ ]] || fail "BOT_NAME must be service-safe."
  BOT_PATH="$(normalize_path "$BOT_PATH")"
  [[ -d "$BOT_PATH" ]] || fail "BOT_PATH does not exist: ${BOT_PATH}"
  [[ -d /sdcard ]] || fail "/sdcard is not available. Run termux-setup-storage, then retry."
  mkdir -p "$BACKUP_DIR"
  [[ -w "$BACKUP_DIR" ]] || fail "Backup directory is not writable: ${BACKUP_DIR}"
}

archive_clean_check() {
  local backup_file="$1"
  if tar -tzf "$backup_file" | awk -F'/' '{print $NF}' | grep -x '\.env' >/dev/null; then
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

  info "Creating backup without secrets."
  tar \
    --exclude='./.env' \
    --exclude='./venv' \
    --exclude='./venv/*' \
    --exclude='./logs' \
    --exclude='./logs/*' \
    --exclude='./__pycache__' \
    --exclude='./__pycache__/*' \
    --exclude='./*.pyc' \
    --exclude='./*.pyo' \
    --exclude='./.telegram-kit-backups' \
    --exclude='./.telegram-kit-backups/*' \
    --exclude='./build' \
    --exclude='./build/*' \
    --exclude='./dist' \
    --exclude='./dist/*' \
    -czf "$backup_file" \
    -C "$BOT_PATH" .

  archive_clean_check "$backup_file"
  pass "Backup created: ${backup_file}"
  info "Backup size: $(human_size "$backup_file")"
  warn "Restore is manual and documented later. No restore script was created."
}

main "$@"
