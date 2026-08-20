#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

BOT_PATH="${BOT_PATH:-${HOME:-}/telegram-bot}"
BOT_NAME="${BOT_NAME:-telegram-bot}"
TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
SERVICE_ROOT="${TERMUX_PREFIX}/var/service"
STATE_FILE="${HOME:-}/.termux-kit/telegram-bot-termux-state.json"
SERVICE_NAME=""

usage() {
  cat <<'USAGE'
bot-status.sh

Shows deployed Telegram bot files and local runit status without reading token contents.

Options:
  --bot-path PATH   Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME   Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --help            Show this help.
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
  SERVICE_NAME="telegram-${BOT_NAME}"
}

mode_of() {
  python - "$1" <<'PY'
import os, stat, sys
try:
    print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode))[2:])
except FileNotFoundError:
    print("missing")
PY
}

check_path() {
  local label="$1" path="$2"
  if [[ -e "$path" ]]; then
    pass "${label}: present (${path})"
  else
    warn "${label}: missing (${path})"
  fi
}

main(){
  parse_args "$@"
  validate_common

  local service_dir="${SERVICE_ROOT}/${SERVICE_NAME}"
  local log_dir="${BOT_PATH}/logs/${SERVICE_NAME}"

  info "BOT_PATH=${BOT_PATH}"
  info "BOT_NAME=${BOT_NAME}"
  info "Service name=${SERVICE_NAME}"

  check_path "BOT_PATH" "$BOT_PATH"
  check_path "bot.py" "${BOT_PATH}/bot.py"
  check_path "venv" "${BOT_PATH}/venv"
  check_path "requirements.txt" "${BOT_PATH}/requirements.txt"
  check_path ".env" "${BOT_PATH}/.env"

  if [[ -f "${BOT_PATH}/.env" ]]; then
    local mode
    mode="$(mode_of "${BOT_PATH}/.env")"
    info ".env mode=${mode}"
    case "$mode" in
      600|400) pass ".env permissions look private." ;;
      missing) warn ".env mode unavailable." ;;
      *) warn ".env permissions may be too open; recommended mode is 600." ;;
    esac
  fi

  if [[ -d "$service_dir" ]]; then
    pass "Service directory exists: ${service_dir}"
    if command -v sv >/dev/null 2>&1; then
      sv status "$service_dir" || warn "sv status returned nonzero."
    else
      warn "sv command not available; cannot query service."
    fi
  else
    warn "Service directory not found yet: ${service_dir}"
  fi

  if [[ -d "$log_dir" ]]; then
    pass "Service log directory exists: ${log_dir}"
    if [[ -f "${log_dir}/current" ]]; then
      info "Log file metadata:"
      ls -lah "${log_dir}/current" || true
    else
      warn "No current service log file found."
    fi
  else
    warn "Service log directory not found: ${log_dir}"
  fi

  if [[ -f "$STATE_FILE" ]]; then
    pass "State JSON exists: ${STATE_FILE}"
  else
    warn "State JSON missing: ${STATE_FILE}"
  fi
}

main "$@"
