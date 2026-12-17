#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

BOT_PATH="${BOT_PATH:-${HOME:-}/telegram-bot}"
BOT_NAME="${BOT_NAME:-telegram-bot}"
RESTART_SERVICE=0
REPLACE_EDITED=0
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
KIT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
TEMPLATE_DIR="${KIT_DIR}/templates/python-telegram-bot"
TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
SERVICE_ROOT="${TERMUX_PREFIX}/var/service"
SERVICE_NAME=""
BACKUP_DIR=""
declare -a ROLLBACK_PAIRS=()

# sha256 of every bot.py, requirements.txt and README.md this kit has shipped
# (keep in step with telegram-bot-termux-bootstrap.sh). A deployed file that
# matches one was never edited, so it is safe to replace.
SHIPPED_TEMPLATE_HASHES=(
  "bot.py:c08f04920fed3c8db7572afb2d09d2cc43e1be0da6d8625ada39fc87cb6713ff"
  "bot.py:382b4c986c17961a9f01479e6916f39961c764306574232c9ecc10df73eabd24"
  "requirements.txt:190e7af470c18d9f7ea55eb194b19bafdc9605b725eaad05dbbdee9226947527"
  "README.md:bc48af8c651f17c78156ddbaeb60645029cdd8e8a87caa278c813a2fba2bed5b"
)

usage() {
  cat <<'USAGE'
bot-update.sh

Safely updates template-managed bot files and reinstalls requirements in venv.

Options:
  --bot-path PATH      Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME      Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --restart-service    Restart only the derived safe service after successful update.
  --replace-edited     Replace bot.py, requirements.txt and README.md even if you
                       edited them (each is backed up first). Without it, edited
                       copies are kept and only unedited ones get the new template.
  --help               Show this help.

Safety:
  .env is never overwritten.
  An edited bot.py, requirements.txt or README.md is kept unless --replace-edited is given.
  .gitignore is append-only for required entries.
  Rollback is file restore only; not dependency uninstall, token revocation, or service removal.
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
      --restart-service) RESTART_SERVICE=1; shift ;;
      --replace-edited) REPLACE_EDITED=1; shift ;;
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
  case "$BOT_PATH" in /sdcard|/sdcard/*|/storage|/storage/*|*/storage/shared|*/storage/shared/*) fail "BOT_PATH must not be shared storage for update operations." ;; esac
  [[ -d "$BOT_PATH" ]] || fail "BOT_PATH does not exist: ${BOT_PATH}"
  [[ -d "$TEMPLATE_DIR" ]] || fail "Template directory not found: ${TEMPLATE_DIR}"
  SERVICE_NAME="telegram-${BOT_NAME}"
  BACKUP_DIR="${BOT_PATH}/.telegram-kit-backups/update-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$BACKUP_DIR"
  chmod 700 "$BACKUP_DIR"
}

backup_for_rollback() {
  local target="$1"
  [[ "$(basename "$target")" == ".env" ]] && return 0
  local safe backup
  safe="$(printf '%s' "$target" | sed 's#/#__#g')"
  backup="${BACKUP_DIR}/${safe}"
  if [[ -e "$target" ]]; then
    cp -a "$target" "$backup"
    ROLLBACK_PAIRS+=("${target}|${backup}")
  else
    ROLLBACK_PAIRS+=("${target}|__MISSING__")
  fi
}

rollback() {
  warn "Attempting managed-file rollback. Scope: file restore only."
  local pair target backup
  for pair in "${ROLLBACK_PAIRS[@]}"; do
    target="${pair%%|*}"
    backup="${pair#*|}"
    if [[ "$backup" == "__MISSING__" ]]; then
      rm -f "$target" 2>/dev/null || true
    elif [[ -e "$backup" ]]; then
      cp -a "$backup" "$target" 2>/dev/null || true
    fi
  done
}

on_error() {
  local rc=$?
  rollback
  printf '[FAIL] Update failed. Rollback scope was file restore only; dependencies, token, and service state may need manual review.\n' >&2
  exit "$rc"
}

copy_managed() {
  local src="$1" dest="$2" mode="$3"
  backup_for_rollback "$dest"
  cp "$src" "$dest"
  chmod "$mode" "$dest"
}

file_sha256() { sha256sum "$1" | awk '{print $1}'; }

is_shipped_template() {
  local name="$1" file="$2" hash entry
  hash="$(file_sha256 "$file")"
  for entry in "${SHIPPED_TEMPLATE_HASHES[@]}"; do
    if [[ "$entry" == "${name}:${hash}" ]]; then
      return 0
    fi
  done
  return 1
}

# Files people are expected to edit. Unedited (or missing) files get the new
# template; an edited file is kept unless --replace-edited is given.
copy_user_file() {
  local src="$1" dest="$2" mode="$3" name
  name="$(basename "$dest")"
  if [[ ! -f "$dest" ]]; then
    copy_managed "$src" "$dest" "$mode"
    return 0
  fi
  if [[ "$(file_sha256 "$src")" == "$(file_sha256 "$dest")" ]]; then
    return 0
  fi
  if ! is_shipped_template "$name" "$dest"; then
    if [[ "$REPLACE_EDITED" -eq 0 ]]; then
      warn "Kept your edited ${name}. The new template is ${src}; rerun with --replace-edited to replace it (your copy is backed up first)."
      return 0
    fi
    info "Replacing your edited ${name} (--replace-edited). Backup: ${BACKUP_DIR}"
  fi
  copy_managed "$src" "$dest" "$mode"
}

append_gitignore() {
  local file="${BOT_PATH}/.gitignore"
  backup_for_rollback "$file"
  touch "$file"
  chmod 600 "$file"
  local entry
  for entry in ".env" "venv/" "__pycache__/" "*.pyc" "*.pyo" "logs/*.log"; do
    if ! awk -v wanted="$entry" '{gsub(/^[ \t]+|[ \t]+$/, "", $0); if ($0 == wanted) found=1} END {exit(found ? 0 : 1)}' "$file"; then
      printf '%s\n' "$entry" >> "$file"
    fi
  done
}

main(){
  parse_args "$@"
  validate_common
  trap on_error ERR INT

  [[ -f "${BOT_PATH}/.env" ]] && pass ".env exists and will be preserved." || warn ".env missing; update can continue but bot cannot run until configured."

  copy_user_file "${TEMPLATE_DIR}/bot.py" "${BOT_PATH}/bot.py" 700
  copy_user_file "${TEMPLATE_DIR}/requirements.txt" "${BOT_PATH}/requirements.txt" 600
  copy_user_file "${TEMPLATE_DIR}/README.md" "${BOT_PATH}/README.md" 600
  copy_managed "${TEMPLATE_DIR}/.env.example" "${BOT_PATH}/.env.example" 600
  append_gitignore

  [[ -x "${BOT_PATH}/venv/bin/python" ]] || fail "venv Python missing. Re-run the bootstrap before updating dependencies."
  "${BOT_PATH}/venv/bin/python" -m pip install -r "${BOT_PATH}/requirements.txt"

  if [[ "$RESTART_SERVICE" -eq 1 ]]; then
    if command -v sv >/dev/null 2>&1 && [[ -d "${SERVICE_ROOT}/${SERVICE_NAME}" ]]; then
      sv restart "${SERVICE_ROOT}/${SERVICE_NAME}"
      pass "Restarted service: ${SERVICE_NAME}"
    else
      warn "Service not found or sv unavailable; restart skipped."
    fi
  else
    info "Service restart not requested. Use --restart-service after reviewing changes."
  fi

  pass "Bot update completed. .env was preserved."
}

main "$@"
